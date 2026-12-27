import 'package:langlottie/src/models/lottie_animation.dart';
import 'package:langlottie/src/models/lottie_fill_palette.dart';
import 'package:langlottie/src/models/lottie_keyframe.dart';
import 'package:langlottie/src/models/lottie_layer.dart';
import 'package:langlottie/src/models/lottie_shape.dart';
import 'package:test/test.dart';

import '../generator_fixture.dart';

void main() {
  test('gradients with a common transform share one masked image with a live fallback', () {
    final code = _scene();
    expect(
      code,
      allOf(
        contains('_gradient1 = _DotdartLottieBackdrop.resolve('),
        contains('if (!_drawGradient1(canvas, frame))'),
        contains('canvas.saveLayer(matteBounds1, _alphaPaint)'),
        contains('canvas.translate(_keyframes1PositionX(frame), 0)'),
        contains('tile.prepare(canvas, bounds, _recordGradient1)'),
        contains('..blendMode = BlendMode.dstIn'),
        contains('_gradient1?.release()'),
      ),
    );
  });

  for (final (reason, code) in [
    ('different rectangles', _scene(width: 19)),
    ('different keyframes', _scene(end: 9)),
    ('the same endpoints with different motion paths', _scene(samples: const [0, 2, 8])),
    ('a narrow gradient band', _scene(stop: .005)),
    ('an inset corner', _scene(radius: 1)),
    ('additional layer opacity', _scene(opacity: 80)),
  ]) {
    test('preserve separate compositing for $reason', () {
      expect(
        code,
        allOf(
          contains('canvas.saveLayer(matteBounds1, _alphaPaint)'),
          isNot(contains('_recordGradient1')),
        ),
      );
    });
  }
}

String _scene({
  double width = 18,
  double end = 8,
  List<double> samples = const [],
  double stop = 1,
  double radius = 0,
  double opacity = 100,
}) {
  LottieLayer layer(bool mask) {
    final paint = LottieFillPalette(
      poses: const [
        (start: [0xffffffff, 0x00ffffff], end: <int>[]),
      ],
      timing: const LottieAnimatedScalar(animated: false),
      stops: [0, if (mask) stop else 1],
      geometry: (x: 0, y: 0, endX: mask ? 0 : 18, endY: mask ? 12 : 0, radial: false),
    );
    return LottieLayer(
      name: mask ? 'Mask' : 'Target',
      matte: mask ? LottieMatte.none : LottieMatte.alpha,
      positionX: LottieAnimatedScalar(
        animated: true,
        keyframes: [
          LottieScalarKeyframe(time: 0, start: 0, motionSamples: mask ? samples : const []),
          LottieScalarKeyframe(time: 60, start: mask ? end : 8),
        ],
      ),
      opacity: LottieAnimatedScalar(animated: false, staticValue: mask ? opacity : 100),
      shapeGroups: [
        LottieGroup(
          name: 'Ramp',
          items: [
            LottieRect(positionX: 0, positionY: 0, width: mask ? width : 18, height: 12, cornerRadius: radius),
            LottieFill(colorR: 1, colorG: 1, colorB: 1, colorA: 1, opacity: 100, palette: paint),
          ],
        ),
      ],
    );
  }

  return GeneratorFixture.build(
    LottieAnimation(
      width: 80,
      height: 60,
      frameRate: 60,
      inPoint: 0,
      outPoint: 60,
      name: 'Trail',
      layers: [layer(true), layer(false)],
    ),
    'trail.json',
  ).generateWidgetClass();
}
