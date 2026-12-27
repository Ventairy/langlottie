part of '../lottie_generator.dart';

typedef _FixedDrawing = ({int index, int width, int height, double scale, bool text});
typedef _Recordings = ({Map<String, _FixedDrawing> stacks, Map<int, _FixedDrawing> layers});

extension _RecordingPlan on _WidgetWriter {
  // Only flatten a whole composition if every placement sees the same
  // drawing throughout its lifetime. In a changing stack we can still
  // reuse an individual layer, without swallowing its moving siblings.
  _Recordings _planRecordings() {
    final stacks = <String, _FixedDrawing>{};
    final layers = <int, _FixedDrawing>{};
    for (final id in plan._renderStacks.keys.whereType<String>()) {
      final composition = animation.compositions[id]!;
      final width = composition.width;
      final height = composition.height;
      if (width == null || height == null || width <= 0 || height <= 0) continue;
      final instances = plan._renderLayers.where((e) => e.layer.referenceId == id);
      if (instances.any((entry) {
        final layer = entry.layer;
        return (layer.width ?? width) != width ||
            (layer.height ?? height) != height ||
            _mattes.eraseEntries.contains(entry) ||
            _mattes.matteSources.contains(entry);
      })) {
        continue;
      }
      final scale = _compositionScales[id] ??= _compositionResolution(id);
      if (!scale.changes || !scale.factor.isFinite || scale.factor <= 0) continue;

      _FixedDrawing drawing(int index, {bool text = false}) =>
          (index: index, width: width, height: height, scale: scale.factor, text: text);
      final entries = plan._stack(id);
      if (entries.isEmpty || entries.any((entry) => entry.layer.matte != LottieMatte.none)) continue;
      final fixed = entries.where(_fixedContent).toList();
      if (fixed.length == entries.length && fixed.fold(0, (sum, entry) => sum + _paintCount(entry)) >= 3) {
        stacks[id] = drawing(entries.first.index, text: fixed.any((entry) => entry.layer.text != null));
      } else {
        for (final entry in fixed) {
          if (_paintCount(entry) >= 3 && plan._hasIdentityPlacement(entry.layer)) {
            layers[entry.index] = drawing(entry.index);
          }
        }
      }
    }
    return (stacks: stacks, layers: layers);
  }

  bool _fixedContent(_LayerEntry entry) {
    final layer = entry.layer;
    return layer.parentIndex == null &&
        layer.referenceId == null &&
        !plan._isDefinitelyEmptyLayer(entry) &&
        plan._hasCoveringParentVisibilityGuard(entry) &&
        plan._shapeTreeFor(layer) == null &&
        !plan._properties(layer).any((p) => p?.animated ?? false);
  }

  int _paintCount(_LayerEntry entry) => entry.layer.text != null
      ? 1
      : plan._layerShapes(entry.layer).where((s) => s is LottieFill || s is LottieStroke).length;
}
