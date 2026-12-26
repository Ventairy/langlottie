part of 'lottie_shape.dart';

/// A rounded rectangle shape (`ty: "rc"`).
final class LottieRect extends LottieShape {
  const LottieRect({
    required this.positionX,
    required this.positionY,
    required this.width,
    required this.height,
    required this.cornerRadius,
    this.animatedPositionX,
    this.animatedPositionY,
    this.animatedWidth,
    this.animatedHeight,
    this.direction = 1,
  });

  /// Initial center X.
  final double positionX;

  /// Initial center Y.
  final double positionY;

  /// Center X keyframes when the rectangle moves horizontally.
  final LottieAnimatedScalar? animatedPositionX;

  /// Center Y keyframes when the rectangle moves vertically.
  final LottieAnimatedScalar? animatedPositionY;

  /// Total width.
  final double width;

  /// Total height.
  final double height;

  final LottieAnimatedScalar? animatedWidth;
  final LottieAnimatedScalar? animatedHeight;
  bool get hasAnimatedSize => animatedWidth != null || animatedHeight != null;

  /// Whether the bounds can change independently of the layer or group.
  bool get hasAnimatedGeometry => hasAnimatedSize || animatedPositionX != null || animatedPositionY != null;

  /// Corner radius.
  final double cornerRadius;

  /// Drawing direction: 1 = clockwise, 3 = counter-clockwise.
  final int direction;
}
