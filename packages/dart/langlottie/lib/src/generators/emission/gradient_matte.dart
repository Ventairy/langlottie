part of '../lottie_generator.dart';

extension _GradientMatteDrawing on _WidgetWriter {
  void _writeGradientMattes() {
    for (final spec in _textures.values.whereType<_GradientMatte>()) {
      final id = spec.target.index;
      final bounds = '_rrect${id}_0_0.outerRect';
      _line('''
  bool _drawGradient$id(Canvas canvas, double frame) {
    final tile = _gradient$id;
    if (tile == null) return false;
    canvas.save();''');
      _writePlacements([spec.target]);
      _line('''
    final useImage = _fits(canvas, tile, ${spec.scale});
    if (useImage) {
      final bounds = $bounds;
      if (!tile.drawIfReady(canvas, bounds)) {
        tile.prepare(canvas, bounds, _recordGradient$id);
      }
    }
    canvas.restore();
    return useImage;
  }

  void _recordGradient$id(Canvas canvas) {
    final bounds = $bounds;
    canvas.translate(-bounds.left, -bounds.top);
    canvas.drawRect(bounds, Paint()..shader = ${_paletteReference(spec.content)});
    canvas.drawRect(bounds, Paint()..shader = ${_paletteReference(spec.mask)}..blendMode = BlendMode.dstIn);
  }
''');
    }
  }
}
