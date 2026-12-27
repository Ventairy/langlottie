part of '../lottie_generator.dart';

typedef _ArtworkScale = ({double factor, bool changes});

extension _ArtworkResolution on _WidgetWriter {
  // A nested composition may be drawn at several sizes. Reserve the largest
  // nominal scale once. The painter checks the actual transform too, including
  // overshooting curves and ancestor zoom, before it uses the stored image.
  double? _textureScale(int layerIndex, int groupIndex, List<LottieShape> shapes) {
    final entry = plan._layers[layerIndex];
    if (_recordings.layers.containsKey(layerIndex) || _recordings.stacks.containsKey(entry.compositionId)) return null;
    final group = entry.layer.shapeGroups[groupIndex];
    if (entry.layer.matte != LottieMatte.none || group.repeater != null) return null;
    final count = shapes.whereType<LottiePath>().fold(0, (sum, path) => sum + path.vertices.length);
    if (count < 6) return null;
    var scale = _layerResolution(entry);
    for (final t in plan._groupTransforms(group)) {
      scale = _includeTransform(
        scale,
        x: t.animatedScaleX,
        y: t.animatedScaleY,
        fixedX: t.scaleX,
        fixedY: t.scaleY,
        moves: plan._animatedTransform(t),
      );
    }
    if (!scale.changes || !scale.factor.isFinite || scale.factor <= 0) return null;
    return scale.factor;
  }

  _ArtworkScale _layerResolution(_LayerEntry entry) {
    final id = entry.compositionId;
    var scale = id == null ? (factor: 1.0, changes: false) : _compositionScales[id] ??= _compositionResolution(id);
    for (final item in [entry, ...plan._parentEntries(entry)]) {
      final layer = item.layer;
      // Even a pure translation can invalidate a subpixel path mask on
      // Skia. Keep the floating-point placement, reuse the source ink.
      scale = _includeTransform(
        scale,
        x: layer.scaleX,
        y: layer.scaleY,
        moves: layer.positionX?.changes == true || layer.positionY?.changes == true || layer.rotation?.changes == true,
      );
    }
    return scale;
  }

  _ArtworkScale _compositionResolution(String id) {
    var factor = 0.0;
    var changes = false;
    for (final layer in plan._renderLayers) {
      if (layer.layer.referenceId != id) continue;
      final scale = _layerResolution(layer);
      changes |= scale.changes || factor > 0 && factor != scale.factor;
      factor = math.max(factor, scale.factor);
    }
    return (factor: factor, changes: changes);
  }

  _ArtworkScale _includeTransform(
    _ArtworkScale parent, {
    required LottieAnimatedScalar? x,
    required LottieAnimatedScalar? y,
    required bool moves,
    double fixedX = 100,
    double fixedY = 100,
  }) {
    double extent(LottieAnimatedScalar? value, double fixed) {
      if (value == null) return fixed.abs();
      var max = value.initialValue.abs();
      for (final key in value.keyframes) {
        max = math.max(max, math.max(key.start.abs(), key.end?.abs() ?? 0));
      }
      return max;
    }

    return (
      factor: parent.factor * math.max(extent(x, fixedX), extent(y, fixedY)) / 100,
      changes: parent.changes || moves || x?.changes == true || y?.changes == true,
    );
  }
}
