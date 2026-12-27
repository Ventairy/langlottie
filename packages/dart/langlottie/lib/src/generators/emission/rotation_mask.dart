part of '../lottie_generator.dart';

extension _RotationMask on _WidgetWriter {
  // For an even-odd fill the stationary shapes are holes precisely when the
  // rotating boundary can never meet them and its center has odd parity.
  // Check the separation at build time and the parity once on the target.
  void _writeRotationMask(
    _HierarchyPaint paint,
    int layerIndex,
    String name,
    int rotatingId,
    LottieGroupTransform transform,
  ) {
    final fill = paint.paint as LottieFill;
    final entry = plan._layers[layerIndex];
    if (fill.fillRule != 2 ||
        fill.palette != null ||
        entry.layer.matte != LottieMatte.none ||
        !plan._customizations.colorByShape.containsKey(fill) ||
        transform.hasScale ||
        transform.positionX != 0 ||
        transform.positionY != 0 ||
        transform.anchorX != 0 ||
        transform.anchorY != 0) {
      return;
    }
    final scale = _layerResolution(entry).factor;
    if (scale <= 0 || !scale.isFinite) return;
    final outer = paint.geometries.where((g) => g.groupId == rotatingId).singleOrNull;
    final holes = paint.geometries.where((g) => g.groupId != rotatingId).toList();
    if (outer == null || holes.isEmpty) return;
    final rim = outer.shape as LottiePath;
    if (!rim.closed || rim.vertices.length < 7) return;
    final extent = _separatedRadius(rim, holes);
    if (extent == null) return;

    String source(_HierarchyGeometry g) => '__treePath${layerIndex}_${g.groupId}_${g.itemIndex}';
    final tile = _pathTile('${name}Rim', fill, scale);
    _rotationMasks.add(name);
    _line(
      '  static final ${name}Rim = Path()..fillType = PathFillType.evenOdd..addPath(${source(outer)}, Offset.zero);',
    );
    _line('  static final ${name}Solid = ${name}Rim.contains(Offset.zero);');
    _line('  static final ${name}Mask = Path()..fillType = PathFillType.evenOdd');
    _line('    ..addRect(const Rect.fromLTRB(-$extent, -$extent, $extent, $extent))');
    for (final hole in holes) {
      _line('    ..addPath(${source(hole)}, Offset.zero)');
    }
    _line('''
    ;

  void ${name}Draw(Canvas canvas, double frame, Paint paint) {
    final tile = _$tile;
    if (!${name}Solid || tile == null || !_fits(canvas, tile, $scale)) {
      canvas.drawPath($name(frame), paint);
      return;
    }
    final angle = _treeGroup${layerIndex}_${rotatingId}_0Rotation(frame);
    final bounds = _${tile}Bounds;
    final step = 1 / (_samples * $scale);
    ${name}Matrix..setIdentity()..rotateZ(angle * math.pi / 180)
      ..translateByDouble(bounds.left, bounds.top, 0, 1)
      ..scaleByDouble(step, step, 1, 1);
    final shader = ImageShader(
      tile._image ?? tile.image(_${tile}Record), TileMode.clamp, TileMode.clamp,
      ${name}Matrix.storage, filterQuality: FilterQuality.low,
    );
    paint.shader = shader;
    canvas.drawPath(${name}Mask, paint);
    paint.shader = null;
    shader.dispose();
  }
''');
  }
}
