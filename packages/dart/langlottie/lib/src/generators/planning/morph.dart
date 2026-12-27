part of '../lottie_generator.dart';

typedef _Cubic = ({_Point start, _Point a, _Point b, _Point end});
typedef _EdgePoint = ({_Point p, _Point n});
typedef _Fan = ({List<List<_EdgePoint>> rings, _Point center});
typedef _Morph = ({
  _Fan? icon,
  _Fan? detail,
  double extent,
  LottieAnimatedScalar timeline,
});

// A solid, star-shaped silhouette can be drawn with one fan and a narrow
// antialiasing strip. The fan must work continuously between keyframes. An
// inflection, a hole or a large change in shape must never flip a triangle.
extension _MorphPlanning on _WidgetWriter {
  _Morph? _planMorph(LottiePath shape) {
    final frames = shape.keyframes;
    if (!shape.hasAnimatedGeometry ||
        !shape.closed ||
        shape.vertices.length < 4 ||
        shape.vertices.length > 64 ||
        frames.length > 48) {
      return null;
    }
    final times = <LottieScalarKeyframe>[];
    for (final (i, frame) in frames.indexed) {
      final k = frame.timing;
      if (i + 1 < frames.length && !k.hold && !frame.end.hasSameGeometry(frames[i + 1].start)) return null;
      // Interpolation beyond the endpoints would also extrapolate the mesh.
      if ((k.outY ?? 0).abs() > 1 || (k.outY ?? 0) < 0 || (k.inY ?? 1).abs() > 1 || (k.inY ?? 1) < 0) return null;
      times.add(
        LottieScalarKeyframe(
          time: k.time,
          start: i.toDouble(),
          hold: k.hold,
          outX: k.outX,
          outY: k.outY,
          inX: k.inX,
          inY: k.inY,
        ),
      );
    }
    final paths = [for (final f in frames) f.start];
    if (paths.any((p) => !p.closed || p.vertices.length != shape.vertices.length)) return null;
    final first = paths.first.vertices;
    double span(int axis) {
      final values = first.map((v) => v[axis]);
      return values.reduce(math.max) - values.reduce(math.min);
    }

    final extent = math.max(span(0), span(1));
    if (extent < 1 || !extent.isFinite) return null;
    // Shorter chords are important at large sizes. At icon sizes they
    // cost more to interpolate and can fold under a one-pixel fringe.
    // Prove each fan separately over its whole range of display scales.
    final icon = _fitFan(paths, extent / 280, extent / 55);
    final detail = _fitFan(paths, extent / 1800, extent / 180);
    if (icon == null && detail == null) return null;
    return (
      icon: icon,
      detail: detail,
      extent: extent,
      timeline: LottieAnimatedScalar(animated: true, keyframes: times),
    );
  }

  _Fan? _fitFan(List<LottiePath> paths, double chordError, double fringe) {
    final samples = [for (final _ in paths) <_Point>[]];
    final budget = math.min(192, 3072 ~/ paths.length);
    final count = paths.first.vertices.length;
    _Point point(LottiePath path, int i, [List<double>? tangent]) => (
      x: path.vertices[i][0] + (tangent?[0] ?? 0),
      y: path.vertices[i][1] + (tangent?[1] ?? 0),
    );

    for (var i = 0; i < count; i++) {
      final j = (i + 1) % count;
      final cubics = [
        for (final p in paths)
          (
            start: point(p, i),
            a: point(p, i, p.outTangents[i]),
            b: point(p, j, p.inTangents[j]),
            end: point(p, j),
          ),
      ];
      if (!_sampleMorph(samples, cubics, chordError, budget, 0)) return null;
    }
    final rings = <List<_EdgePoint>>[];
    for (final poly in samples) {
      final ring = _edgeRing(poly);
      if (ring == null) return null;
      rings.add(ring);
    }
    final center = _fanCenter(rings, fringe);
    if (center == null) return null;
    return (rings: rings, center: center);
  }

  // Moving control points stay close to the same chord fraction for the
  // entire interval if both endpoint poses satisfy this convex bound.
  bool _sampleMorph(List<List<_Point>> samples, List<_Cubic> curves, double error, int budget, int depth) {
    if (depth > 8 || samples.first.length >= budget) return false;
    bool flat({required bool first}) {
      final reference = curves.first;
      final edge = _minus(reference.end, reference.start);
      final control = _minus(first ? reference.a : reference.b, reference.start);
      final t = (_dot(control, edge) / _dot(edge, edge)).clamp(0.0, 1.0);
      if (!t.isFinite) return false;
      for (final c in curves) {
        final delta = _minus(first ? c.a : c.b, _along(c.start, c.end, t));
        if (_dot(delta, delta) > error * error) return false;
      }
      return true;
    }

    if (flat(first: true) && flat(first: false)) {
      for (final (i, curve) in curves.indexed) {
        samples[i].add(curve.start);
      }
      return true;
    }
    final left = <_Cubic>[];
    final right = <_Cubic>[];
    for (final c in curves) {
      final a = _midpoint(c.start, c.a);
      final b = _midpoint(c.a, c.b);
      final d = _midpoint(c.b, c.end);
      final p = _midpoint(a, b);
      final q = _midpoint(b, d);
      final split = _midpoint(p, q);
      left.add((start: c.start, a: a, b: p, end: split));
      right.add((start: split, a: q, b: d, end: c.end));
    }
    return _sampleMorph(samples, left, error, budget, depth + 1) &&
        _sampleMorph(samples, right, error, budget, depth + 1);
  }

  List<_EdgePoint>? _edgeRing(List<_Point> poly) {
    final count = poly.length;
    final normals = <_Point>[];
    for (final (i, a) in poly.indexed) {
      final edge = _minus(poly[(i + 1) % count], a);
      final len = math.sqrt(_dot(edge, edge));
      if (len < 1e-6 || !len.isFinite) return null;
      normals.add((x: -edge.y / len, y: edge.x / len));
    }
    final ring = <_EdgePoint>[];
    for (final (i, p) in poly.indexed) {
      final a = normals[(i + count - 1) % count];
      final b = normals[i];
      final factor = 1 + _dot(a, b);
      if (factor < .2) return null;
      ring.add((p: p, n: (x: (a.x + b.x) / factor, y: (a.y + b.y) / factor)));
    }
    return ring;
  }

  _Point _minus(_Point a, _Point b) => (x: a.x - b.x, y: a.y - b.y);
  _Point _along(_Point a, _Point b, double t) => (x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t);
  double _dot(_Point a, _Point b) => a.x * b.x + a.y * b.y;
  double _cross(_Point a, _Point b) => a.x * b.y - a.y * b.x;

  _Point? _fanCenter(List<List<_EdgePoint>> rings, double width) {
    final first = rings.first;
    final count = first.length;
    final xs = first.map((v) => v.p.x);
    final ys = first.map((v) => v.p.y);
    final l = xs.reduce(math.min);
    final t = ys.reduce(math.min);
    final r = xs.reduce(math.max);
    final b = ys.reduce(math.max);
    var kernel = <_Point>[(x: l, y: t), (x: r, y: t), (x: r, y: b), (x: l, y: b)];
    final clockwise =
        List.generate(count, (i) => _cross(first[i].p, first[(i + 1) % count].p)).reduce((a, b) => a + b) < 0;
    final sign = clockwise ? 1.0 : -1.0;
    // Intersect the inward half-planes. A point in the remaining kernel
    // sees the entire contour of every pose, including its inner fringe.
    for (final ring in rings) {
      for (final (i, v) in ring.indexed) {
        final edge = _minus(ring[(i + 1) % count].p, v.p);
        final inset = width * math.sqrt(_dot(edge, edge));
        double distance(_Point p) => sign * _cross(_minus(p, v.p), edge) - inset;
        final next = <_Point>[];
        var prev = kernel.last;
        var u = distance(prev);
        for (final p in kernel) {
          final d = distance(p);
          if ((d >= 0) != (u >= 0)) next.add(_along(prev, p, u / (u - d)));
          if (d >= 0) next.add(p);
          prev = p;
          u = d;
        }
        if (next.length < 3) return null;
        kernel = next;
      }
    }
    final center = (
      x: kernel.fold<double>(0, (v, p) => v + p.x) / kernel.length,
      y: kernel.fold<double>(0, (v, p) => v + p.y) / kernel.length,
    );
    var winding = 0;
    for (final (i, v) in first.indexed) {
      final p = v.p;
      final q = first[(i + 1) % count].p;
      if ((p.y > center.y) != (q.y > center.y) && p.x + (q.x - p.x) * (center.y - p.y) / (q.y - p.y) > center.x) {
        winding += q.y > p.y ? 1 : -1;
      }
    }
    if (winding.abs() != 1) return null;
    List<_Point> offsets(_EdgePoint a, _EdgePoint b) => [
      for (final v in [a, b])
        for (final w in [-width, width]) (x: v.p.x - center.x + v.n.x * w, y: v.p.y - center.y + v.n.y * w),
    ];
    for (var k = 1; k < rings.length; k++) {
      final a = rings[k - 1];
      final b = rings[k];
      for (var i = 0; i < count; i++) {
        final j = (i + 1) % count;
        final p = offsets(a[i], b[i]);
        final q = offsets(a[j], b[j]);
        if (!_positiveCross(q, p, sign)) return null;
        final edges = [for (var t = 0; t < 4; t++) _minus(q[t], p[t])];
        for (final index in [i, j]) {
          final x = a[index].n;
          final y = b[index].n;
          if (!_positiveCross(edges, [x, x, y, y], 1)) return null;
        }
      }
    }
    if (!clockwise) {
      for (final ring in rings) {
        for (final (i, v) in ring.indexed) {
          ring[i] = (p: v.p, n: (x: -v.n.x, y: -v.n.y));
        }
      }
    }
    return center;
  }

  // Both vectors vary bilinearly with time and fringe width. Their cross
  // product is biquadratic. Check its nine Bernstein coefficients to bound
  // the sign for every in-between pose, including fractional display scales.
  bool _positiveCross(List<_Point> a, List<_Point> b, double sign) {
    final coefficients = List<double>.filled(9, 0);
    for (var i = 0; i < 4; i++) {
      for (var j = 0; j < 4; j++) {
        final index = (i ~/ 2 + j ~/ 2) * 3 + (i % 2 + j % 2);
        coefficients[index] += _cross(a[i], b[j]) * sign;
      }
    }
    return coefficients.every((v) => v.isFinite && v > 1e-8);
  }
}
