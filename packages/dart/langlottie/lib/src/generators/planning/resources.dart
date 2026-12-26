part of '../lottie_generator.dart';

/// Select supporting fields and decide whether a fixed background can be cached.
extension _PainterResources on LottieGenerator {
  int _countBackdropGroups() {
    final entry = _renderLayers.singleOrNull;
    if (entry == null || _isDefinitelyEmptyLayer(entry)) return 0;
    final layer = entry.layer;
    if (layer.referenceId != null ||
        layer.text != null ||
        layer.masks.isNotEmpty ||
        layer.matte != LottieMatte.none ||
        layer.parentIndex != null ||
        layer.shapeGroups.length < 2 ||
        _shapeTreeFor(layer) != null) {
      return 0;
    }

    // The recorded coordinates must be the same as the clipped composition.
    for (final (property, identity) in [
      (layer.opacity, 100.0),
      (layer.positionX, 0.0),
      (layer.positionY, 0.0),
      (layer.rotation, 0.0),
      (layer.scaleX, 100.0),
      (layer.scaleY, 100.0),
    ]) {
      if ((property?.changes ?? false) || (property?.initialValue ?? identity) != identity) return 0;
    }
    if ((layer.anchorX ?? 0) != 0 || (layer.anchorY ?? 0) != 0) return 0;
    if (!layer.shapeGroups
        .expand((group) => group.items)
        .whereType<LottieStroke>()
        .any((stroke) => stroke.canDraw && (stroke.animatedOpacity != null || stroke.animatedWidth != null))) {
      return 0;
    }

    // Stop at the first changing group. Moving even one paint across it changes compositing.
    var count = 0;
    var draws = 0;
    for (final group in layer.shapeGroups.reversed) {
      if (group.repeater != null ||
          _groupTransforms(group).any(_animatedTransform) ||
          !group.items.every(_isFixedItem)) {
        break;
      }
      count++;
      if (!_isDefinitelyEmptyGroup(group)) {
        final parts = _groupParts(group);
        if (parts.shapes.isNotEmpty) draws += parts.paints.length;
      }
    }
    return draws >= 4 ? count : 0;
  }

  bool _isFixedItem(LottieShape item) => switch (item) {
    LottieRect() => !item.hasAnimatedGeometry,
    LottieEllipse() => !item.hasAnimatedSize,
    LottiePath() => !item.hasAnimatedGeometry,
    LottieFill() => item.palette == null,
    LottieStroke() =>
      item.palette == null && item.animatedWidth == null && item.animatedOpacity == null && item.dashLengths.isEmpty,
    LottieGroupTransform() => true,
    LottieGroup() || LottieTrimPath() => false,
  };

  bool _usesShape<T extends LottieShape>() {
    for (final entry in _renderLayers) {
      if (_isDefinitelyEmptyLayer(entry)) continue;
      final layer = entry.layer;
      if (T == LottieFill && _layerUsesPaint<LottieFill>(layer)) return true;
      if (T == LottieStroke && _layerUsesPaint<LottieStroke>(layer)) return true;
      if (T != LottieTrimPath || _shapeTreeFor(layer) != null) continue;
      for (final group in layer.shapeGroups) {
        if (_isDefinitelyEmptyGroup(group)) continue;
        final parts = _groupParts(group);
        if (parts.shapes.isNotEmpty && (parts.fill != null || parts.stroke != null) && parts.trim != null) return true;
      }
    }

    return false;
  }
}
