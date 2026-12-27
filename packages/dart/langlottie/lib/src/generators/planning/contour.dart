part of '../lottie_generator.dart';

// Distance and (cubic index + local t) at each knot. Trim windows and
// sliding dash patterns can reuse the same measurement of a fixed curve.
typedef _MeasuredContour = ({List<double> points, List<double> knots});
typedef _Point = ({double x, double y});

extension _ContourMeasurement on _WidgetWriter {
  double? _separatedRadius(LottiePath outer, List<_HierarchyGeometry> holes) {
    final rim = _measureContour(outer);
    if (rim == null) return null;
    double radiusSquared(List<double> points, int i) => points[i] * points[i] + points[i + 1] * points[i + 1];
    double farthest(List<double> points) {
      var limit = 0.0;
      for (var i = 0; i < points.length; i += 2) {
        limit = math.max(limit, radiusSquared(points, i));
      }
      return limit;
    }

    var inner = 0.0;
    for (final hole in holes) {
      final path = _measureContour(hole.shape as LottiePath);
      if (path == null) return null;
      inner = math.max(inner, farthest(path.points));
    }
    // The cubic is contained in its controls' bounding box. Compare its
    // distance from the pivot with a disc enclosing every stationary shape.
    final p = rim.points;
    for (var i = 0; i + 6 < p.length; i += 6) {
      double nearest(int k) {
        final lo = math.min(math.min(p[k], p[k + 2]), math.min(p[k + 4], p[k + 6]));
        final hi = math.max(math.max(p[k], p[k + 2]), math.max(p[k + 4], p[k + 6]));
        return 0.0.clamp(lo, hi);
      }

      final x = nearest(i);
      final y = nearest(i + 1);
      if (x * x + y * y <= inner * 1.01) return null;
    }
    return math.sqrt(farthest(p)) * 1.1;
  }

  // A line exported with collapsed handles is still a cubic. Preserve the
  // source distance-to-parameter map even though the ink is a straight line.
  _MeasuredContour? _measureRoundLine(_GroupParts group) {
    final trim = group.trim;
    if (trim != null && (trim.offset.changes || trim.offset.initialValue != 0)) return null;
    final path = group.shapes.singleOrNull;
    final stroke = group.paints.singleOrNull;
    if (path is! LottiePath ||
        path.hasAnimatedGeometry ||
        path.closed ||
        path.vertices.length != 2 ||
        path.outTangents.first.take(2).any((v) => v != 0) ||
        path.inTangents.last.take(2).any((v) => v != 0) ||
        stroke is! LottieStroke ||
        stroke.animatedOpacity != null ||
        stroke.animatedWidth != null ||
        stroke.width <= 0 ||
        stroke.lineCap != 2 ||
        stroke.dashLengths.isNotEmpty) {
      return null;
    }
    return _measureContour(path);
  }

  _MeasuredContour? _dashContour(_GroupParts group, LottiePath path) {
    final stroke = group.stroke;
    if (stroke == null ||
        stroke.dashLengths.isEmpty ||
        stroke.dashOffset?.changes != true ||
        group.trim != null ||
        group.paints.length != 1 ||
        group.shapes.length != 1 ||
        path.hasAnimatedGeometry) {
      return null;
    }

    return _measureContour(path);
  }

  _MeasuredContour? _measureContour(LottiePath path) {
    // Keep the metric path for very large or degenerate contours. A zero
    // length segment makes distance -> t ambiguous at the shared vertex.
    final vertices = path.vertices;
    final count = path.closed ? vertices.length : vertices.length - 1;
    if (count < 1 || count > 256) return null;
    _Point vertex(int i) => (x: double.parse(_fmt(vertices[i][0])), y: double.parse(_fmt(vertices[i][1])));
    _Point control(int i, List<double> tangent) => (
      x: double.parse(_controlAxis(vertices[i][0], tangent[0])),
      y: double.parse(_controlAxis(vertices[i][1], tangent[1])),
    );

    var start = vertex(0);
    final points = [start.x, start.y];
    final knots = <double>[0, 0];
    for (var i = 0; i < count; i++) {
      final next = (i + 1) % vertices.length;
      final a = control(i, path.outTangents[i]);
      final b = control(next, path.inTangents[next]);
      final end = vertex(next);
      points.addAll([a.x, a.y, b.x, b.y, end.x, end.y]);
      if (!_measure(knots, start, a, b, end, i.toDouble(), 1)) return null;
      start = end;
    }
    return (points: points, knots: knots);
  }

  // Use the same default half-unit flatness and subdivision depth as Skia's
  // contour measure. Only the length table uses chords. Rendering retains the
  // original cubic control points, including at a partial dash.
  bool _measure(List<double> knots, _Point p, _Point a, _Point b, _Point q, double t, double step) {
    if (knots.length >= 2048) return false;
    bool curved(_Point control, double fraction) =>
        (control.x - (p.x + (q.x - p.x) * fraction)).abs() > .5 ||
        (control.y - (p.y + (q.y - p.y) * fraction)).abs() > .5;
    if (step > 1 / 256 && (curved(a, 1 / 3) || curved(b, 2 / 3))) {
      final left = _midpoint(p, a);
      final middle = _midpoint(a, b);
      final right = _midpoint(b, q);
      final before = _midpoint(left, middle);
      final after = _midpoint(middle, right);
      final split = _midpoint(before, after);
      final half = step / 2;
      return _measure(knots, p, left, before, split, t, half) &&
          _measure(knots, split, after, right, q, t + half, half);
    }
    final dx = q.x - p.x;
    final dy = q.y - p.y;
    final previous = knots[knots.length - 2];
    final distance = previous + math.sqrt(dx * dx + dy * dy);
    if (!distance.isFinite || distance <= previous) return false;
    knots.addAll([distance, t + step]);
    return true;
  }

  _Point _midpoint(_Point a, _Point b) => (x: (a.x + b.x) * .5, y: (a.y + b.y) * .5);
}

extension _PointGeometry on _Point {
  _Point operator -(_Point other) => (x: x - other.x, y: y - other.y);
  _Point operator *(double scale) => (x: x * scale, y: y * scale);
  double get squared => x * x + y * y;
  double get length => math.sqrt(squared);
  double get angle => math.atan2(y, x);
}

extension _ContourSegment on ({List<double> points, int base}) {
  _Point at(double t) {
    final s = 1 - t;
    double axis(int i) =>
        s * s * s * points[base + i] +
        3 * s * s * t * points[base + i + 2] +
        3 * s * t * t * points[base + i + 4] +
        t * t * t * points[base + i + 6];
    return (x: axis(0), y: axis(1));
  }

  // One third of the derivative gives the tangent handle of a cubic.
  _Point handle(double t) {
    final s = 1 - t;
    double axis(int i) =>
        s * s * (points[base + i + 2] - points[base + i]) +
        2 * s * t * (points[base + i + 4] - points[base + i + 2]) +
        t * t * (points[base + i + 6] - points[base + i + 4]);
    return (x: axis(0), y: axis(1));
  }
}
