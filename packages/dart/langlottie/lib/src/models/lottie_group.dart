part of 'lottie_shape.dart';

/// A shape group (`ty: "gr"`) containing nested items.
final class LottieGroup extends LottieShape {
  const LottieGroup({required this.name, required this.items, this.ancestorTransforms = const [], this.repeater});

  /// Optional translation and opacity for repeated rectangles.
  final LottieRepeater? repeater;

  /// Group name (Lottie `nm`).
  final String name;

  /// Outer group transforms, applied in source order.
  final List<LottieGroupTransform> ancestorTransforms;

  /// Child shapes, fills, strokes, and transforms.
  final List<LottieShape> items;

  /// Linear paint order used for independently drawable groups. The nested
  /// tree remains available when a transform or paint requires composition.
  List<LottieGroup> flatten() => List.unmodifiable(_flatten());

  Iterable<LottieGroup> _flatten({
    List<LottieGroupTransform> ancestors = const [],
    LottieFill? inheritedFill,
    LottieStroke? inheritedStroke,
  }) sync* {
    final localFill = items.whereType<LottieFill>().lastOrNull;
    final localStroke = items.whereType<LottieStroke>().lastOrNull;
    if (items.whereType<LottieGroup>().isEmpty) {
      yield LottieGroup(
        name: name,
        ancestorTransforms: ancestors,
        repeater: repeater,
        items: List.unmodifiable([
          ...items,
          if (localFill == null) ?inheritedFill,
          if (localStroke == null) ?inheritedStroke,
        ]),
      );
      return;
    }

    final transforms = List<LottieGroupTransform>.unmodifiable([
      ...ancestors,
      ...items.whereType<LottieGroupTransform>(),
    ]);
    final fill = localFill ?? inheritedFill;
    final stroke = localStroke ?? inheritedStroke;
    final shapes = <LottieShape>[];
    LottieGroup batch() => LottieGroup(
      name: name,
      ancestorTransforms: transforms,
      items: List.unmodifiable([...shapes, ?fill, ?stroke]),
    );

    for (final item in items) {
      if (item is LottieGroup) {
        if (shapes.isNotEmpty) {
          yield batch();
          shapes.clear();
        }
        yield* item._flatten(ancestors: transforms, inheritedFill: fill, inheritedStroke: stroke);
      } else if (item is! LottieFill && item is! LottieStroke && item is! LottieGroupTransform) {
        shapes.add(item);
      }
    }
    if (shapes.isNotEmpty) yield batch();
  }

  /// A single rotating child whose static paths share the final fill with
  /// static paths directly in this group.
  LottieGroup? get rotatingChildWithSharedFill {
    if (items.lastOrNull is! LottieFill) return null;
    final child = _singleAlongsidePaths<LottieGroup>(items.take(items.length - 1));
    if (child == null || child.repeater != null) return null;
    final transform = _singleAlongsidePaths<LottieGroupTransform>(child.items);
    return transform != null && transform.onlyAnimatesRotation && transform.opacity == 100 ? child : null;
  }

  /// A shared contour may contain exactly one special item beside static paths.
  static T? _singleAlongsidePaths<T extends LottieShape>(Iterable<LottieShape> shapes) {
    T? match;
    var hasPaths = false;
    for (final item in shapes) {
      if (item is LottiePath && !item.hasAnimatedGeometry) {
        hasPaths = true;
      } else if (item is T && match == null) {
        match = item;
      } else {
        return null;
      }
    }
    return hasPaths ? match : null;
  }
}

/// Build-time values for a translated stack of filled rectangles.
typedef LottieRepeater = ({int copies, double dx, double dy, double startOpacity, double endOpacity});
