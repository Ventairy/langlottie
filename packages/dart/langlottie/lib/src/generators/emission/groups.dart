part of '../lottie_generator.dart';

extension _GroupDrawing on _WidgetWriter {
  String _groupPosition(LottieAnimatedScalar? animation, {required double fallback, required String method}) {
    if (animation?.changes ?? false) return '$method(frame)';
    return _fmt(animation?.initialValue ?? fallback);
  }

  Map<LottieGroupTransform, String> _flatGroupTransformPrefixes(LottieLayer layer, int layerIndex) {
    final prefixes = <LottieGroupTransform, String>{};
    for (var i = 0; i < layer.shapeGroups.length; i++) {
      final transforms = plan._groupTransforms(layer.shapeGroups[i]);
      for (var j = 0; j < transforms.length; j++) {
        prefixes.putIfAbsent(transforms[j], () => '_group${layerIndex}_${i}_$j');
      }
    }
    return prefixes;
  }

  void _writeShapeGroups(
    LottieLayer layer,
    int layerIndex, {
    required _LottieRenderMode renderMode,
  }) {
    final shapeTree = plan._shapeTreeFor(layer);
    if (shapeTree != null) {
      _writeHierarchyGroup(
        shapeTree,
        layerIndex,
        plan._hierarchyGroupIds(shapeTree),
        inheritedOpacity: 1,
        renderMode: renderMode,
      );
      return;
    }
    var from = layer.shapeGroups.length - 1;
    final run = plan._backdropGroups;
    if (run != null && run.entry.index == layerIndex) {
      _writeFlatGroups(layer, layerIndex, renderMode: renderMode, from: from, through: run.last + 1);
      _writeBackdropCall();
      from = run.first - 1;
    }
    _writeFlatGroups(layer, layerIndex, renderMode: renderMode, from: from, through: 0);
  }

  void _writeFlatGroups(
    LottieLayer layer,
    int layerIndex, {
    required _LottieRenderMode renderMode,
    required int from,
    required int through,
  }) {
    if (from < through) return;
    final prefixes = _flatGroupTransformPrefixes(layer, layerIndex);
    final active = <LottieGroupTransform>[];
    for (var groupIndex = from; groupIndex >= through; groupIndex--) {
      final group = layer.shapeGroups[groupIndex];
      if (plan._isDefinitelyEmptyGroup(group) || plan._groupParts(group).shapes.isEmpty) continue;
      final ancestors = group.ancestorTransforms.where(_hasGroupGeometryTransform).toList();
      var shared = 0;
      while (shared < active.length && shared < ancestors.length && identical(active[shared], ancestors[shared])) {
        shared++;
      }
      while (active.length > shared) {
        active.removeLast();
        _line('    canvas.restore();');
      }
      for (final transform in ancestors.skip(shared)) {
        _line('    canvas.save();');
        _writeGroupTransform(transform, prefixes[transform]!);
        active.add(transform);
      }
      _writeDrawGroup(group, prefixes, layerIndex: layerIndex, groupIndex: groupIndex, renderMode: renderMode);
    }
    for (final _ in active) {
      _line('    canvas.restore();');
    }
  }

  void _writeGroupTransform(LottieGroupTransform transform, String prefix) {
    if (!_hasGroupGeometryTransform(transform)) return;
    final x = _groupPosition(transform.animatedPositionX, fallback: transform.positionX, method: '${prefix}X');
    final y = _groupPosition(transform.animatedPositionY, fallback: transform.positionY, method: '${prefix}Y');
    if (x != '0' || y != '0') _line('    canvas.translate($x, $y);');
    if (transform.animatedRotation != null || transform.rotation != 0) {
      final angle = transform.animatedRotation == null ? _fmt(transform.rotation) : '${prefix}Rotation(frame)';
      _line('    canvas.rotate($angle * math.pi / 180);');
    }
    if (transform.hasScale) {
      final sx = transform.animatedScaleX == null ? _fmt(transform.scaleX / 100) : '${prefix}ScaleX(frame) / 100';
      if (_hasUniformAnimatedScale(transform)) {
        _line('    canvas.scale($sx);');
      } else {
        final sy = transform.animatedScaleY == null ? _fmt(transform.scaleY / 100) : '${prefix}ScaleY(frame) / 100';
        _line('    canvas.scale($sx, $sy);');
      }
    }
    if (transform.anchorX != 0 || transform.anchorY != 0) {
      _line('    canvas.translate(${_fmt(-transform.anchorX)}, ${_fmt(-transform.anchorY)});');
    }
  }

  void _writeDrawGroup(
    LottieGroup group,
    Map<LottieGroupTransform, String> prefixes, {
    required int layerIndex,
    required int groupIndex,
    required _LottieRenderMode renderMode,
  }) {
    final parts = plan._groupParts(group);
    final trim = parts.trim;

    _line('    // Group: ${_dartDocText(group.name)}');
    final transforms = group.items.whereType<LottieGroupTransform>();
    final hasTransform =
        transforms.any(_hasGroupGeometryTransform) || _scaledTrims.contains('${layerIndex}_$groupIndex');
    final repeater = group.repeater;
    if (hasTransform || repeater != null) _line('    canvas.save();');
    for (final transform in transforms) {
      _writeGroupTransform(transform, prefixes[transform]!);
    }
    final groupOpacity = plan
        ._groupTransforms(group)
        .fold<double>(1, (opacity, transform) => opacity * transform.opacity / 100);
    if (trim != null) {
      _writeDrawTrimmedGroup(
        layerIndex: layerIndex,
        groupIndex: groupIndex,
        paints: parts.paints,
        trim: trim,
        groupOpacity: groupOpacity,
        renderMode: renderMode,
      );
      if (hasTransform) {
        _line('    canvas.restore();');
      }
      return;
    }
    if (repeater != null) {
      final last = repeater.copies - 1;
      final start = _fmt(repeater.startOpacity);
      final step = (repeater.endOpacity - repeater.startOpacity) / repeater.copies;
      final opacity = step == 0 ? start : '($start + copy * ${_fmt(step)})';
      _line('    final repeatOpacity$groupIndex = layerOpacity;');
      // Composite mode 1 places the original rectangle above its later copies.
      if (last > 0 && (repeater.dx != 0 || repeater.dy != 0)) {
        _line('    canvas.translate(${_fmt(last * repeater.dx)}, ${_fmt(last * repeater.dy)});');
      }
      _line('    for (var copy = $last; copy >= 0; copy--) {');
      _line('    final layerOpacity = repeatOpacity$groupIndex * $opacity;');
    }
    _writeGroupPaints(
      parts,
      layerIndex: layerIndex,
      groupIndex: groupIndex,
      groupOpacity: groupOpacity,
      renderMode: renderMode,
    );
    if (repeater != null) {
      if (repeater.dx != 0 || repeater.dy != 0) {
        _line('    canvas.translate(${_fmt(-repeater.dx)}, ${_fmt(-repeater.dy)});');
      }
      _line('    }');
    }
    if (hasTransform || repeater != null) {
      _line('    canvas.restore();');
    }
  }

  void _writeGroupPaints(
    _GroupParts parts, {
    required int layerIndex,
    required int groupIndex,
    required double groupOpacity,
    required _LottieRenderMode renderMode,
  }) {
    final id = '${layerIndex}_$groupIndex';
    if (_capsules.contains(id)) {
      _writeCapsule(id, parts.stroke!, groupOpacity, renderMode);
      return;
    }
    if (parts._compoundFill) {
      _writeDrawCompoundFillPath(
        parts,
        layerIndex: layerIndex,
        groupIndex: groupIndex,
        groupOpacity: groupOpacity,
        renderMode: renderMode,
      );
    }
    if (parts._compoundStroke) {
      _writeDrawCompoundStrokePath(
        parts,
        layerIndex: layerIndex,
        groupIndex: groupIndex,
        groupOpacity: groupOpacity,
        renderMode: renderMode,
      );
      return;
    }
    final paints = parts._compoundFill ? parts.paints.whereType<LottieStroke>().toList() : parts.paints;
    if (paints.isEmpty) return;
    for (final (index, shape) in parts.shapes.indexed) {
      final suffix = '${groupIndex}_$index';
      final name = '${layerIndex}_$suffix';
      if (renderMode == _LottieRenderMode.normal && shape is LottiePath && paints.singleOrNull is LottieFill) {
        final fill = paints.single as LottieFill;
        if (fill.palette == null && _writeMorphFill(name, shape, fill, groupOpacity)) continue;
      }
      final geometry = switch (shape) {
        LottieRect() => _rectDraw(shape, name: '_rrect$name', suffix: suffix),
        LottieEllipse() => _ellipseDraw(shape, name: '_ellipseRect$name', suffix: suffix),
        LottiePath() => _pathDraw(shape, name: '__path$name', suffix: suffix, shared: paints.length > 1),
        _ => throw StateError('Unsupported draw geometry: ${shape.runtimeType}.'),
      };
      _writePaints(
        paints,
        groupOpacity,
        renderMode: renderMode,
        path: geometry.path,
        draw: geometry.draw,
        suffix: suffix,
        staticGeometry: geometry.fixed,
        textureScale: paints.length == 1 && shape is LottiePath ? _textureScale(layerIndex, groupIndex, [shape]) : null,
      );
    }
  }

  bool _hasGroupGeometryTransform(LottieGroupTransform transform) {
    return (transform.animatedPositionX?.changes ?? false) ||
        (transform.animatedPositionY?.changes ?? false) ||
        (transform.animatedPositionX?.initialValue ?? transform.positionX) != transform.anchorX ||
        (transform.animatedPositionY?.initialValue ?? transform.positionY) != transform.anchorY ||
        transform.animatedRotation != null ||
        transform.rotation != 0 ||
        transform.hasScale;
  }
}
