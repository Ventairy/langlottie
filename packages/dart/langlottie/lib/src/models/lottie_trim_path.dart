part of 'lottie_shape.dart';

/// A trim-path modifier (`ty: "tm"`).
final class LottieTrimPath extends LottieShape {
  const LottieTrimPath({required this.start, required this.end, required this.offset, required this.mode});

  /// Visible segment start as a percentage from 0 to 100.
  final LottieAnimatedScalar start;

  /// Visible segment end as a percentage from 0 to 100.
  final LottieAnimatedScalar end;

  /// Cyclic path offset in degrees, where 360 is one complete path length.
  final LottieAnimatedScalar offset;

  /// How this modifier treats multiple shapes in its group.
  final LottieTrimPathMode mode;
}
