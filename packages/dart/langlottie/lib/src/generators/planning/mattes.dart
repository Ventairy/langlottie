part of '../lottie_generator.dart';

/// Choose when a matte can reuse an existing isolated draw without changing its alpha.
extension _MattePlanning on LottieGenerator {
  _MattePlan _planMattes() {
    final activeModes = <LottieMatte>{};
    final matteSources = <_LayerEntry>{};
    final indexes = <int>{};
    final eligibility = <int, bool>{};
    final invertedSources = <_LayerEntry>{};
    for (final stack in _renderStacks.values) {
      for (var index = 1; index < stack.length; index++) {
        final target = stack[index];
        final mode = target.layer.matte;
        if (mode == LottieMatte.none || _isDefinitelyEmptyLayer(target)) continue;
        final source = stack[index - 1];
        if (_isDefinitelyEmptyLayer(source) || _matteVisibilityNeverOverlaps(target, source)) continue;
        activeModes.add(mode);
        if (mode != LottieMatte.invertedAlpha) continue;
        invertedSources.add(source);
        if (!_canUseEraseLayer(source, <String>{}, eligibility)) continue;
        matteSources.add(source);
        _collectEraseLayer(source, indexes, <String>{}, eligibility);
      }
    }
    final eraseEntries = {
      for (final entry in _renderLayers)
        if (indexes.contains(entry.index)) entry,
    };
    return (
      activeModes: activeModes,
      eraseEntries: eraseEntries,
      matteSources: matteSources,
      invertedPaint:
          invertedSources.any((source) => !eraseEntries.contains(source)) || _needsNestedInversion(eraseEntries),
    );
  }

  bool _needsNestedInversion(Set<_LayerEntry> eraseEntries) {
    for (final entry in eraseEntries) {
      final referenceId = entry.layer.referenceId;
      if (referenceId == null) continue;
      final entries = _stack(referenceId);
      for (var index = entries.length - 1; index >= 0; index--) {
        final target = entries[index];
        final matte = target.layer.matte;
        if (matte == LottieMatte.none) continue;
        final source = entries[--index];
        if (_isDefinitelyEmptyLayer(target)) continue;
        if (_isDefinitelyEmptyLayer(source) || _matteVisibilityNeverOverlaps(target, source)) {
          if (matte == LottieMatte.invertedAlpha && !eraseEntries.contains(target)) return true;
          continue;
        }
        return true;
      }
    }
    return false;
  }

  bool _canUseEraseLayer(
    _LayerEntry entry,
    Set<String> visiting,
    Map<int, bool> eligibility,
  ) {
    final cached = eligibility[entry.index];
    if (cached != null) return cached;
    if (_isDefinitelyEmptyLayer(entry)) return eligibility[entry.index] = true;

    final layer = entry.layer;
    if (layer.text != null || _layerUsesPaint<LottieFill>(layer) || _layerUsesPaint<LottieStroke>(layer)) {
      return eligibility[entry.index] = false;
    }
    final referenceId = layer.referenceId;
    if (referenceId == null) return eligibility[entry.index] = false;
    if (!visiting.add(referenceId)) return false;
    final result = _canUseEraseComposition(referenceId, visiting, eligibility);
    visiting.remove(referenceId);
    return eligibility[entry.index] = result;
  }

  bool _canUseEraseComposition(
    String compositionId,
    Set<String> visiting,
    Map<int, bool> eligibility,
  ) {
    final entries = _stack(compositionId);
    var isolatedResults = 0;
    for (var index = entries.length - 1; index >= 0; index--) {
      final target = entries[index];
      final matte = target.layer.matte;
      if (matte == LottieMatte.none) {
        if (_isDefinitelyEmptyLayer(target)) continue;
        if (!_canUseEraseLayer(target, visiting, eligibility)) return false;
        isolatedResults++;
        if (isolatedResults > 1) return false;
        continue;
      }

      final source = entries[--index];
      if (_isDefinitelyEmptyLayer(target)) continue;
      if (matte == LottieMatte.alpha &&
          (_isDefinitelyEmptyLayer(source) || _matteVisibilityNeverOverlaps(target, source))) {
        continue;
      }
      isolatedResults++;
      if (isolatedResults > 1) return false;
    }
    // Reuse one pair's existing offscreen result, through any single-result
    // precomposition wrappers, as the outer matte source.
    // Directly erasing shapes, or separately erasing multiple results, would
    // remove an RGBA8 quantization boundary and can change translucent pixels.
    return isolatedResults == 1;
  }

  void _collectEraseLayer(
    _LayerEntry entry,
    Set<int> indexes,
    Set<String> visiting,
    Map<int, bool> eligibility,
  ) {
    if (_isDefinitelyEmptyLayer(entry) || !indexes.add(entry.index)) return;
    final referenceId = entry.layer.referenceId;
    if (referenceId == null || !visiting.add(referenceId)) return;
    _collectEraseComposition(referenceId, indexes, visiting, eligibility);
    visiting.remove(referenceId);
  }

  void _collectEraseComposition(
    String compositionId,
    Set<int> indexes,
    Set<String> visiting,
    Map<int, bool> eligibility,
  ) {
    final entries = _stack(compositionId);
    for (var index = entries.length - 1; index >= 0; index--) {
      final target = entries[index];
      final matte = target.layer.matte;
      if (matte == LottieMatte.none) {
        _collectEraseLayer(target, indexes, visiting, eligibility);
        continue;
      }

      final source = entries[--index];
      if (_isDefinitelyEmptyLayer(target)) continue;
      if (_isDefinitelyEmptyLayer(source) || _matteVisibilityNeverOverlaps(target, source)) {
        if (matte == LottieMatte.invertedAlpha && _canUseEraseLayer(target, visiting, eligibility)) {
          _collectEraseLayer(target, indexes, visiting, eligibility);
        }
        continue;
      }
      if (matte == LottieMatte.invertedAlpha) {
        if (_canUseEraseLayer(source, visiting, eligibility)) {
          _collectEraseLayer(source, indexes, visiting, eligibility);
        }
        final targetVisible = _visibilityCondition(target, 'frame');
        final sourceVisible = targetVisible != null && _visibilityRangeContains(source, target)
            ? null
            : _visibilityCondition(source, 'frame');
        if (sourceVisible != null && _canUseEraseLayer(target, visiting, eligibility)) {
          _collectEraseLayer(target, indexes, visiting, eligibility);
        }
      }
    }
  }
}

typedef _MattePlan = ({
  Set<LottieMatte> activeModes,
  Set<_LayerEntry> eraseEntries,
  Set<_LayerEntry> matteSources,
  bool invertedPaint,
});
