import 'package:langlottie/src/parsers/invalid_lottie_exception.dart';
import 'package:test/test.dart';

void main() {
  test('when printed, it should include the exception name and message', () {
    const error = InvalidLottieException('Missing width');
    expect(error.toString(), 'InvalidLottieException: Missing width');
  });

  test('when the compiler supplies no source offsets, it should preserve null values', () {
    const error = InvalidLottieException('Missing width');
    expect((error.offset, error.source), (null, null));
  });
}
