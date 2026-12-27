import 'package:langlottie/src/models/lottie_animation.dart';
import 'package:langlottie/src/models/lottie_composition.dart';
import 'package:langlottie/src/models/lottie_keyframe.dart';
import 'package:langlottie/src/models/lottie_layer.dart';
import 'package:test/test.dart';

import '../generator_fixture.dart';

void main() {
  test('when no visible value changes, it should avoid starting or subscribing to a ticker', () {
    final code = _generate([_layer()]);
    expect(code, allOf(contains('lottieHasMotion => false;'), isNot(contains('super(repaint:'))));
  });

  test('when one property changes continuously, it should use the animation directly', () {
    final code = _generate([
      _layer(
        keys: const [
          LottieScalarKeyframe(time: 0, start: 0, end: 10),
          LottieScalarKeyframe(time: 100, start: 10),
        ],
      ),
    ]);
    expect(code, allOf(contains('super(repaint: _animationProgress)'), isNot(contains('_stillUntil'))));
  });

  test('when time is held between distinct poses, it should separate the jump and preserve manual seeks', () {
    final code = _generate([
      _layer(
        keys: const [
          LottieScalarKeyframe(time: 0, start: 0, hold: true),
          LottieScalarKeyframe(time: 35, start: 10),
        ],
      ),
    ]);
    expect(
      code,
      stringContainsInOrder([
        '_animationProgress.addListener(_advance)',
        '_animationProgress.removeListener(_advance)',
        'math.min(_lastPaintedProgress, next)',
        'math.max(_lastPaintedProgress, next)',
        'progress < 0.35) { return 0.35; }',
        'progress >= 0.35) { return 1.0; }',
      ]),
    );
  });

  test('when visibility changes on a static layer, it should never sleep through the boundaries', () {
    final code = _generate([_layer(visibleFrom: 25, visibleUntil: 75)]);
    expect(
      code,
      stringContainsInOrder([
        'progress < 0.25) { return 0.25; }',
        'progress >= 0.25 && progress < 0.75) { return 0.75; }',
        'progress >= 0.75) { return 1.0; }',
      ]),
    );
  });

  test('when two layers overlap in time, it should skip only their shared rest', () {
    final code = _generate([
      _layer(keys: const [LottieScalarKeyframe(time: 0, start: 0), LottieScalarKeyframe(time: 40, start: 1)]),
      _layer(keys: const [LottieScalarKeyframe(time: 25, start: 0), LottieScalarKeyframe(time: 85, start: 1)]),
    ]);
    expect(code, allOf(contains('progress >= 0.85) { return 1.0; }'), isNot(contains('progress >= 0.4)'))));
  });

  test('when the same child plays on two clocks, it should project both intervals into the parent', () {
    const references = [
      LottieLayer(name: 'A', referenceId: 'child', shapeGroups: [], startTime: 10, stretch: 2),
      LottieLayer(name: 'B', referenceId: 'child', shapeGroups: [], startTime: 70),
    ];
    final code = _generate(
      references,
      compositions: {
        'child': LottieComposition(
          id: 'child',
          width: 30,
          height: 30,
          layers: [
            _layer(
              visibleUntil: 0,
              keys: const [
                LottieScalarKeyframe(time: 0, start: 0),
                LottieScalarKeyframe(time: 20, start: 30),
              ],
            ),
          ],
        ),
      },
    );
    expect(
      code,
      stringContainsInOrder([
        'progress < 0.1) { return 0.1; }',
        'progress >= 0.5 && progress < 0.7) { return 0.7; }',
        'progress >= 0.9) { return 1.0; }',
      ]),
    );
  });

  test('when a curved path returns to the same value, it should preserve the motion between keys', () {
    final code = _generate([
      _layer(
        keys: const [
          LottieScalarKeyframe(time: 0, start: 0, end: 0, motionSamples: [0, 1, 0]),
          LottieScalarKeyframe(time: 100, start: 0),
        ],
      ),
    ]);
    expect(code, contains('super(repaint: _animationProgress)'));
  });

  test('when an animation has many long holds, it should search the boundaries in both directions', () {
    final code = _generate([
      _layer(
        keys: [
          for (var i = 0; i <= 10; i++) LottieScalarKeyframe(time: i * 10.0, start: i.toDouble(), hold: true),
        ],
      ),
    ]);
    expect(code, allOf(contains('static const _holds'), contains('while (low < high)')));
  });
}

LottieLayer _layer({int visibleFrom = 0, int visibleUntil = 100, List<LottieScalarKeyframe> keys = const []}) =>
    LottieLayer(
      name: 'Content',
      shapeGroups: GeneratorFixture.animation.layers.first.shapeGroups,
      inPoint: visibleFrom,
      outPoint: visibleUntil,
      positionX: keys.isEmpty ? null : LottieAnimatedScalar(animated: true, keyframes: keys),
    );

String _generate(List<LottieLayer> layers, {Map<String, LottieComposition> compositions = const {}}) {
  final animation = LottieAnimation(
    width: 80,
    height: 80,
    frameRate: 60,
    inPoint: 0,
    outPoint: 100,
    name: 'Pause',
    layers: layers,
    compositions: compositions,
  );
  return GeneratorFixture.build(animation, 'pause.json').generateWidgetClass();
}
