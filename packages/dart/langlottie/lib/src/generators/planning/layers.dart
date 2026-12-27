part of '../lottie_generator.dart';

/// Resolve visible compositions and parent chains in the original layer order.
extension _CompositionLayers on LottieGenerator {
  bool _hasIdentityPlacement(LottieLayer layer) {
    bool fixed(LottieAnimatedScalar? property, double fallback, double value) =>
        property == null ? fallback == value : !property.changes && property.initialValue == value;
    return fixed(layer.positionX, 0, layer.anchorX ?? 0) &&
        fixed(layer.positionY, 0, layer.anchorY ?? 0) &&
        fixed(layer.rotation, 0, 0) &&
        fixed(layer.scaleX, 100, 100) &&
        fixed(layer.scaleY, 100, 100) &&
        fixed(layer.opacity, 100, 100);
  }

  List<_LayerEntry> _collectLayers() {
    final result = <_LayerEntry>[];
    for (final layer in animation.layers) {
      result.add((index: result.length, layer: layer, compositionId: null));
    }
    for (final composition in animation.compositions.values) {
      for (final layer in composition.layers) {
        result.add(
          (
            index: result.length,
            layer: layer,
            compositionId: composition.id,
          ),
        );
      }
    }
    return result;
  }

  Map<String?, List<_LayerEntry>> _indexLayers() {
    final stacks = <String?, List<_LayerEntry>>{};
    for (final entry in _layers) {
      (stacks[entry.compositionId] ??= []).add(entry);
    }
    return stacks;
  }

  // A hidden or fully masked reference must not allocate code or resources
  // for the referenced composition. Keep source order for generated names.
  List<_LayerEntry> _reachableLayers() {
    final reachable = <String?>{};
    final pending = <String?>[null];
    while (pending.isNotEmpty) {
      final scope = pending.removeLast();
      if (!reachable.add(scope)) continue;
      final entries = _allStacks[scope] ?? const <_LayerEntry>[];
      for (final (index, entry) in entries.indexed) {
        final reference = entry.layer.referenceId;
        if (reference != null && _canReferenceContribute(entries, index)) {
          pending.add(reference);
        }
      }
    }
    return [
      for (final entry in _layers)
        if (reachable.contains(entry.compositionId)) entry,
    ];
  }

  List<_LayerEntry> _stack(String? compositionId) => _renderStacks[compositionId] ?? const [];

  bool _canReferenceContribute(List<_LayerEntry> scopedLayers, int scopeIndex) {
    final entry = scopedLayers[scopeIndex];
    if (_isStaticallyInactiveLayer(entry.layer)) return false;
    final matte = entry.layer.matte;
    if (matte == LottieMatte.alpha && scopeIndex > 0) {
      final source = scopedLayers[scopeIndex - 1];
      if (_isDefinitelyEmptyLayer(source) || _matteVisibilityNeverOverlaps(entry, source)) {
        return false;
      }
    }

    if (scopeIndex + 1 < scopedLayers.length) {
      final target = scopedLayers[scopeIndex + 1];
      if (target.layer.matte != LottieMatte.none &&
          (_isDefinitelyEmptyLayer(target) || _matteVisibilityNeverOverlaps(target, entry))) {
        return false;
      }
    }
    return true;
  }

  List<_LayerEntry> _parentEntries(_LayerEntry entry) {
    final parents = <_LayerEntry>[];
    var parentIndex = entry.layer.parentIndex;
    while (parentIndex != null) {
      final parent = _layerBySource[(entry.compositionId, parentIndex)];
      if (parent == null) {
        throw StateError('Missing parsed Lottie parent layer $parentIndex for "${entry.layer.name}".');
      }
      parents.add(parent);
      parentIndex = parent.layer.parentIndex;
    }
    return parents.reversed.toList();
  }

  bool _isDefinitelyEmptyLayer(_LayerEntry entry, [Set<String>? visiting]) {
    final layer = entry.layer;
    if (_isStaticallyInactiveLayer(layer)) return true;

    final referenceId = layer.referenceId;
    if (referenceId == null) return !_isRenderableLayer(layer);
    final active = visiting ?? <String>{};
    if (!active.add(referenceId)) return false;
    final result = _isDefinitelyEmptyComposition(referenceId, active);
    active.remove(referenceId);
    return result;
  }

  bool _isStaticallyInactiveLayer(LottieLayer layer) {
    if (_hasInvalidVisibilityRange(layer)) return true;
    return !(layer.opacity?.changes ?? false) && (layer.opacity?.initialValue ?? 100) <= 0;
  }

  bool _needsTransformEvaluation(_LayerEntry entry) {
    if (!_isStaticallyInactiveLayer(entry.layer)) return true;
    for (final candidate in _stack(entry.compositionId)) {
      if (_isDefinitelyEmptyLayer(candidate)) continue;
      if (_parentEntries(candidate).any((parent) => parent.index == entry.index)) return true;
    }
    return false;
  }

  bool _isDefinitelyEmptyComposition(String compositionId, Set<String> visiting) {
    final entries = _allStacks[compositionId] ?? const <_LayerEntry>[];
    for (var index = entries.length - 1; index >= 0; index--) {
      final target = entries[index];
      final matte = target.layer.matte;
      if (matte == LottieMatte.none) {
        if (!_isDefinitelyEmptyLayer(target, visiting)) return false;
        continue;
      }

      final source = entries[--index];
      if (_isDefinitelyEmptyLayer(target, visiting)) continue;
      if (matte == LottieMatte.alpha &&
          (_isDefinitelyEmptyLayer(source, visiting) || _matteVisibilityNeverOverlaps(target, source))) {
        continue;
      }
      return false;
    }
    return true;
  }

  String? _visibilityCondition(_LayerEntry entry, String frame) {
    final layer = entry.layer;
    if (layer.outPoint <= layer.inPoint || _hasCoveringParentVisibilityGuard(entry)) return null;
    return '$frame >= ${layer.inPoint} && $frame < ${layer.outPoint}';
  }

  bool _visibilityRangeContains(_LayerEntry outer, _LayerEntry inner) {
    final outerLayer = outer.layer;
    final innerLayer = inner.layer;
    return outerLayer.outPoint > outerLayer.inPoint &&
        innerLayer.outPoint > innerLayer.inPoint &&
        outerLayer.inPoint <= innerLayer.inPoint &&
        outerLayer.outPoint >= innerLayer.outPoint;
  }

  bool _matteVisibilityNeverOverlaps(_LayerEntry target, _LayerEntry source) {
    final targetLayer = target.layer;
    final sourceLayer = source.layer;
    if (_hasInvalidVisibilityRange(targetLayer) || _hasInvalidVisibilityRange(sourceLayer)) return true;
    if (targetLayer.outPoint <= targetLayer.inPoint || sourceLayer.outPoint <= sourceLayer.inPoint) {
      return false;
    }
    return targetLayer.outPoint <= sourceLayer.inPoint || sourceLayer.outPoint <= targetLayer.inPoint;
  }

  bool _hasInvalidVisibilityRange(LottieLayer layer) {
    // The model's 0/0 defaults predate layer visibility support and mean that
    // a hand-built layer did not specify a range. Every other non-positive
    // range is an explicitly empty interval.
    return (layer.inPoint != 0 || layer.outPoint != 0) && layer.outPoint <= layer.inPoint;
  }

  bool _hasCoveringParentVisibilityGuard(_LayerEntry entry) {
    final layer = entry.layer;
    if (entry.compositionId == null) {
      return layer.inPoint == animation.inPoint && layer.outPoint == animation.outPoint;
    }

    final references = _renderLayers.where((candidate) => candidate.layer.referenceId == entry.compositionId).toList();
    if (references.isEmpty) return false;
    for (final reference in references) {
      final referenceLayer = reference.layer;
      if (referenceLayer.outPoint <= referenceLayer.inPoint || referenceLayer.stretch <= 0) return false;
      final firstChildFrame = (referenceLayer.inPoint - referenceLayer.startTime) / referenceLayer.stretch;
      final lastChildFrame = (referenceLayer.outPoint - referenceLayer.startTime) / referenceLayer.stretch;
      if (layer.inPoint > firstChildFrame || layer.outPoint < lastChildFrame) return false;
    }
    return true;
  }
}

typedef _LayerEntry = ({int index, LottieLayer layer, String? compositionId});
