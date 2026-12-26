part of 'lottie_shape.dart';

/// A group transform (`ty: "tr"`) inside a shape group.
final class LottieGroupTransform extends LottieShape {
  const LottieGroupTransform({
    this.positionX = 0,
    this.animatedPositionX,
    this.animatedPositionY,
    this.positionY = 0,
    this.anchorX = 0,
    this.anchorY = 0,
    this.animatedScaleX,
    this.animatedScaleY,
    this.animatedRotation,
    this.scaleX = 100,
    this.scaleY = 100,
    this.rotation = 0,
    this.opacity = 100,
  });

  /// Animated horizontal translation, when present.
  final LottieAnimatedScalar? animatedPositionX;

  /// Animated vertical translation, when present.
  final LottieAnimatedScalar? animatedPositionY;

  final LottieAnimatedScalar? animatedScaleX;
  final LottieAnimatedScalar? animatedScaleY;
  final LottieAnimatedScalar? animatedRotation;

  bool get hasScale => animatedScaleX != null || animatedScaleY != null || scaleX != 100 || scaleY != 100;

  /// A pure animated rotation can share a fill with fixed sibling contours.
  bool get onlyAnimatesRotation =>
      animatedRotation != null &&
      animatedPositionX == null &&
      animatedPositionY == null &&
      animatedScaleX == null &&
      animatedScaleY == null;

  final double positionX;
  final double positionY;
  final double anchorX;
  final double anchorY;
  final double scaleX;
  final double scaleY;
  final double rotation;
  final double opacity;
}
