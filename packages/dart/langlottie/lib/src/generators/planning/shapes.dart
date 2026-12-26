part of '../lottie_generator.dart';

/// Keep grouped geometry when flattening would change paint ownership or stroke scale.
extension _ShapePlanning on LottieGenerator {
  List<LottieGroupTransform> _groupTransforms(LottieGroup group) => [
    ...group.ancestorTransforms,
    ...group.items.whereType<LottieGroupTransform>(),
  ];

  bool _isDefinitelyEmptyGroup(LottieGroup group) {
    return _groupTransforms(group).any((transform) => transform.opacity <= 0);
  }

  _GroupParts _groupParts(LottieGroup group) => _parts.putIfAbsent(group, () => _splitGroup(group));

  _GroupParts _splitGroup(LottieGroup group) {
    LottieFill? fill;
    LottieStroke? stroke;
    LottieTrimPath? trim;
    final shapes = <LottieShape>[];

    for (final item in group.items) {
      if (item is LottieFill) {
        fill = item;
      } else if (item is LottieStroke) {
        if (item.canDraw) stroke = item;
      } else if (item is LottieTrimPath) {
        trim = item;
      } else if (item is! LottieGroupTransform) {
        shapes.add(item);
      }
    }

    if (fill != null && _isZeroOpacityPaint(fill)) fill = null;
    // Lottie paints the first listed style on top of the styles below it.
    final paints = [
      for (final item in group.items.reversed)
        if (identical(item, fill) || item is LottieStroke && item.canDraw) item,
    ];
    return (fill: fill, stroke: stroke, paints: paints, trim: trim, shapes: shapes);
  }

  List<LottieShape> _layerShapes(LottieLayer layer) =>
      _shapes.putIfAbsent(layer, () => _visitLayer(layer).toList(growable: false));

  Iterable<LottieShape> _visitLayer(LottieLayer layer) sync* {
    final shapeTree = layer.shapeTree;
    if (shapeTree == null) {
      for (final group in layer.shapeGroups) {
        yield* group.items;
      }
      return;
    }
    yield* _nestedShapes(shapeTree);
  }

  Iterable<LottieShape> _nestedShapes(LottieGroup group) sync* {
    for (final item in group.items) {
      yield item;
      if (item is LottieGroup) yield* _nestedShapes(item);
    }
  }

  LottieGroup? _shapeTreeFor(LottieLayer layer) => _trees.putIfAbsent(layer, () => _selectShapeTree(layer));

  LottieGroup? _selectShapeTree(LottieLayer layer) {
    final tree = layer.shapeTree;
    if (tree == null || _containsNestedShape<LottieTrimPath>(tree)) return null;
    if (layer.shapeGroups.isNotEmpty &&
        _hasExactFlatPaintOwnership(layer, tree) &&
        !_requiresHierarchyForNestedStrokeScale(tree)) {
      return null;
    }
    if (tree.rotatingChildWithSharedFill == null && !_canRenderHierarchy(tree)) return null;
    return tree;
  }

  bool _hasExactFlatPaintOwnership(LottieLayer layer, LottieGroup tree) {
    final flatItems = layer.shapeGroups.expand((group) => group.items).toList();
    for (final paint in _nestedShapes(tree)) {
      if ((paint is! LottieFill && paint is! LottieStroke) || _isZeroOpacityPaint(paint)) continue;
      if (flatItems.where((item) => identical(item, paint)).length != 1) return false;
    }
    return true;
  }

  bool _requiresHierarchyForNestedStrokeScale(LottieGroup group) {
    for (var itemIndex = 0; itemIndex < group.items.length; itemIndex++) {
      final item = group.items[itemIndex];
      if (item is LottieGroup && _requiresHierarchyForNestedStrokeScale(item)) return true;
      if (item is! LottieStroke || _isZeroOpacityPaint(item)) continue;
      for (var precedingIndex = 0; precedingIndex < itemIndex; precedingIndex++) {
        final preceding = group.items[precedingIndex];
        if (preceding is LottieGroup && _containsNonIdentityGroupScale(preceding)) return true;
      }
    }
    return false;
  }

  bool _containsNonIdentityGroupScale(LottieGroup group) {
    for (final item in group.items) {
      if (item is LottieGroupTransform && item.hasScale) return true;
      if (item is LottieGroup && _containsNonIdentityGroupScale(item)) return true;
    }
    return false;
  }

  bool _containsNestedShape<T extends LottieShape>(LottieGroup group) {
    for (final item in group.items) {
      if (item is T) return true;
      if (item is LottieGroup && _containsNestedShape<T>(item)) return true;
    }
    return false;
  }

  bool _canRenderHierarchy(LottieGroup group) {
    for (var itemIndex = 0; itemIndex < group.items.length; itemIndex++) {
      final item = group.items[itemIndex];
      if (item is LottieGroup && !_canRenderHierarchy(item)) return false;
      if ((item is! LottieFill && item is! LottieStroke) || _isZeroOpacityPaint(item)) continue;
      for (var precedingIndex = 0; precedingIndex < itemIndex; precedingIndex++) {
        final preceding = group.items[precedingIndex];
        if (preceding is LottieGroup && _containsAnimatedGroupTransform(preceding)) return false;
      }
    }
    return true;
  }

  bool _animatedTransform(LottieGroupTransform transform) =>
      (transform.animatedPositionX?.changes ?? false) ||
      (transform.animatedPositionY?.changes ?? false) ||
      transform.animatedScaleX != null ||
      transform.animatedScaleY != null ||
      transform.animatedRotation != null;

  bool _containsAnimatedGroupTransform(LottieGroup group) {
    for (final item in group.items) {
      if (item is LottieGroupTransform && _animatedTransform(item)) return true;
      if (item is LottieGroup && _containsAnimatedGroupTransform(item)) return true;
    }
    return false;
  }

  bool _isZeroOpacityPaint(LottieShape shape) {
    return switch (shape) {
      LottieFill(:final opacity) => opacity <= 0,
      LottieStroke() => !shape.canDraw,
      _ => false,
    };
  }

  bool _layerUsesPaint<T extends LottieShape>(LottieLayer layer) {
    final shapeTree = _shapeTreeFor(layer);
    if (shapeTree != null) {
      final groupIds = _hierarchyGroupIds(shapeTree);

      bool visit(LottieGroup group, double inheritedOpacity) {
        final groupOpacity = group.items.whereType<LottieGroupTransform>().fold<double>(
          inheritedOpacity,
          (opacity, transform) => opacity * transform.opacity / 100,
        );
        if (groupOpacity <= 0) return false;
        if (_hierarchyPaints(group, groupIds).any((paint) => paint.paint is T)) return true;
        return group.items.whereType<LottieGroup>().any((child) => visit(child, groupOpacity));
      }

      return visit(shapeTree, 1);
    }

    for (final group in layer.shapeGroups) {
      if (_isDefinitelyEmptyGroup(group)) continue;
      final parts = _groupParts(group);
      if (parts.shapes.isEmpty) continue;
      if (parts.fill is T || parts.stroke is T) return true;
    }
    return false;
  }

  bool _isRenderableLayer(LottieLayer layer) {
    if (layer.referenceId != null || layer.text != null) return true;
    final shapeTree = _shapeTreeFor(layer);
    if (shapeTree != null) return _hasHierarchyPaint(shapeTree, _hierarchyGroupIds(shapeTree));
    for (final group in layer.shapeGroups) {
      if (_isDefinitelyEmptyGroup(group)) continue;
      final parts = _groupParts(group);
      if (parts.shapes.isNotEmpty && (parts.fill != null || parts.stroke != null)) return true;
    }
    return false;
  }
}

typedef _GroupParts = ({
  LottieFill? fill,
  LottieStroke? stroke,
  List<LottieShape> paints,
  LottieTrimPath? trim,
  List<LottieShape> shapes,
});

extension _CompoundGeometry on _GroupParts {
  bool get _compoundStroke =>
      fill == null && stroke != null && shapes.length > 1 && shapes.every((shape) => shape is LottiePath);

  bool get _compoundFill {
    if (shapes case [LottieRect(hasAnimatedGeometry: true)] || [LottieEllipse(hasAnimatedSize: true)]) return false;
    return fill != null && shapes.isNotEmpty && (fill!.fillRule == 2 || shapes.length > 1);
  }

  bool get _animatedContours => shapes.any(
    (shape) => switch (shape) {
      LottiePath() => shape.hasAnimatedGeometry,
      LottieRect() => shape.hasAnimatedGeometry,
      _ => false,
    },
  );
}
