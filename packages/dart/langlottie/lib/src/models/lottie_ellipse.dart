part of 'lottie_shape.dart';

/// An ellipse shape (`ty: "el"`).
final class LottieEllipse extends LottieShape {
  const LottieEllipse({
    required this.positionX,
    required this.positionY,
    required this.width,
    required this.height,
    this.animatedWidth,
    this.animatedHeight,
    this.direction = 1,
  });

  /// Center X.
  final double positionX;

  /// Center Y.
  final double positionY;

  /// Total width.
  final double width;

  /// Total height.
  final double height;

  final LottieAnimatedScalar? animatedWidth;
  final LottieAnimatedScalar? animatedHeight;
  bool get hasAnimatedSize => animatedWidth != null || animatedHeight != null;

  /// Drawing direction: 1 = clockwise, 3 = counter-clockwise.
  final int direction;
}
