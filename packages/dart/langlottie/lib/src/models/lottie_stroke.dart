part of 'lottie_shape.dart';

/// A stroke (`ty: "st"`).
final class LottieStroke extends LottieShape {
  const LottieStroke({
    required this.colorR,
    required this.colorG,
    required this.colorB,
    required this.colorA,
    required this.opacity,
    required this.width,
    this.animatedWidth,
    this.animatedOpacity,
    this.lineCap = 1,
    this.lineJoin = 1,
    this.dashLengths = const [],
    this.dashOffset,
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

  /// Color keyframes for an animated solid stroke.
  final LottieFillPalette? palette;

  /// Width keyframes when the width changes over time.
  final LottieAnimatedScalar? animatedWidth;

  /// Opacity keyframes in percent when the opacity changes over time.
  final LottieAnimatedScalar? animatedOpacity;

  /// Whether this stroke can contribute pixels at any point.
  bool get canDraw => (opacity > 0 || animatedOpacity != null) && (width > 0 || animatedWidth != null);

  /// Initial stroke width.
  final double width;

  /// Line cap: 1 = butt, 2 = round, 3 = square.
  final int lineCap;

  /// Line join: 1 = miter, 2 = round, 3 = bevel.
  final int lineJoin;

  /// Alternating dash and gap lengths in local coordinates.
  final List<double> dashLengths;

  /// Distance into the dash pattern at the start of each contour.
  final LottieAnimatedScalar? dashOffset;
}
