import 'lottie_keyframe.dart';

/// An animated or static scalar value.
///
/// When [animated] is `false`, the value is [staticValue].
/// When [animated] is `true`, the value is interpolated from [keyframes].
final class LottieAnimatedScalar {
  const LottieAnimatedScalar({required this.animated, this.staticValue = 0, this.keyframes = const []});

  /// Whether this property has keyframe animation.
  final bool animated;

  /// Static value used when [animated] is `false`.
  final double staticValue;

  /// Keyframes used when [animated] is `true`.
  final List<LottieScalarKeyframe> keyframes;

  /// The value before any interpolation, including a held first frame.
  double get initialValue => keyframes.firstOrNull?.start ?? staticValue;

  /// Repeated values can be emitted as constants. A curved path may still move
  /// between identical endpoints, so its samples also count as motion.
  bool get changes {
    if (!animated) return false;
    final initial = initialValue;
    return keyframes.any(
      (key) => key.motionSamples.isNotEmpty || key.start != initial || key.end != null && key.end != initial,
    );
  }
}
