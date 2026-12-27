part of '../lottie_generator.dart';

typedef _Cutout = ({LottiePath line, LottieStroke stroke, List<LottieGroupTransform> transforms});

extension _CutoutMotion on _Cutout {
  bool get moving => transforms.any((t) => t.animatedRotation != null);
}

// The moving stroke can be sampled independently of the stationary target.
// Pad every side with solid color so clamping outside the texture restores
// the original fill, even when the line rotates away from the artwork.
typedef _CutoutTexture = ({
  _LayerEntry target,
  LottieFill fill,
  int moving,
  int x,
  int y,
  int width,
  int height,
});

extension _CutoutPlanning on LottieGenerator {
  _CutoutTexture? _cutoutTexture(_LayerEntry target, List<_Cutout> clips) {
    final layer = target.layer;
    if (layer.masks.isNotEmpty || layer.parentIndex != null || !_hasIdentityPlacement(layer)) return null;
    final group = layer.shapeGroups.single;
    final content = _groupParts(group);
    final fill = content.fill;
    if (fill == null || fill.palette != null || fill.opacity != 100 || fill.colorA != 1) return null;
    if (!_isFixedItem(content.shapes.single)) return null;
    for (final t in _groupTransforms(group)) {
      if (t.hasScale ||
          t.opacity != 100 ||
          t.rotation != 0 ||
          t.animatedRotation != null ||
          t.animatedPositionX != null ||
          t.animatedPositionY != null ||
          t.positionX != t.anchorX ||
          t.positionY != t.anchorY) {
        return null;
      }
    }
    final moving = clips.indexWhere((clip) => clip.moving);
    if (moving < 0 || clips.indexWhere((clip) => clip.moving, moving + 1) >= 0) return null;
    final clip = clips[moving];
    if (clip.stroke.width < 1) return null;
    final p = clip.line.vertices.first;
    final q = clip.line.vertices.last;
    final padding = clip.stroke.width + 1;
    final x = (math.min(p[0], q[0]) - padding).floor();
    final y = (math.min(p[1], q[1]) - padding).floor();
    final width = (math.max(p[0], q[0]) + padding).ceil() - x;
    final height = (math.max(p[1], q[1]) + padding).ceil() - y;
    if (width > 128 || height > 128 || width * height > 4096) return null;
    return (target: target, fill: fill, moving: moving, x: x, y: y, width: width, height: height);
  }

  // Inverting opaque lines is the intersection of their complements. A single
  // target draw avoids applying antialias coverage twice at a shared edge.
  List<_Cutout>? _strokeCutouts(LottieLayer target, LottieLayer source) {
    if (target.shapeGroups.length != 1 || _shapeTreeFor(target) != null) return null;
    final group = target.shapeGroups.single;
    final content = _groupParts(group);
    if (group.repeater != null || content.shapes.length != 1 || content.paints.length != 1 || content.trim != null) {
      return null;
    }
    if (source.masks.isNotEmpty ||
        source.parentIndex != null ||
        source.shapeGroups.isEmpty ||
        _shapeTreeFor(source) != null ||
        !_hasIdentityPlacement(source)) {
      return null;
    }

    final clips = <_Cutout>[];
    for (final group in source.shapeGroups) {
      final parts = _groupParts(group);
      if (group.repeater != null || parts.trim != null || parts.shapes.length != 1 || parts.paints.length != 1) {
        return null;
      }
      final stroke = parts.stroke;
      final line = parts.shapes.single;
      if (stroke == null ||
          stroke.width <= 0 ||
          stroke.colorA != 1 ||
          stroke.opacity != 100 ||
          stroke.palette != null ||
          stroke.dashLengths.isNotEmpty ||
          stroke.animatedOpacity != null ||
          stroke.animatedWidth != null ||
          line is! LottiePath ||
          !_straightSegment(line)) {
        return null;
      }
      final transforms = _groupTransforms(group);
      for (final transform in transforms) {
        if (transform.opacity != 100 ||
            transform.hasScale ||
            transform.animatedPositionX != null ||
            transform.animatedPositionY != null) {
          return null;
        }
      }
      clips.add((line: line, stroke: stroke, transforms: transforms));
    }
    return clips;
  }

  bool _straightSegment(LottiePath line) {
    if (line.closed || line.hasAnimatedGeometry || line.vertices.length != 2) return false;
    final a = line.vertices.first;
    final b = line.vertices.last;
    final start = line.outTangents.first;
    final end = line.inTangents.last;
    return (a[0] != b[0] || a[1] != b[1]) && start[0] == 0 && start[1] == 0 && end[0] == 0 && end[1] == 0;
  }
}
