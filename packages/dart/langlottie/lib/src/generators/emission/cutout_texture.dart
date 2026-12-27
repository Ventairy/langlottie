part of '../lottie_generator.dart';

extension _CutoutSampling on _WidgetWriter {
  // Subtract stationary holes once. The moving hole is a small inverted
  // alpha texture in stroke-local coordinates. Only its transform changes.
  // Drawing the target once keeps overlapping holes transparent.
  void _writeCutoutTexture(int id, List<_Cutout> clips, _CutoutTexture spec) {
    final target = spec.target;
    final shape = plan._groupParts(target.layer.shapeGroups.single).shapes.single;
    final name = '${target.index}_0_0';
    var artwork = switch (shape) {
      LottieEllipse() => '(Path()..addOval(_ellipseRect$name))',
      LottieRect() => '(Path()..addRRect(_rrect$name))',
      LottiePath() => '__path$name',
      _ => throw StateError('Expected a static filled path'),
    };
    for (final (index, clip) in clips.indexed) {
      if (!clip.moving) artwork = 'Path.combine(PathOperation.difference, $artwork, _cutout${id}_$index)';
    }

    final fill = spec.fill;
    final color = _colorToHex((fill.colorR, fill.colorG, fill.colorB, fill.colorA));
    _textures['mask$id'] = _TileGrid(
      width: spec.width.toDouble(),
      height: spec.height.toDouble(),
      padding: 0,
      color: plan._customizations.colorByShape[fill]!.name,
    );
    final moving = '${id}_${spec.moving}';
    _line('''
  static final _masked$id = $artwork;
  final _maskPaint$id = Paint();

  void _recordMask$id(Canvas canvas) {
    const tile = Rect.fromLTWH(${spec.x}, ${spec.y}, ${spec.width}, ${spec.height});
    canvas.scale(_samples);
    canvas.translate(-tile.left, -tile.top);
    final inverted = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(tile.inflate(4))
      ..addPath(_cutout$moving, Offset.zero);
    canvas.drawPath(inverted, Paint()..color = const Color($color));
  }

  void _drawMasked$id(Canvas canvas, double frame, double opacity) {
    _place$moving(frame);
    _cutoutMatrix
      ..translateByDouble(${spec.x}, ${spec.y}, 0, 1)
      ..scaleByDouble(1 / _samples, 1 / _samples, 1, 1);
    final shader = ImageShader(
      _mask$id!._image ?? _mask$id!.image(_recordMask$id), TileMode.clamp, TileMode.clamp,
      _cutoutMatrix.storage, filterQuality: FilterQuality.low,
    );
    _maskPaint$id
      ..color = _dotdartApplyOpacity(const Color(0xffffffff), opacity)
      ..shader = shader;
    canvas.drawPath(_masked$id, _maskPaint$id);
    _maskPaint$id.shader = null;
    shader.dispose();
  }
''');
  }
}
