part of 'lottie_shape.dart';

/// A solid or gradient fill (`ty: "fl"` or `"gf"`).
final class LottieFill extends LottieShape {
  const LottieFill({
    required this.colorR,
    required this.colorG,
    required this.colorB,
    required this.colorA,
    required this.opacity,
    this.fillRule = 1,
    this.palette,
  });

  /// Red component (0.0–1.0).
  final double colorR;

  /// Green component (0.0–1.0).
  final double colorG;

  /// Blue component (0.0–1.0).
  final double colorB;

  /// Alpha component (0.0–1.0).
  final double colorA;

  /// Opacity (0–100).
  final double opacity;

  /// Fill rule: 1 = non-zero, 2 = even-odd.
  final int fillRule;

  final LottieFillPalette? palette;
}
