part of '../lottie_generator.dart';

extension _DashSegments on _WidgetWriter {
  void _writeContour(String name, _MeasuredContour contour, String pattern, String period) {
    String values(List<double> items) => 'const <double>[${items.map(_dashLiteral).join(', ')}]';
    _line('    return _drawDashes(');
    _line('      ${name}Buffer..reset(), $pattern, $period, phase,');
    _line('      ${values(contour.points)},');
    _line('      ${values(contour.knots)},');
    _line('    );');
  }

  void _writeDashSegments() {
    _line('''
  static Path _drawDashes(
    Path path,
    List<double> ranges,
    double period,
    double phase,
    List<double> points,
    List<double> knots,
  ) {
    final length = knots[knots.length - 2];
    var knot = 2;
    var base = -phase;
    while (base < length) {
      for (var index = 0; index < ranges.length; index += 2) {
        final start = math.max(0.0, base + ranges[index]);
        if (start >= length) break;
        final end = math.min(length, base + ranges[index + 1]);
        if (end <= start) continue;
        while (knots[knot] < start) { knot += 2; }
        final from = _dashParameter(knots, knot, start);
        while (knots[knot] < end) { knot += 2; }
        final to = _dashParameter(knots, knot, end);
        final first = from.floor();
        for (var curve = first; curve < to; curve++) {
          final i = curve * 6;
          final u = curve == first ? from - curve : 0.0;
          final v = math.min(1.0, to - curve);
          final x = points[i], y = points[i + 1];
          final ax = points[i + 2], ay = points[i + 3];
          final bx = points[i + 4], by = points[i + 5];
          final cx = points[i + 6], cy = points[i + 7];
          // Restrict the original cubic to [u, v] using its endpoints
          // and tangents. Adjacent pieces stay in the same contour.
${_endpoint('u')}
${_endpoint('v')}
          if (curve == first) path.moveTo(xu, yu);
          final span = v - u;
          path.cubicTo(
            xu + dxu * span, yu + dyu * span,
            xv - dxv * span, yv - dyv * span, xv, yv,
          );
        }
      }
      final next = base + period;
      if (next <= base) break;
      base = next;
    }
    return path;
  }

  static double _dashParameter(List<double> knots, int index, double distance) {
    final fraction = (distance - knots[index - 2]) / (knots[index] - knots[index - 2]);
    final start = knots[index - 1];
    return start + fraction * (knots[index + 1] - start);
  }
''');
  }

  // Generate scalar arithmetic instead of constructing a point or a temporary
  // native Path for every dash. The derivative is divided by three here.
  String _endpoint(String t) {
    final s = 's$t';
    return '''
          final $s = 1.0 - $t;
          final x$t = $s * $s * $s * x + 3 * $s * $s * $t * ax + 3 * $s * $t * $t * bx + $t * $t * $t * cx;
          final y$t = $s * $s * $s * y + 3 * $s * $s * $t * ay + 3 * $s * $t * $t * by + $t * $t * $t * cy;
          final dx$t = $s * $s * (ax - x) + 2 * $s * $t * (bx - ax) + $t * $t * (cx - bx);
          final dy$t = $s * $s * (ay - y) + 2 * $s * $t * (by - ay) + $t * $t * (cy - by);''';
  }
}
