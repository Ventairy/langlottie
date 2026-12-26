import 'package:langlottie/src/models/lottie_animation.dart';
import 'package:langlottie/src/models/lottie_keyframe.dart';
import 'package:langlottie/src/models/lottie_layer.dart';
import 'package:langlottie/src/models/lottie_shape.dart';
import 'package:test/test.dart';

import '../generator_fixture.dart';

void main() {
  test('when generating code with animated layer opacity, it should emit a specialized scalar evaluator', () {
    const animatedAnimation = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 60,
      inPoint: 0,
      outPoint: 60,
      name: 'Animated Opacity',
      layers: [
        LottieLayer(
          name: 'Anim Layer',
          shapeGroups: [],
          opacity: LottieAnimatedScalar(
            animated: true,
            keyframes: [LottieScalarKeyframe(time: 0, start: 100, end: 0), LottieScalarKeyframe(time: 60, start: 0)],
          ),
        ),
      ],
    );
    final generator = GeneratorFixture.build(animatedAnimation, 'assets/lottie/animated_opacity.json');
    final code = generator.generateWidgetClass();

    expect(
      code,
      allOf(
        contains('double _keyframes0Opacity(double frame)'),
        contains('final t = frame / 60;'),
        isNot(contains('List<_DotdartScalarKeyframe>')),
        isNot(contains('for (var i = 0; i < kfs.length - 1; i++)')),
      ),
    );
  });

  test('when generating code with incomplete easing handles, it should fall back to linear interpolation', () {
    const incompleteEasingAnimation = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 60,
      inPoint: 0,
      outPoint: 60,
      name: 'Incomplete Easing',
      layers: [
        LottieLayer(
          name: 'Anim Layer',
          shapeGroups: [],
          opacity: LottieAnimatedScalar(
            animated: true,
            keyframes: [LottieScalarKeyframe(time: 0, start: 100, end: 0, outX: 0.42)],
          ),
        ),
      ],
    );
    final generator = GeneratorFixture.build(incompleteEasingAnimation, 'assets/lottie/incomplete_easing.json');
    final code = generator.generateWidgetClass();

    expect(code, isNot(contains('const Cubic(')));
  });

  test('when easing handles lie on the diagonal, it should interpolate directly', () {
    const identityEasingAnimation = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 60,
      inPoint: 0,
      outPoint: 60,
      name: 'Identity Easing',
      layers: [
        LottieLayer(
          name: 'Anim Layer',
          shapeGroups: [],
          opacity: LottieAnimatedScalar(
            animated: true,
            keyframes: [
              LottieScalarKeyframe(time: 0, start: 100, end: 0, outX: 0.25, outY: 0.25, inX: 0.75, inY: 0.75),
              LottieScalarKeyframe(time: 60, start: 0),
            ],
          ),
        ),
      ],
    );
    final code = GeneratorFixture.build(
      identityEasingAnimation,
      'assets/lottie/identity_easing.json',
    ).generateWidgetClass();

    expect(
      code,
      allOf(
        contains('final eased = t;'),
        isNot(contains('_transformCurve')),
        isNot(contains('const Cubic(')),
      ),
    );
  });

  test('when animated properties share easing, it should solve the cubic only once for the same progress', () {
    const sharedKeyframes = [
      LottieScalarKeyframe(time: 0, start: 0, end: 100, outX: 0.42, outY: 0, inX: 0.58, inY: 1),
      LottieScalarKeyframe(time: 60, start: 100),
    ];
    const sharedEasingAnimation = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 60,
      inPoint: 0,
      outPoint: 60,
      name: 'Shared Easing',
      layers: [
        LottieLayer(
          name: 'Anim Layer',
          shapeGroups: [],
          opacity: LottieAnimatedScalar(animated: true, keyframes: sharedKeyframes),
          rotation: LottieAnimatedScalar(animated: true, keyframes: sharedKeyframes),
        ),
      ],
    );
    final generator = GeneratorFixture.build(sharedEasingAnimation, 'assets/lottie/shared_easing.json');
    final code = generator.generateWidgetClass();

    expect(
      code,
      allOf(
        contains('double _transformCurve0(double t)'),
        contains('final eased = _transformCurve0(t);'),
        predicate<String>((value) => RegExp(r'const Cubic\(').allMatches(value).length == 1),
      ),
    );
  });

  test('when an animated property never changes value, it should compile it as a static transform', () {
    const constantAnimation = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 60,
      inPoint: 0,
      outPoint: 60,
      name: 'Constant Transform',
      layers: [
        LottieLayer(
          name: 'Layer',
          shapeGroups: [
            LottieGroup(
              name: 'Visible',
              items: [
                LottieRect(positionX: 0, positionY: 0, width: 10, height: 10, cornerRadius: 0),
                LottieFill(colorR: 1, colorG: 0, colorB: 0, colorA: 1, opacity: 100),
              ],
            ),
          ],
          positionX: LottieAnimatedScalar(
            animated: true,
            keyframes: [
              LottieScalarKeyframe(time: 0, start: 25, end: 25, outX: 0.42, outY: 0, inX: 0.58, inY: 1),
              LottieScalarKeyframe(time: 60, start: 25),
            ],
          ),
        ),
      ],
    );
    final generator = GeneratorFixture.build(constantAnimation, 'assets/lottie/constant_transform.json');
    final code = generator.generateWidgetClass();

    expect(code, allOf(contains('canvas.translate(25, 0);'), isNot(contains('_keyframes0PositionX'))));
  });

  test('when one animated segment has no value delta, it should skip easing work for that segment', () {
    const constantSegmentAnimation = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 60,
      inPoint: 0,
      outPoint: 60,
      name: 'Constant Segment',
      layers: [
        LottieLayer(
          name: 'Layer',
          shapeGroups: [],
          rotation: LottieAnimatedScalar(
            animated: true,
            keyframes: [
              LottieScalarKeyframe(time: 0, start: 0, end: 0, outX: 0.42, outY: 0, inX: 0.58, inY: 1),
              LottieScalarKeyframe(time: 30, start: 0, end: 90),
              LottieScalarKeyframe(time: 60, start: 90),
            ],
          ),
        ),
      ],
    );
    final generator = GeneratorFixture.build(constantSegmentAnimation, 'assets/lottie/constant_segment.json');
    final code = generator.generateWidgetClass();

    expect(code, contains('if (frame < 30) {\n      return 0;\n    }'));
  });

  test('when adjacent keyframe segments hold the same value, it should compile them into one interval', () {
    const compactedAnimation = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 60,
      inPoint: 0,
      outPoint: 30,
      name: 'Compacted holds',
      layers: [
        LottieLayer(
          name: 'Layer',
          shapeGroups: [],
          opacity: LottieAnimatedScalar(
            animated: true,
            keyframes: [
              LottieScalarKeyframe(time: 0, start: 0, hold: true),
              LottieScalarKeyframe(time: 10, start: 0, hold: true),
              LottieScalarKeyframe(time: 20, start: 0, hold: true),
              LottieScalarKeyframe(time: 30, start: 100),
            ],
          ),
        ),
      ],
    );

    final code = GeneratorFixture.build(compactedAnimation, 'assets/lottie/compacted.json').generateWidgetClass();

    expect(
      code,
      allOf(
        contains('if (frame < 30) {'),
        isNot(contains('if (frame < 10) {')),
        isNot(contains('if (frame < 20) {')),
      ),
    );
  });
}
