part of 'lottie_layer.dart';

/// Supported ways to use the preceding layer as an opacity mask.
enum LottieMatte {
  /// Paint the layer normally.
  none,

  /// Keep content where the preceding layer is opaque.
  alpha,

  /// Keep content where the preceding layer is transparent.
  invertedAlpha;

  /// Maps the validated `tt` field to the layer's compositing mode.
  static LottieMatte fromValue(Object? value) => switch (value) {
    1 => alpha,
    2 => invertedAlpha,
    _ => none,
  };

  /// Flutter blend mode used to apply the mask to isolated content.
  String get blendMode => switch (this) {
    none => 'srcOver',
    alpha => 'dstIn',
    invertedAlpha => 'dstOut',
  };
}
