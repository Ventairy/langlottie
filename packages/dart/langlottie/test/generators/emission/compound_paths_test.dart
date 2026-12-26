import 'package:langlottie/src/models/lottie_animation.dart';
import 'package:langlottie/src/models/lottie_layer.dart';
import 'package:langlottie/src/models/lottie_shape.dart';
import 'package:test/test.dart';

import '../generator_fixture.dart';

void main() {
  test('when generating code with multiple stroke-only paths, it should draw one combined stroke path', () {
    const compoundStroke = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 60,
      inPoint: 0,
      outPoint: 60,
      name: 'Compound Stroke',
      layers: [
        LottieLayer(
          name: 'Layer',
          shapeGroups: [
            LottieGroup(
              name: 'Group',
              items: [
                LottiePath(
                  vertices: [
                    [0, 0],
                    [10, 0],
                  ],
                  inTangents: [
                    [0, 0],
                    [0, 0],
                  ],
                  outTangents: [
                    [0, 0],
                    [0, 0],
                  ],
                  closed: false,
                ),
                LottiePath(
                  vertices: [
                    [0, 0],
                    [0, 10],
                  ],
                  inTangents: [
                    [0, 0],
                    [0, 0],
                  ],
                  outTangents: [
                    [0, 0],
                    [0, 0],
                  ],
                  closed: false,
                ),
                LottieStroke(colorR: 1, colorG: 0, colorB: 0, colorA: 1, opacity: 100, width: 2),
              ],
            ),
          ],
        ),
      ],
    );
    final generator = GeneratorFixture.build(compoundStroke, 'assets/lottie/compound_stroke.json');
    final code = generator.generateWidgetClass();

    expect(
      code,
      allOf(
        contains('static final Path _compoundStrokePath0_0 = Path()'),
        contains('..addPath(__path0_0_0, Offset.zero)'),
        contains('..addPath(__path0_0_1, Offset.zero)'),
        contains('canvas.drawPath(_compoundStrokePath0_0, compoundStrokePaint0);'),
        isNot(contains('canvas.drawPath(__path0_0_0, strokePaint0_0);')),
      ),
    );
  });

  test('when generating code with filled paths and a stroke, it should not combine strokes', () {
    const filledStroke = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 60,
      inPoint: 0,
      outPoint: 60,
      name: 'Filled Stroke',
      layers: [
        LottieLayer(
          name: 'Layer',
          shapeGroups: [
            LottieGroup(
              name: 'Group',
              items: [
                LottiePath(
                  vertices: [
                    [0, 0],
                    [10, 0],
                  ],
                  inTangents: [
                    [0, 0],
                    [0, 0],
                  ],
                  outTangents: [
                    [0, 0],
                    [0, 0],
                  ],
                  closed: false,
                ),
                LottiePath(
                  vertices: [
                    [0, 0],
                    [0, 10],
                  ],
                  inTangents: [
                    [0, 0],
                    [0, 0],
                  ],
                  outTangents: [
                    [0, 0],
                    [0, 0],
                  ],
                  closed: false,
                ),
                LottieFill(colorR: 1, colorG: 1, colorB: 1, colorA: 1, opacity: 100),
                LottieStroke(colorR: 1, colorG: 0, colorB: 0, colorA: 1, opacity: 100, width: 2),
              ],
            ),
          ],
        ),
      ],
    );
    final generator = GeneratorFixture.build(filledStroke, 'assets/lottie/filled_stroke.json');
    final code = generator.generateWidgetClass();

    expect(code, isNot(contains('compoundStrokePath0')));
  });
}
