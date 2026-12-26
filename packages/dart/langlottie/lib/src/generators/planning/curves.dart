part of '../lottie_generator.dart';

extension _CurvePlanning on LottieGenerator {
  // Preserve discovery order for stable helper names. Both collection and
  // emission use the same numeric controls, without stringifying or rescanning.
  Map<_Curve, int> _extractCurves() {
    final curves = <_Curve, int>{};
    for (final entry in _renderLayers) {
      if (!_needsTransformEvaluation(entry)) continue;
      for (final property in _properties(entry.layer)) {
        if (property == null || !property.changes) continue;
        final keys = property.keyframes;
        for (var index = 0; index + 1 < keys.length; index++) {
          final key = keys[index];
          if (key._constantUntil(keys[index + 1])) continue;
          final curve = key._curve;
          if (curve != null) curves.putIfAbsent(curve, () => curves.length);
        }
      }
    }
    return curves;
  }

  Iterable<LottieGroupTransform> _transforms(LottieLayer layer) sync* {
    final tree = _shapeTreeFor(layer);
    if (tree != null) {
      for (final group in _hierarchyGroupIds(tree).keys) {
        yield* group.items.whereType<LottieGroupTransform>();
      }
      return;
    }
    for (final group in layer.shapeGroups) {
      if (!_isDefinitelyEmptyGroup(group)) yield* _groupTransforms(group);
    }
  }

  List<LottieAnimatedScalar?> _properties(LottieLayer layer) {
    final shapes = _layerShapes(layer);
    return [
      for (final shape in shapes) _paletteOf(shape)?.timing,
      for (final stroke in shapes.whereType<LottieStroke>()) ...[
        stroke.animatedOpacity,
        stroke.animatedWidth,
        if (stroke.dashLengths.isNotEmpty) stroke.dashOffset,
      ],
      for (final rect in shapes.whereType<LottieRect>()) ...[
        rect.animatedPositionX,
        rect.animatedPositionY,
        rect.animatedWidth,
        rect.animatedHeight,
      ],
      for (final ellipse in shapes.whereType<LottieEllipse>()) ...[
        ellipse.animatedWidth,
        ellipse.animatedHeight,
      ],
      layer.opacity,
      layer.rotation,
      layer.positionX,
      layer.positionY,
      layer.scaleX,
      layer.scaleY,
      for (final transform in _transforms(layer)) ...[
        transform.animatedPositionX,
        transform.animatedPositionY,
        transform.animatedScaleX,
        transform.animatedScaleY,
        transform.animatedRotation,
      ],
      for (final group in layer.shapeGroups)
        if (!_isDefinitelyEmptyGroup(group))
          for (final item in group.items)
            if (item case final LottieTrimPath trim) ...[trim.start, trim.end, trim.offset],
      for (final path in shapes.whereType<LottiePath>())
        if (path.hasAnimatedGeometry)
          LottieAnimatedScalar(
            animated: true,
            keyframes: [
              for (final frame in path.keyframes)
                if (frame.start.hasSameGeometry(frame.end))
                  LottieScalarKeyframe(time: frame.timing.time, start: 0, end: 0, hold: true)
                else
                  frame.timing,
            ],
          ),
    ];
  }
}

typedef _Curve = ({double outX, double outY, double inX, double inY});

extension _KeyframeCurve on LottieScalarKeyframe {
  bool _constantUntil(LottieScalarKeyframe next) => hold || ((end ?? next.start) == start && motionSamples.isEmpty);

  _Curve? get _curve {
    if (outX == null || outY == null || inX == null || inY == null) return null;
    if (outX == outY && inX == inY) return null;
    return (outX: outX!, outY: outY!, inX: inX!, inY: inY!);
  }
}
