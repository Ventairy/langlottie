part of '../lottie_generator.dart';

typedef _GroupRun = ({_LayerEntry entry, int first, int last});

/// Select supporting fields and decide whether a fixed background can be cached.
extension _PainterResources on LottieGenerator {
  bool _canRecord(_LayerEntry entry) {
    final layer = entry.layer;
    return layer.matte == LottieMatte.none &&
        layer.parentIndex == null &&
        layer.referenceId == null &&
        layer.text == null &&
        !_isDefinitelyEmptyLayer(entry) &&
        (layer.outPoint <= layer.inPoint || layer.inPoint <= animation.inPoint && layer.outPoint >= animation.outPoint);
  }

  // Only consecutive bottom layers can be flattened without reordering
  // other content. A matte and its target must always stay together.
  List<_LayerEntry> _fixedBackground() {
    final layers = _stack(null);
    if (layers.length < 2 || _still) return const [];
    final background = <_LayerEntry>[];
    var paints = 0;
    for (final entry in layers.reversed) {
      final layer = entry.layer;
      if (!_canRecord(entry) || _properties(layer).any((p) => p?.animated ?? false)) {
        break;
      }
      background.add(entry);
      for (final item in _layerShapes(layer)) {
        if (item is LottieFill || item is LottieStroke) paints++;
      }
    }
    return paints >= 4 ? background : const [];
  }

  Iterable<LottieShape> get _backgroundItems sync* {
    for (final entry in _backdropLayers) {
      yield* _layerShapes(entry.layer);
    }
    if (_backdropGroups case final run?) {
      for (final group in run.entry.layer.shapeGroups.getRange(run.first, run.last + 1)) {
        yield* group.items;
      }
    }
  }

  // Preserve paint order. Record just the most expensive consecutive run
  // within a root layer, leaving animated siblings above and below it.
  _GroupRun? _fixedGroupRun() {
    if (_still || _backdropLayers.isNotEmpty) return null;
    final stack = _stack(null);
    _GroupRun? best;
    var minimum = 4;
    for (final (i, entry) in stack.indexed) {
      final layer = entry.layer;
      if (!_canRecord(entry) ||
          layer.masks.isNotEmpty ||
          i + 1 < stack.length && stack[i + 1].layer.matte != LottieMatte.none ||
          _shapeTreeFor(layer) != null ||
          !_hasIdentityPlacement(layer)) {
        continue;
      }
      var first = 0;
      var draws = 0;
      for (final (index, group) in layer.shapeGroups.indexed) {
        if (group.repeater != null ||
            _groupTransforms(group).any(_animatedTransform) ||
            !group.items.every(_isFixedItem)) {
          draws = 0;
          first = index + 1;
          continue;
        }
        if (_isDefinitelyEmptyGroup(group)) continue;
        final parts = _groupParts(group);
        if (parts.shapes.isEmpty) continue;
        draws += parts.paints.length;
        if (draws >= minimum) {
          best = (entry: entry, first: first, last: index);
          minimum = draws + 1;
        }
      }
    }
    return best;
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
