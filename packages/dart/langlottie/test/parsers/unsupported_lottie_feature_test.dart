import 'package:langlottie/src/parsers/unsupported_lottie_feature.dart';
import 'package:test/test.dart';

void main() {
  test('when printed, it should include the exception name and message', () {
    const error = UnsupportedLottieFeature('Unsupported camera layer');
    expect(error.toString(), 'UnsupportedLottieFeature: Unsupported camera layer');
  });
}
