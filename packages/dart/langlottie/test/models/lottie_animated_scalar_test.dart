import 'package:langlottie/src/models/lottie_animated_scalar.dart';
import 'package:langlottie/src/models/lottie_keyframe.dart';
import 'package:test/test.dart';

void main() {
  group('LottieAnimatedScalar', () {
    test('when animated is false, it should store the static value', () {
      const scalar = LottieAnimatedScalar(animated: false, staticValue: 75);

      expect((scalar.animated, scalar.staticValue), (false, 75));
    });

    test('when animated is true, it should store keyframes', () {
      const keyframe = LottieScalarKeyframe(time: 0, start: 10);
      const scalar = LottieAnimatedScalar(animated: true, keyframes: [keyframe]);

      expect((scalar.animated, scalar.keyframes.length), (true, 1));
    });

    test('when keyframes are not provided, they should default to empty', () {
      const scalar = LottieAnimatedScalar(animated: true);

      expect(scalar.keyframes, isEmpty);
    });

    test('when staticValue is not provided, it should default to 0', () {
      const scalar = LottieAnimatedScalar(animated: false);

      expect(scalar.staticValue, 0);
    });
    test('when all keyframe values match, it should preserve the first value as a constant', () {
      const scalar = LottieAnimatedScalar(
        animated: true,
        keyframes: [LottieScalarKeyframe(time: 0, start: 12, end: 12), LottieScalarKeyframe(time: 5, start: 12)],
      );

      expect((scalar.initialValue, scalar.changes), (12, false));
    });

    test('when a curve returns to its start, it should retain its motion samples', () {
      const scalar = LottieAnimatedScalar(
        animated: true,
        keyframes: [
          LottieScalarKeyframe(time: 0, start: 0, end: 0, motionSamples: [0, 1, 0]),
        ],
      );

      expect(scalar.changes, isTrue);
    });
  });
}
