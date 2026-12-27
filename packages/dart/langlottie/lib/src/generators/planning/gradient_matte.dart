part of '../lottie_generator.dart';

final class _GradientMatte extends _Texture {
  _GradientMatte(this.target, this.rect, this.content, this.mask)
    : scale = 128 / math.max(rect.width, rect.height),
      super(null);

  final _LayerEntry target;
  final LottieRect rect;
  final LottieFillPalette content;
  final LottieFillPalette mask;
  final double scale;

  @override
  String get pixelWidth => '(${rect.width * scale} * samples).ceilToDouble()';
  @override
  String get pixelHeight => '(${rect.height * scale} * samples).ceilToDouble()';
}

extension _GradientMattePlanning on _WidgetWriter {
  // A gradient and its alpha ramp can share a single source image only
  // when they always travel together. Keep independently animated masks
  // and any extra effects on the original isolated-layer path.
  _GradientMatte? _gradientPair(_LayerEntry target, _LayerEntry source) {
    final a = target.layer;
    final b = source.layer;
    final content = _flatGradient(a);
    final mask = _flatGradient(b);
    if (content == null || mask == null || _rrectExpression(content.rect) != _rrectExpression(mask.rect)) return null;
    if (a.anchorX != b.anchorX || a.anchorY != b.anchorY) return null;
    for (final (x, y) in [
      (a.positionX, b.positionX),
      (a.positionY, b.positionY),
      (a.rotation, b.rotation),
      (a.scaleX, b.scaleX),
      (a.scaleY, b.scaleY),
    ]) {
      if (identical(x, y)) continue;
      if (x == null ||
          y == null ||
          x.initialValue != y.initialValue ||
          x.changes != y.changes ||
          !_hasMatchingKeyframes(x, y)) {
        return null;
      }
    }
    return _GradientMatte(target, content.rect, content.ink, mask.ink);
  }

  ({LottieRect rect, LottieFillPalette ink})? _flatGradient(LottieLayer layer) {
    final group = layer.shapeGroups.singleOrNull;
    if (group == null ||
        layer.masks.isNotEmpty ||
        layer.parentIndex != null ||
        layer.referenceId != null ||
        layer.text != null ||
        layer.opacity?.changes == true ||
        (layer.opacity?.initialValue ?? 100) != 100 ||
        plan._shapeTreeFor(layer) != null ||
        group.repeater != null ||
        plan._groupTransforms(group).any((t) => _hasGroupGeometryTransform(t) || t.opacity != 100)) {
      return null;
    }
    final parts = plan._groupParts(group);
    final fill = parts.paints.singleOrNull;
    final rect = parts.shapes.singleOrNull;
    if (rect is! LottieRect ||
        rect.hasAnimatedGeometry ||
        rect.cornerRadius != 0 ||
        rect.width <= 0 ||
        rect.height <= 0 ||
        parts.trim != null ||
        fill is! LottieFill ||
        fill.opacity != 100) {
      return null;
    }
    final ink = fill.palette;
    final axis = ink?.geometry;
    if (ink == null || axis == null || ink.poses.length != 1 || axis.radial) return null;
    // Preserve hard stops and narrow bands. Even the smallest reserved
    // surface must have at least two samples across each transition.
    final dx = axis.endX - axis.x;
    final dy = axis.endY - axis.y;
    final resolution = math.sqrt(dx * dx + dy * dy) * 64 / math.max(rect.width, rect.height);
    for (var i = 1; i < ink.stops.length; i++) {
      if ((ink.stops[i] - ink.stops[i - 1]) * resolution < 2) return null;
    }
    return (rect: rect, ink: ink);
  }
}
