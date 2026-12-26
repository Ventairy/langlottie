/// The source is malformed or has inconsistent Lottie metadata.
final class InvalidLottieException extends FormatException {
  /// Describes the malformed input and its location in the source.
  const InvalidLottieException(super.message);

  @override
  String toString() => 'InvalidLottieException: $message';
}
