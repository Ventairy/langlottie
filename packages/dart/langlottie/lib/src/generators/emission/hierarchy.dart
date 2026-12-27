part of '../lottie_generator.dart';

extension _HierarchyDrawing on _WidgetWriter {
  void _writeHierarchyGroup(
    LottieGroup group,
    int layerIndex,
    Map<LottieGroup, int> groupIds, {
    required double inheritedOpacity,
    required _LottieRenderMode renderMode,
  }) {
    final groupId = groupIds[group]!;
    final transforms = group.items.whereType<LottieGroupTransform>().toList();
    final groupOpacity = transforms.fold<double>(
      inheritedOpacity,
      (opacity, transform) => opacity * transform.opacity / 100,
    );
    if (groupOpacity <= 0 || !plan._hasHierarchyPaint(group, groupIds, inheritedOpacity)) return;

    final hasTransform = transforms.any(_hasGroupGeometryTransform);
    _line('    // Group: ${_dartDocText(group.name)}');
    if (hasTransform) _line('    canvas.save();');
    for (var transformIndex = 0; transformIndex < transforms.length; transformIndex++) {
      _writeGroupTransform(transforms[transformIndex], '_treeGroup${layerIndex}_${groupId}_$transformIndex');
    }

    final paints = <int, _HierarchyPaint>{
      for (final paint in plan._hierarchyPaints(group, groupIds)) paint.itemIndex: paint,
    };
    for (var itemIndex = group.items.length - 1; itemIndex >= 0; itemIndex--) {
      final item = group.items[itemIndex];
      final paint = paints[itemIndex];
      if (paint != null) {
        _writeHierarchyPaint(
          layerIndex,
          groupId,
          paint,
          group,
          groupOpacity,
          renderMode: renderMode,
        );
      } else if (item is LottieGroup) {
        _writeHierarchyGroup(
          item,
          layerIndex,
          groupIds,
          inheritedOpacity: groupOpacity,
          renderMode: renderMode,
        );
      }
    }

    if (hasTransform) _line('    canvas.restore();');
  }

  void _writeHierarchyPaint(
    int layerIndex,
    int groupId,
    _HierarchyPaint entry,
    LottieGroup group,
    double groupOpacity, {
    required _LottieRenderMode renderMode,
  }) {
    final name = '_treePaintPath${layerIndex}_${groupId}_${entry.pathIndex}';
    final animated =
        group.rotatingChildWithSharedFill != null ||
        entry.geometries.any(
          (geometry) => geometry.shape is LottiePath && (geometry.shape as LottiePath).hasAnimatedGeometry,
        );
    final pathName = animated ? '$name(frame)' : name;
    final fillPaint = renderMode.fillPaint;
    switch (entry.paint) {
      case final LottieFill fill:
        final opacity = _fmt(fill.opacity / 100 * groupOpacity);
        final setup = _fillSetup(fill, 'layerOpacity * $opacity');
        final paint = 'treeFillPaint${groupId}_${entry.itemIndex}';
        _line('    final $paint = $fillPaint$setup;');
        if (_rotationMasks.contains(name)) {
          _line('    ${name}Draw(canvas, frame, $paint);');
        } else {
          _line('    canvas.drawPath($pathName, $paint);');
        }
      case final LottieStroke stroke:
        _writeStroke(
          stroke,
          groupOpacity,
          renderMode: renderMode,
          paint: 'treeStrokePaint${groupId}_${entry.itemIndex}',
          path: pathName,
          staticGeometry: !animated,
        );
      case _:
        throw StateError('Unsupported hierarchical Lottie paint: ${entry.paint.runtimeType}.');
    }
  }
}
