/// The source uses a Lottie feature the Flutter generator cannot render.
final class UnsupportedLottieFeature implements Exception {
  /// Describes the unsupported feature and its location in the source.
  const UnsupportedLottieFeature(this.message);

  /// Diagnostic reported by the compiler.
  final String message;

  @override
  String toString() => 'UnsupportedLottieFeature: $message';
}
