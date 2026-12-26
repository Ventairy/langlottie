import 'dart:io';

import 'package:langlottie/src/models/lottie_animation.dart';
import 'package:langlottie/src/models/lottie_composition.dart';
import 'package:langlottie/src/models/lottie_layer.dart';
import 'package:langlottie/src/models/lottie_shape.dart';
import 'package:langlottie/src/parsers/lottie_parser.dart';
import 'package:test/test.dart';

import '../generator_fixture.dart';

void main() {
  final movingStroke = File('test/fixtures/consumer/moving_stroke.json').readAsStringSync();

  test('when a parent scales uniformly, it should reuse one axis and skip fully collapsed layers', () {
    final code = GeneratorFixture.build(LottieParser.parse(movingStroke), 'moving.json').generateWidgetClass();
    expect(
      code,
      allOf(
        contains('if (scaleX == 0) return;'),
        contains('canvas.scale(scaleX);'),
        contains('canvas.scale(_keyframes1ScaleX(frame) / 100);'),
        isNot(contains('ScaleY(double frame)')),
      ),
    );
  });

  test('when layer axes have different values, it should retain both evaluations', () {
    final animation = LottieParser.parse(movingStroke.replaceFirst('[100,100]', '[100,70]'));
    final code = GeneratorFixture.build(animation, 'moving.json').generateWidgetClass();
    expect(code, allOf(contains('_keyframes1ScaleY(double frame)'), contains('canvas.scale(scaleX, scaleY);')));
  });

  test('when a layer has a parent controller, it should apply the parent transform before the layer transform', () {
    final code = GeneratorFixture.jobCards.generateWidgetClass();
    final drawMethod = code.indexOf('void _drawJobCard01FrontInstance0');
    final parentRotation = code.indexOf('canvas.rotate(_keyframes12Rotation(frame)', drawMethod);
    final childTranslation = code.indexOf('canvas.translate(229, 249.5)', drawMethod);

    expect(
      (parentRotation > drawMethod, childTranslation > parentRotation),
      (true, true),
    );
  });

  test('when a layer only controls its children, it should not emit a standalone draw call or method', () {
    final source = File('test/fixtures/lotties/cataqui_job_cards_carousel.json').readAsStringSync();
    final parsedAnimation = LottieParser.parse(source);

    final code = GeneratorFixture.build(parsedAnimation, 'assets/lotties/job_cards.json').generateWidgetClass();

    expect(
      code,
      allOf(
        contains('// Parent transform: Job Card 01 / Orbit Controller'),
        isNot(contains('_drawJobCard01OrbitController12(canvas, frame, 1);')),
        isNot(contains('void _drawJobCard01OrbitController12(')),
      ),
    );
  });

  test('when a precomposition shifts child time, it should retain the child visibility guard', () {
    const shiftedCompositionAnimation = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 60,
      inPoint: 0,
      outPoint: 60,
      name: 'Shifted child',
      layers: [
        LottieLayer(
          name: 'Reference',
          shapeGroups: [],
          referenceId: 'child',
          inPoint: 0,
          outPoint: 60,
          startTime: 10,
        ),
      ],
      compositions: {
        'child': LottieComposition(
          id: 'child',
          width: 100,
          height: 100,
          layers: [
            LottieLayer(
              name: 'Child',
              shapeGroups: [
                LottieGroup(
                  name: 'Visible',
                  items: [
                    LottieRect(positionX: 0, positionY: 0, width: 10, height: 10, cornerRadius: 0),
                    LottieFill(colorR: 1, colorG: 0, colorB: 0, colorA: 1, opacity: 100),
                  ],
                ),
              ],
              inPoint: 0,
              outPoint: 60,
            ),
          ],
        ),
      },
    );

    final code = GeneratorFixture.build(
      shiftedCompositionAnimation,
      'assets/lottie/shifted_child.json',
    ).generateWidgetClass();
    final childMethod = code.substring(code.indexOf('void _drawChild1'));

    expect(childMethod, contains('if (frame < 0 || frame >= 60) return;'));
  });

  test('when generating code with multiple layers, it should emit multiple draw methods', () {
    const multiLayer = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 60,
      inPoint: 0,
      outPoint: 60,
      name: 'Multi Layer',
      layers: [
        LottieLayer(
          name: 'Layer A',
          shapeGroups: [
            LottieGroup(
              name: 'Group A',
              items: [
                LottieRect(positionX: 0, positionY: 0, width: 50, height: 50, cornerRadius: 0),
                LottieFill(colorR: 1, colorG: 0, colorB: 0, colorA: 1, opacity: 100),
                LottieGroupTransform(opacity: 100),
              ],
            ),
          ],
        ),
        LottieLayer(
          name: 'Layer B',
          shapeGroups: [
            LottieGroup(
              name: 'Group B',
              items: [
                LottieRect(positionX: 10, positionY: 10, width: 30, height: 30, cornerRadius: 0),
                LottieFill(colorR: 0, colorG: 0, colorB: 1, colorA: 1, opacity: 100),
                LottieGroupTransform(opacity: 100),
              ],
            ),
          ],
        ),
      ],
    );
    final generator = GeneratorFixture.build(multiLayer, 'assets/lottie/multi_layer.json');
    final code = generator.generateWidgetClass();

    expect(code, allOf(contains('_drawLayerA0'), contains('_drawLayerB1')));
  });

  test('when generating code with multiple layers, it should paint later Lottie layers behind earlier layers', () {
    const multiLayer = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 60,
      inPoint: 0,
      outPoint: 60,
      name: 'Layer Order',
      layers: [
        LottieLayer(
          name: 'Top Layer',
          shapeGroups: [
            LottieGroup(
              name: 'Top',
              items: [
                LottieRect(positionX: 0, positionY: 0, width: 10, height: 10, cornerRadius: 0),
                LottieFill(colorR: 1, colorG: 0, colorB: 0, colorA: 1, opacity: 100),
              ],
            ),
          ],
        ),
        LottieLayer(
          name: 'Bottom Layer',
          shapeGroups: [
            LottieGroup(
              name: 'Bottom',
              items: [
                LottieRect(positionX: 0, positionY: 0, width: 10, height: 10, cornerRadius: 0),
                LottieFill(colorR: 0, colorG: 0, colorB: 1, colorA: 1, opacity: 100),
              ],
            ),
          ],
        ),
      ],
    );
    final generator = GeneratorFixture.build(multiLayer, 'assets/lottie/layer_order.json');
    final code = generator.generateWidgetClass();

    expect(
      code.indexOf('_drawBottomLayer1(canvas, frame, 1);') < code.indexOf('_drawTopLayer0(canvas, frame, 1);'),
      isTrue,
    );
  });
}
