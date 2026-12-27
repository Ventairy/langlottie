part of '../lottie_generator.dart';

extension _HierarchyPaths on _WidgetWriter {
  void _writeHierarchyCompoundPathData(int layerIndex, LottieGroup shapeTree) {
    final animatedPaintPaths = <String, String>{};
    final groupIds = plan._hierarchyGroupIds(shapeTree);
    final transparentGroups = plan._transparentHierarchyGroups(shapeTree);
    for (final entry in groupIds.entries) {
      if (transparentGroups.contains(entry.key)) continue;
      for (final paint in plan._hierarchyPaints(entry.key, groupIds)) {
        final fillRule = switch (paint.paint) {
          LottieFill(:final fillRule) => fillRule,
          _ => 1,
        };
        final name = '_treePaintPath${layerIndex}_${entry.value}_${paint.pathIndex}';
        final rotating = entry.key.rotatingChildWithSharedFill;
        if (rotating != null) {
          _writeRotatingCompoundPath(
            paint,
            layerIndex: layerIndex,
            name: name,
            rotatingId: groupIds[rotating]!,
            transform: rotating.items.whereType<LottieGroupTransform>().single,
          );
          continue;
        }
        final dynamicGeometries = paint.geometries
            .where(
              (geometry) => geometry.shape is LottiePath && (geometry.shape as LottiePath).hasAnimatedGeometry,
            )
            .toList();
        final dependencies = <String>[
          for (final geometry in dynamicGeometries) '__treePath${layerIndex}_${geometry.groupId}_${geometry.itemIndex}',
        ];
        if (dependencies.isEmpty) {
          _line('  static final Path $name = Path()');
          if (fillRule == 2) _line('    ..fillType = PathFillType.evenOdd');
          for (final geometry in paint.geometries) {
            _writeHierarchyGeometry(layerIndex, geometry);
          }
          _line('  ;');
          _line();
          continue;
        }
        final fingerprint =
            '$fillRule|${paint.geometries.map((geometry) => '${geometry.groupId}:${geometry.itemIndex}:${_matrix4Literal(geometry.transform)}').join('|')}';
        final shared = animatedPaintPaths[fingerprint];
        if (shared != null) {
          _line('  Path $name(double frame) => $shared(frame);');
          _line();
          continue;
        }
        animatedPaintPaths[fingerprint] = name;
        // Cache static contours and matrices once. Dynamic addPath calls do not
        // allocate a matrix or a temporary Path on each repaint.
        for (var index = 0; index < paint.geometries.length; index++) {
          final geometry = paint.geometries[index];
          if (dynamicGeometries.contains(geometry)) {
            if (!plan._isIdentityTransform(geometry.transform)) {
              _usesMatrices = true;
              _line(
                '  static final Float64List ${name}Matrix$index = Float64List.fromList(${_matrix4Literal(geometry.transform)});',
              );
            }
            continue;
          }
          _line('  static final Path ${name}Static$index = Path()');
          _writeHierarchyGeometry(layerIndex, geometry);
          _line('  ;');
        }
        _writeCompoundCacheStart(name: name, dependencies: dependencies.toSet().toList());
        if (fillRule == 2) _line('    ..fillType = PathFillType.evenOdd');
        for (var index = 0; index < paint.geometries.length; index++) {
          final geometry = paint.geometries[index];
          if (!dynamicGeometries.contains(geometry)) {
            _line('    ..addPath(${name}Static$index, Offset.zero)');
            continue;
          }
          final matrix = plan._isIdentityTransform(geometry.transform) ? '' : ', matrix4: ${name}Matrix$index';
          _line(
            '    ..addPath(__treePath${layerIndex}_${geometry.groupId}_${geometry.itemIndex}Value, Offset.zero$matrix)',
          );
        }
        _line('  ;');
        _writeCompoundCacheEnd(name: name);
        _line();
      }
    }
  }

  void _writeRotatingCompoundPath(
    _HierarchyPaint paint, {
    required int layerIndex,
    required String name,
    required int rotatingId,
    required LottieGroupTransform transform,
  }) {
    _writeRotationMask(paint, layerIndex, name, rotatingId, transform);
    _line('  final Matrix4 ${name}Matrix = Matrix4.identity();');
    _line('  final Path ${name}Value = Path();');
    _line('  double? ${name}Angle;');
    _line('  Path $name(double frame) {');
    _line('    final angle = _treeGroup${layerIndex}_${rotatingId}_0Rotation(frame);');
    _line('    if (angle == ${name}Angle) return ${name}Value;');
    _line('    ${name}Angle = angle;');
    _line('    ${name}Matrix..setIdentity()');
    if (transform.positionX != 0 || transform.positionY != 0) {
      _line('      ..translateByDouble(${_fmt(transform.positionX)}, ${_fmt(transform.positionY)}, 0, 1)');
    }
    _line('      ..rotateZ(angle * math.pi / 180)');
    if (transform.hasScale) {
      _line('      ..scaleByDouble(${_fmt(transform.scaleX / 100)}, ${_fmt(transform.scaleY / 100)}, 1, 1)');
    }
    if (transform.anchorX != 0 || transform.anchorY != 0) {
      _line('      ..translateByDouble(${_fmt(-transform.anchorX)}, ${_fmt(-transform.anchorY)}, 0, 1)');
    }
    _line('    ;');
    _line('    return ${name}Value..reset()');
    if ((paint.paint as LottieFill).fillRule == 2) _line('      ..fillType = PathFillType.evenOdd');
    for (final geometry in paint.geometries) {
      final path = '__treePath${layerIndex}_${geometry.groupId}_${geometry.itemIndex}';
      final matrix = geometry.groupId == rotatingId ? ', matrix4: ${name}Matrix.storage' : '';
      _line('      ..addPath($path, Offset.zero$matrix)');
    }
    _line('    ;');
    _line('  }');
  }

  void _writeHierarchyGeometry(int layerIndex, _HierarchyGeometry geometry) {
    final shape = geometry.shape;
    final transform = geometry.transform;
    if (plan._isIdentityTransform(transform)) {
      if (shape is LottieRect) {
        _line('    ..addRRect(${_rrectExpression(shape)})');
      } else if (shape is LottieEllipse) {
        _line('    ..addOval(${_ellipseRectExpression(shape)})');
      } else if (shape is LottiePath) {
        _line('    ..addPath(__treePath${layerIndex}_${geometry.groupId}_${geometry.itemIndex}, Offset.zero)');
      }
      return;
    }

    _usesMatrices = true;
    final source = switch (shape) {
      LottieRect() => '(Path()..addRRect(${_rrectExpression(shape)}))',
      LottieEllipse() => '(Path()..addOval(${_ellipseRectExpression(shape)}))',
      LottiePath() => '__treePath${layerIndex}_${geometry.groupId}_${geometry.itemIndex}',
      _ => throw StateError('Unsupported hierarchical Lottie geometry: ${shape.runtimeType}.'),
    };
    _line('    ..addPath(');
    _line('      $source,');
    _line('      Offset.zero,');
    _line('      matrix4: Float64List.fromList(${_matrix4Literal(transform)}),');
    _line('    )');
  }

  String _matrix4Literal(_AffineTransform transform) {
    return '<double>['
        '${_fmt(plan._normalizedMatrixValue(transform.a))}, ${_fmt(plan._normalizedMatrixValue(transform.b))}, 0, 0, '
        '${_fmt(plan._normalizedMatrixValue(transform.c))}, ${_fmt(plan._normalizedMatrixValue(transform.d))}, 0, 0, '
        '0, 0, 1, 0, '
        '${_fmt(plan._normalizedMatrixValue(transform.tx))}, ${_fmt(plan._normalizedMatrixValue(transform.ty))}, 0, 1]';
  }
}
