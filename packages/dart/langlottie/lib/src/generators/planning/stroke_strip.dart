part of '../lottie_generator.dart';

typedef _StrokeStrip = ({List<int> stops, double radius});

extension _StrokeStripPlanning on _WidgetWriter {
  // Only an opaque, round stroke can safely overlap itself without applying
  // opacity twice. A runtime override or transform can still take the path.
  _StrokeStrip? _planStrokeStrip(_GroupParts group) {
    if (_strips.length >= 4) return null;
    final path = group.shapes.singleOrNull;
    final stroke = group.paints.singleOrNull;
    final trim = group.trim!;
    if (path is! LottiePath ||
        path.hasAnimatedGeometry ||
        path.closed ||
        path.vertices.length < 4 ||
        stroke is! LottieStroke ||
        stroke.animatedWidth != null ||
        stroke.animatedOpacity != null ||
        stroke.opacity != 100 ||
        stroke.width < 2 ||
        stroke.dashLengths.isNotEmpty ||
        stroke.lineCap != 2 ||
        stroke.lineJoin != 2 ||
        trim.start.changes ||
        trim.start.initialValue != 0 ||
        trim.offset.changes ||
        trim.offset.initialValue != 0 ||
        !trim.end.changes) {
      return null;
    }
    final contour = _measureContour(path);
    if (contour == null) return null;
    final knots = contour.knots;
    final radius = double.parse(_fmt(stroke.width)) / 2;
    final total = knots[knots.length - 2];
    final points = <_Point>[(x: contour.points[0], y: contour.points[1])];
    final times = <int>[0];
    final normals = <_Point>[];
    for (var i = 2; i < knots.length; i += 2) {
      final segment = knots[i - 1].floor();
      final cubic = (points: contour.points, base: segment * 6);

      // Subdivide within each contour knot. Bounding both control offsets
      // from a linear cubic also bounds the moving tip between samples.
      bool append(double u, double v, double from, double to, int depth) {
        if (depth > 6 || points.length >= 384) return false;
        final p = points.last;
        final q = cubic.at(v);
        final edge = q - p;
        final h = edge * (1 / 3);
        if ((cubic.handle(u) * (v - u) - h).length > .08 || (cubic.handle(v) * (v - u) - h).length > .08) {
          final mid = (u + v) * .5;
          final distance = (from + to) * .5;
          return append(u, mid, from, distance, depth + 1) && append(mid, v, distance, to, depth + 1);
        }
        final length = edge.length;
        final time = (to / total * 10000000).round();
        if (length < .01 || time <= times.last) return false;
        points.add(q);
        normals.add((x: -edge.y / length, y: edge.x / length));
        times.add(time);
        return true;
      }

      if (!append(knots[i - 1] - segment, knots[i + 1] - segment, knots[i - 2], knots[i], 0)) return null;
    }

    final stops = <int>[];
    for (final (i, p) in points.indexed) {
      final a = normals[i == 0 ? 0 : i - 1];
      final b = normals[i == normals.length ? i - 1 : i];
      final dot = a.x * b.x + a.y * b.y;
      if (dot < .92 || radius * (math.sqrt(2 / (1 + dot)) - 1) > .08) return null;
      final factor = 32768 / (1 + dot);
      stops.addAll([
        times[i],
        (p.x * 1024).round(),
        (p.y * 1024).round(),
        ((a.x + b.x) * factor).round(),
        ((a.y + b.y) * factor).round(),
      ]);
    }
    return (stops: stops, radius: radius);
  }
}
