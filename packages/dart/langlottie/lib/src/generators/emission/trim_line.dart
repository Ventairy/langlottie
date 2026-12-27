part of '../lottie_generator.dart';

extension _TrimLineDrawing on _WidgetWriter {
  bool _writeCapsuleData(String id, _MeasuredContour line, LottieStroke stroke) {
    final p = line.points;
    if (p[0] != p[6] && p[1] != p[7]) return false;
    final r = double.parse(_fmt(stroke.width)) / 2;
    _capsules.add(id);
    _line('  static const _capsule$id = RRect.fromLTRBXY(');
    _line('    ${math.min(p[0], p[6]) - r}, ${math.min(p[1], p[7]) - r},');
    _line('    ${math.max(p[0], p[6]) + r}, ${math.max(p[1], p[7]) + r}, $r, $r,');
    _line('  );');
    return true;
  }

  void _writeCapsule(String id, LottieStroke stroke, double opacity, _LottieRenderMode mode) {
    final color = _colorReference(stroke, 'layerOpacity * ${_fmt(opacity * stroke.opacity / 100)}');
    _line('    canvas.drawRRect(_capsule$id, ${mode.strokePaint}..style = PaintingStyle.fill..color = $color);');
    _line('    ${mode.strokePaint}.style = PaintingStyle.stroke;');
  }

  void _writeTrimLineData(String id, _MeasuredContour line) {
    final k = line.knots;
    final total = k[k.length - 2];
    final stops = <double>[
      for (var i = 0; i < k.length; i += 2) ...[100 * (k[i] / total), k[i + 1]],
    ];
    _line('  static const _line$id = <double>[${stops.map(_dashLiteral).join(', ')}];');
    _line('''
  static double _distance$id(double trim) {
    if (trim <= 0) return 0;
    if (trim >= 100) return $total;
    final t = _trimSample(_line$id, trim);
    return $total * t * t * (3 - 2 * t);
  }
''');
  }

  void _writeLineStroke(
    String id,
    _MeasuredContour line,
    String start,
    String end,
    LottieStroke stroke,
    double opacity,
    _LottieRenderMode mode,
  ) {
    // A stroked drawLine can still generate a new path mask on Skia. A filled
    // RRect is the same round-ended segment and has an analytic fast path.
    final p = line.points;
    final angle = math.atan2(p[7] - p[1], p[6] - p[0]);
    final radius = double.parse(_fmt(stroke.width)) / 2;
    final color = _colorReference(stroke, 'layerOpacity * ${_fmt(opacity * stroke.opacity / 100)}');
    _line('    final from$id = _distance$id($start);');
    _line('    final to$id = _distance$id($end);');
    _line('    if (from$id != to$id) {');
    _line('      canvas.save();');
    _line('      canvas.translate(${p[0]}, ${p[1]});');
    if (angle != 0) _line('      canvas.rotate($angle);');
    _line('''
      final ink = ${mode.strokePaint}..style = PaintingStyle.fill..color = $color;
      canvas.drawRRect(
        RRect.fromLTRBXY(
          math.min(from$id, to$id) - $radius, -$radius,
          math.max(from$id, to$id) + $radius, $radius, $radius, $radius,
        ),
        ink,
      );
      ink.style = PaintingStyle.stroke;
      canvas.restore();
    }''');
  }
}
