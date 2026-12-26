part of '../lottie_generator.dart';

/// Map inherited paints to geometry and precompute their local transforms.
extension _HierarchyPlanning on LottieGenerator {
  Map<LottieGroup, int> _hierarchyGroupIds(LottieGroup root) {
    final result = <LottieGroup, int>{};

    void visit(LottieGroup group) {
      result[group] = result.length;
      for (final item in group.items) {
        if (item is LottieGroup) visit(item);
      }
    }

    visit(root);
    return result;
  }

  Set<LottieGroup> _transparentHierarchyGroups(LottieGroup root) {
    final result = <LottieGroup>{};

    void visit(LottieGroup group, {required bool inheritedTransparency}) {
      final transparent =
          inheritedTransparency ||
          group.items.whereType<LottieGroupTransform>().any((transform) => transform.opacity <= 0);
      if (transparent) result.add(group);
      for (final item in group.items) {
        if (item is LottieGroup) visit(item, inheritedTransparency: transparent);
      }
    }

    visit(root, inheritedTransparency: false);
    return result;
  }

  List<_HierarchyPaint> _hierarchyPaints(LottieGroup group, Map<LottieGroup, int> groupIds) {
    final result = <_HierarchyPaint>[];
    for (var itemIndex = 0; itemIndex < group.items.length; itemIndex++) {
      final paint = group.items[itemIndex];
      if (paint is! LottieFill && paint is! LottieStroke) continue;
      if (_isZeroOpacityPaint(paint)) continue;
      final geometries = <_HierarchyGeometry>[];
      for (var precedingIndex = 0; precedingIndex < itemIndex; precedingIndex++) {
        _collectHierarchyGeometry(
          group,
          precedingIndex,
          groupIds,
          _identityTransform,
          geometries,
        );
      }
      if (geometries.isEmpty) continue;
      result.add((itemIndex: itemIndex, pathIndex: itemIndex, paint: paint, geometries: geometries));
    }
    return result;
  }

  void _collectHierarchyGeometry(
    LottieGroup owner,
    int itemIndex,
    Map<LottieGroup, int> groupIds,
    _AffineTransform transform,
    List<_HierarchyGeometry> result,
  ) {
    final item = owner.items[itemIndex];
    if (item is LottiePath || item is LottieRect || item is LottieEllipse) {
      result.add(
        (
          shape: item,
          groupId: groupIds[owner]!,
          itemIndex: itemIndex,
          transform: transform,
        ),
      );
      return;
    }
    if (item is! LottieGroup) return;
    if (item.items.whereType<LottieGroupTransform>().any((transform) => transform.opacity <= 0)) return;

    final childTransform = _multiplyTransforms(transform, _staticGroupTransform(item));
    for (var childIndex = 0; childIndex < item.items.length; childIndex++) {
      _collectHierarchyGeometry(item, childIndex, groupIds, childTransform, result);
    }
  }

  bool _hasHierarchyPaint(
    LottieGroup group,
    Map<LottieGroup, int> groupIds, [
    double inheritedOpacity = 1,
  ]) {
    final groupOpacity = group.items.whereType<LottieGroupTransform>().fold<double>(
      inheritedOpacity,
      (opacity, transform) => opacity * transform.opacity / 100,
    );
    if (groupOpacity <= 0) return false;
    if (_hierarchyPaints(group, groupIds).isNotEmpty) return true;
    for (final item in group.items) {
      if (item is LottieGroup && _hasHierarchyPaint(item, groupIds, groupOpacity)) return true;
    }
    return false;
  }

  _AffineTransform _staticGroupTransform(LottieGroup group) {
    var result = _identityTransform;
    for (final transform in group.items.whereType<LottieGroupTransform>()) {
      final radians = transform.rotation * math.pi / 180;
      final cosine = math.cos(radians);
      final sine = math.sin(radians);
      final scaleX = transform.scaleX / 100;
      final scaleY = transform.scaleY / 100;
      final a = cosine * scaleX;
      final b = sine * scaleX;
      final c = -sine * scaleY;
      final d = cosine * scaleY;
      final positionX = transform.animatedPositionX?.initialValue ?? transform.positionX;
      final positionY = transform.animatedPositionY?.initialValue ?? transform.positionY;
      result = _multiplyTransforms(
        result,
        (
          a: a,
          b: b,
          c: c,
          d: d,
          tx: positionX - a * transform.anchorX - c * transform.anchorY,
          ty: positionY - b * transform.anchorX - d * transform.anchorY,
        ),
      );
    }
    return result;
  }

  _AffineTransform _multiplyTransforms(_AffineTransform outer, _AffineTransform inner) {
    return (
      a: outer.a * inner.a + outer.c * inner.b,
      b: outer.b * inner.a + outer.d * inner.b,
      c: outer.a * inner.c + outer.c * inner.d,
      d: outer.b * inner.c + outer.d * inner.d,
      tx: outer.a * inner.tx + outer.c * inner.ty + outer.tx,
      ty: outer.b * inner.tx + outer.d * inner.ty + outer.ty,
    );
  }

  double _normalizedMatrixValue(double value) => value.abs() < 0.000000000001 ? 0 : value;

  bool _isIdentityTransform(_AffineTransform transform) {
    return _normalizedMatrixValue(transform.a) == 1 &&
        _normalizedMatrixValue(transform.b) == 0 &&
        _normalizedMatrixValue(transform.c) == 0 &&
        _normalizedMatrixValue(transform.d) == 1 &&
        _normalizedMatrixValue(transform.tx) == 0 &&
        _normalizedMatrixValue(transform.ty) == 0;
  }
}

typedef _AffineTransform = ({double a, double b, double c, double d, double tx, double ty});
typedef _HierarchyGeometry = ({
  LottieShape shape,
  int groupId,
  int itemIndex,
  _AffineTransform transform,
});
typedef _HierarchyPaint = ({
  int itemIndex,
  int pathIndex,
  LottieShape paint,
  List<_HierarchyGeometry> geometries,
});

const _AffineTransform _identityTransform = (a: 1.0, b: 0.0, c: 0.0, d: 1.0, tx: 0.0, ty: 0.0);
