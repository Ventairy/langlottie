import 'package:langlottie/src/models/lottie_animation.dart';
import 'package:langlottie/src/models/lottie_keyframe.dart';
import 'package:langlottie/src/models/lottie_layer.dart';
import 'package:langlottie/src/models/lottie_shape.dart';
import 'package:test/test.dart';

import '../generator_fixture.dart';

void main() {
  test('an opaque rotating line cuts out a single draw without allocating an offscreen layer', () {
    final code = _generate(
      cap: 2,
      transform: const LottieGroupTransform(
        positionX: 12,
        positionY: 12,
        anchorX: 4,
        anchorY: 5,
        animatedRotation: LottieAnimatedScalar(
          animated: true,
          keyframes: [
            LottieScalarKeyframe(time: 0, start: 0, end: 90),
            LottieScalarKeyframe(time: 30, start: 90),
          ],
        ),
      ),
    );

    expect(code, contains('const Radius.circular(1.0)'));
    expect(code, contains('..rotateZ(_group0_0_0Rotation(frame)'));
    expect(code, contains('..translateByDouble(-4, -5, 0, 1)'));
    expect(code, contains('if ((overrides.handColor?.a ?? 1) == 1 && _fits(canvas, _mask0))'));
    expect(code, contains('TileMode.clamp, TileMode.clamp'));
    expect(code, contains('shader.dispose();'));
    expect(code, contains('widget.overrides.dialColor == null'));
    expect(code, contains('canvas.clipPath(_cutout)'));
    expect(code, contains('overrides.handColor?.a ?? 1) == 1'));
    expect(code, contains('canvas.saveLayer(matteBounds1, _matteContentPaint);'));
  });

  test('square caps extend the line while butt caps end at the supplied vertices', () {
    expect(_generate(cap: 3), contains('-1.0, -1.0, 9.0, 1.0, Radius.zero'));
    expect(_generate(cap: 1), contains('-0.0, -1.0, 8.0, 1.0, Radius.zero'));
  });

  test('complex or translucent masks keep the source compositing operations', () {
    for (final code in [
      _generate(alpha: .75),
      _generate(opacity: 75),
      _generate(curved: true),
      _generate(dashes: const [2, 3]),
      _generate(transform: const LottieGroupTransform(scaleX: 200)),
      _generate(transform: const LottieGroupTransform(opacity: 50)),
      _generate(matte: LottieMatte.alpha),
      _generate(extraDraw: true),
    ]) {
      expect(code, contains('canvas.saveLayer('));
      expect(code, isNot(contains('_cutout')));
    }
  });
}

String _generate({
  int cap = 1,
  double alpha = 1,
  double opacity = 100,
  bool curved = false,
  bool extraDraw = false,
  List<double> dashes = const [],
  LottieMatte matte = LottieMatte.invertedAlpha,
  LottieGroupTransform? transform,
}) {
  const shape = LottieRect(positionX: 10, positionY: 10, width: 20, height: 20, cornerRadius: 2, direction: 1);
  final animation = LottieAnimation(
    width: 24,
    height: 24,
    frameRate: 60,
    inPoint: 0,
    outPoint: 60,
    name: 'Cutout',
    layers: [
      LottieLayer(
        name: 'Hand',
        shapeGroups: [
          LottieGroup(
            name: 'Needle',
            items: [
              LottiePath(
                vertices: const [
                  [0, 0],
                  [8, 0],
                ],
                closed: false,
                inTangents: const [
                  [0, 0],
                  [0, 0],
                ],
                outTangents: [
                  if (curved) [0, 4] else [0, 0],
                  [0, 0],
                ],
              ),
              LottieStroke(
                colorR: 0,
                colorG: 0,
                colorB: 0,
                colorA: alpha,
                width: 2,
                opacity: opacity,
                lineCap: cap,
                dashLengths: dashes,
              ),
              ?transform,
            ],
          ),
        ],
      ),
      LottieLayer(
        name: 'Dial',
        matte: matte,
        shapeGroups: [
          LottieGroup(
            name: 'Face',
            items: [
              shape,
              if (extraDraw) shape,
              const LottieFill(colorR: 1, colorG: 0, colorB: 0, colorA: 1, opacity: 100, fillRule: 1),
            ],
          ),
        ],
      ),
    ],
  );
  return GeneratorFixture.build(animation, 'cutout.json').generateWidgetClass();
}
