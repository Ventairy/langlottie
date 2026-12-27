part of '../lottie_generator.dart';

extension _TrimArcDrawing on _WidgetWriter {
  void _writeArcData(String id, _TrimArc arc) {
    _line('  static final _circle$id = Rect.fromCircle(');
    _line('    center: const Offset(${arc.center.x}, ${arc.center.y}), radius: ${arc.radius},');
    _line('  );');
    _line('  static const _angles$id = <double>[${arc.stops.map(_dashLiteral).join(', ')}];');
  }

  void _writeArcStroke(
    String id,
    String start,
    String end,
    LottieStroke stroke,
    double opacity,
    _LottieRenderMode mode,
  ) {
    // Limit the measured .05 unit fit to .15 physical pixels. Keep the
    // source cubic for zoom, skew or projection beyond that threshold.
    final color = _colorReference(stroke, 'layerOpacity * ${_fmt(opacity * stroke.opacity / 100)}');
    _line('    if (_withinScale(canvas, 3)) {');
    _line('      final from = _trimSample(_angles$id, $start);');
    _line('      final to = _trimSample(_angles$id, $end);');
    _line('      if (from != to) {');
    _line('        final ink = ${mode.strokePaint}..color = $color');
    _line('          ..strokeWidth = ${_fmt(stroke.width)}..strokeCap = StrokeCap.round;');
    _line('        canvas.drawArc(_circle$id, from, to - from, false, ink);');
    _line('      }');
    _line('    } else {');
  }
}
