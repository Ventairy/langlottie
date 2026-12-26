import 'package:langlottie/src/models/lottie_animation.dart';
import 'package:langlottie/src/models/lottie_composition.dart';
import 'package:langlottie/src/models/lottie_keyframe.dart';
import 'package:langlottie/src/models/lottie_layer.dart';
import 'package:langlottie/src/models/lottie_shape.dart';
import 'package:langlottie/src/models/lottie_text.dart';
import 'package:test/test.dart';

import '../generator_fixture.dart';

void main() {
  test('when a layer is statically transparent, it should omit its geometry and reusable paints', () {
    const transparentLayer = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 60,
      inPoint: 0,
      outPoint: 60,
      name: 'Transparent layer',
      layers: [
        LottieLayer(
          name: 'Hidden layer',
          shapeGroups: [
            LottieGroup(
              name: 'Shape',
              items: [
                LottieRect(positionX: 20, positionY: 20, width: 20, height: 20, cornerRadius: 0),
                LottieFill(colorR: 1, colorG: 0, colorB: 0, colorA: 1, opacity: 100),
              ],
            ),
          ],
          opacity: LottieAnimatedScalar(animated: false, staticValue: 0),
          positionX: LottieAnimatedScalar(
            animated: true,
            keyframes: [
              LottieScalarKeyframe(
                time: 0,
                start: 0,
                end: 20,
                outX: 0.25,
                outY: 0.1,
                inX: 0.75,
                inY: 0.9,
              ),
              LottieScalarKeyframe(time: 60, start: 20),
            ],
          ),
        ),
      ],
    );
    final code = GeneratorFixture.build(
      transparentLayer,
      'assets/lotties/transparent_layer.json',
    ).generateWidgetClass();

    expect(
      code,
      allOf(
        contains('final Color? hiddenLayerColor;'),
        isNot(contains('final Paint _fillPaint')),
        isNot(contains('static final RRect _rrect0_0_0')),
        isNot(contains('void _drawHiddenLayer0')),
        isNot(contains('_keyframes0PositionX')),
        isNot(contains('_transformCurve0')),
      ),
    );
  });

  test('when a text layer is statically transparent, it should omit its painter cache', () {
    const animation = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 60,
      inPoint: 0,
      outPoint: 60,
      name: 'Transparent text',
      layers: [
        LottieLayer(
          name: 'Hidden',
          shapeGroups: [],
          text: LottieText(
            value: 'hidden',
            fontFamily: 'sans-serif',
            fontWeight: 400,
            italic: false,
            fontSize: 20,
            lineHeight: 24,
            tracking: 0,
            justification: 0,
            colorR: 1,
            colorG: 1,
            colorB: 1,
            colorA: 1,
          ),
          opacity: LottieAnimatedScalar(animated: false, staticValue: 0),
        ),
      ],
    );
    final code = GeneratorFixture.build(animation, 'assets/lotties/transparent_text.json').generateWidgetClass();

    expect(
      code,
      allOf(
        contains('final String? hiddenText;'),
        contains('final Color? hiddenTextColor;'),
        isNot(contains('_textPainter0')),
        isNot(contains('disposeResources')),
      ),
    );
  });

  test('when a matte precomposition is unreachable, it should omit its rendering work', () {
    const animation = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 60,
      inPoint: 0,
      outPoint: 60,
      name: 'Unreachable matte',
      layers: [],
      compositions: {
        'unused': LottieComposition(
          id: 'unused',
          width: 100,
          height: 100,
          layers: [
            LottieLayer(
              name: 'Unused matte source',
              shapeGroups: [
                LottieGroup(
                  name: 'Source shape',
                  items: [
                    LottieRect(positionX: 50, positionY: 50, width: 40, height: 40, cornerRadius: 0),
                    LottieFill(colorR: 1, colorG: 0, colorB: 0, colorA: 1, opacity: 100),
                  ],
                ),
              ],
            ),
            LottieLayer(
              name: 'Unused matte target',
              shapeGroups: [
                LottieGroup(
                  name: 'Target shape',
                  items: [
                    LottieRect(positionX: 50, positionY: 50, width: 80, height: 80, cornerRadius: 0),
                    LottieFill(colorR: 0, colorG: 0, colorB: 1, colorA: 1, opacity: 100),
                  ],
                ),
              ],
              matte: LottieMatte.alpha,
            ),
            LottieLayer(
              name: 'Unused text',
              shapeGroups: [],
              text: LottieText(
                value: 'unused',
                fontFamily: 'sans-serif',
                fontWeight: 400,
                italic: false,
                fontSize: 20,
                lineHeight: 24,
                tracking: 0,
                justification: 0,
                colorR: 1,
                colorG: 1,
                colorB: 1,
                colorA: 1,
              ),
            ),
          ],
        ),
      },
    );
    final code = GeneratorFixture.build(animation, 'assets/lotties/unreachable_matte.json').generateWidgetClass();

    expect(
      code,
      allOf(
        isNot(contains('_matteContentPaint')),
        isNot(contains('_alphaPaint')),
        isNot(contains('void _drawUnusedMatteSource')),
        isNot(contains('void _drawUnusedMatteTarget')),
        isNot(contains('unusedText')),
        isNot(contains('_textPainter2')),
        isNot(contains('disposeResources')),
      ),
    );
  });

  test('when a precomposition wrapper is statically hidden, it should omit its subtree', () {
    const animation = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 60,
      inPoint: 0,
      outPoint: 60,
      name: 'Hidden precomposition',
      layers: [
        LottieLayer(
          name: 'Hidden wrapper',
          shapeGroups: [],
          referenceId: 'hidden',
          opacity: LottieAnimatedScalar(animated: false, staticValue: 0),
        ),
      ],
      compositions: {
        'hidden': LottieComposition(
          id: 'hidden',
          width: 100,
          height: 100,
          layers: [
            LottieLayer(
              name: 'Dead shape',
              shapeGroups: [
                LottieGroup(
                  name: 'Shape',
                  items: [
                    LottieRect(positionX: 50, positionY: 50, width: 80, height: 80, cornerRadius: 0),
                    LottieFill(colorR: 1, colorG: 0, colorB: 0, colorA: 1, opacity: 100),
                  ],
                ),
              ],
            ),
          ],
        ),
      },
    );
    final code = GeneratorFixture.build(animation, 'assets/lotties/hidden_precomp.json').generateWidgetClass();

    expect(
      code,
      allOf(
        isNot(contains('final Paint _fillPaint')),
        isNot(contains('static final RRect _rrect1_0_0')),
        isNot(contains('void _drawDeadShape1')),
        isNot(contains('deadShapeColor')),
      ),
    );
  });

  test('when an alpha-matte target precomposition is empty, it should omit the source precomposition subtree', () {
    const animation = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 60,
      inPoint: 0,
      outPoint: 60,
      name: 'Empty matte target',
      layers: [
        LottieLayer(name: 'Matte source', shapeGroups: [], referenceId: 'matte'),
        LottieLayer(
          name: 'Empty target',
          shapeGroups: [],
          referenceId: 'empty',
          matte: LottieMatte.alpha,
        ),
      ],
      compositions: {
        'matte': LottieComposition(
          id: 'matte',
          width: 100,
          height: 100,
          layers: [
            LottieLayer(
              name: 'Dead nested',
              shapeGroups: [
                LottieGroup(
                  name: 'Nested shape',
                  items: [
                    LottieRect(positionX: 50, positionY: 50, width: 40, height: 40, cornerRadius: 0),
                    LottieFill(colorR: 1, colorG: 0, colorB: 0, colorA: 1, opacity: 100),
                  ],
                ),
              ],
            ),
          ],
        ),
        'empty': LottieComposition(id: 'empty', width: 100, height: 100, layers: []),
      },
    );
    final code = GeneratorFixture.build(animation, 'assets/lotties/empty_matte_target.json').generateWidgetClass();

    expect(
      code,
      allOf(
        isNot(contains('deadNestedColor')),
        isNot(contains('_rrect2_0_0')),
        isNot(contains('void _drawDeadNested2')),
        isNot(contains('_matteContentPaint')),
      ),
    );
  });
}
