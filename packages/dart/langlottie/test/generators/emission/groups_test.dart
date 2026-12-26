import 'dart:io';

import 'package:langlottie/src/models/lottie_animation.dart';
import 'package:langlottie/src/models/lottie_layer.dart';
import 'package:langlottie/src/models/lottie_shape.dart';
import 'package:langlottie/src/parsers/lottie_parser.dart';
import 'package:test/test.dart';

import '../generator_fixture.dart';

void main() {
  test('when siblings share animated scale and rotation, it should transform once and cache held rectangle sizes', () {
    final asset = File('test/fixtures/lotties/group_motion.json');
    final animation = LottieParser.parse(asset.readAsStringSync());
    final code = GeneratorFixture.build(animation, asset.path).generateWidgetClass();
    expect(
      (
        RegExp(r'canvas.rotate\(_group').allMatches(code).length,
        RegExp(r'canvas.scale\(_group').allMatches(code).length,
        code.contains('ScaleY(double frame)'),
        code.contains('LastHeight == halfHeight') && code.contains('..addRRect(_rrect0_0_1Value)'),
        code.contains('saveLayer('),
      ),
      (1, 1, false, true, false),
    );
  });

  test('when nested paints share an animated ancestor, it should compound each paint and evaluate it once', () {
    final animation = LottieParser.parse(
      File('test/fixtures/consumer/nested_shape_paints.json').readAsStringSync(),
    );
    final generator = GeneratorFixture.build(animation, 'assets/lotties/nested_shape_paints.json');

    final code = generator.generateWidgetClass();

    expect(
      (
        RegExp(r'double _treeGroup\d+_\d+_\d+X\(double frame\)').allMatches(code).length,
        RegExp(r'canvas\.translate\(_treeGroup\d+_\d+_\d+X\(frame\), 0\)').allMatches(code).length,
        RegExp(r'canvas\.drawPath\(_treePaintPath').allMatches(code).length,
        RegExp(r'\.\.addRRect\(').allMatches(code).length,
        generator.requiresTypedData,
      ),
      (1, 1, 2, 4, false),
    );
  });

  test('when shape groups overlap, it should paint the bottom Lottie group before the groups above it', () {
    final code = GeneratorFixture.jobCards.generateWidgetClass();

    expect(
      code.indexOf('// Group: Job Card 01 / Surface / Base'),
      lessThan(code.indexOf('// Group: Job Card 01 / Map / Style 03')),
    );
  });

  test('when generating code with multiple shape groups in a layer, it should render both groups', () {
    const multiGroup = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 60,
      inPoint: 0,
      outPoint: 60,
      name: 'Multi Group',
      layers: [
        LottieLayer(
          name: 'Layer',
          shapeGroups: [
            LottieGroup(
              name: 'Group 1',
              items: [
                LottieRect(positionX: 0, positionY: 0, width: 20, height: 20, cornerRadius: 0),
                LottieFill(colorR: 1, colorG: 0, colorB: 0, colorA: 1, opacity: 100),
                LottieGroupTransform(opacity: 100),
              ],
            ),
            LottieGroup(
              name: 'Group 2',
              items: [
                LottieRect(positionX: 10, positionY: 10, width: 20, height: 20, cornerRadius: 0),
                LottieFill(colorR: 0, colorG: 0, colorB: 1, colorA: 1, opacity: 100),
                LottieGroupTransform(opacity: 100),
              ],
            ),
          ],
        ),
      ],
    );
    final generator = GeneratorFixture.build(multiGroup, 'assets/lottie/multi_group.json');
    final code = generator.generateWidgetClass();

    expect(code, allOf(contains('Group: Group 1'), contains('Group: Group 2')));
  });

  test('when a non-zero fill applies to multiple shapes, it should draw them as one compound path', () {
    const multiRect = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 60,
      inPoint: 0,
      outPoint: 60,
      name: 'Multi Rect',
      layers: [
        LottieLayer(
          name: 'Layer',
          shapeGroups: [
            LottieGroup(
              name: 'Group',
              items: [
                LottieRect(positionX: 0, positionY: 0, width: 20, height: 20, cornerRadius: 0),
                LottieRect(positionX: 10, positionY: 10, width: 12, height: 12, cornerRadius: 2),
                LottieFill(colorR: 1, colorG: 0, colorB: 0, colorA: 1, opacity: 100),
                LottieGroupTransform(opacity: 100),
              ],
            ),
          ],
        ),
      ],
    );
    final generator = GeneratorFixture.build(multiRect, 'assets/lottie/multi_rect.json');
    final code = generator.generateWidgetClass();

    expect(
      code,
      allOf(
        contains('static final Path _compoundFillPath0_0 = Path()'),
        contains('..addRRect('),
        contains('canvas.drawPath(_compoundFillPath0_0, compoundFillPaint0)'),
        isNot(contains('PathFillType.evenOdd')),
        isNot(contains('static final RRect _rrect0_0_0')),
      ),
    );
  });

  test('when generating code with an even-odd fill across multiple rects, it should combine them into one path', () {
    const compoundRect = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 60,
      inPoint: 0,
      outPoint: 60,
      name: 'Compound Rect',
      layers: [
        LottieLayer(
          name: 'Layer',
          shapeGroups: [
            LottieGroup(
              name: 'Group',
              items: [
                LottieRect(positionX: 0, positionY: 0, width: 40, height: 40, cornerRadius: 8),
                LottieRect(positionX: 0, positionY: 0, width: 12, height: 12, cornerRadius: 2),
                LottieFill(colorR: 1, colorG: 0, colorB: 0, colorA: 1, opacity: 100, fillRule: 2),
                LottieGroupTransform(opacity: 100),
              ],
            ),
          ],
        ),
      ],
    );
    final generator = GeneratorFixture.build(compoundRect, 'assets/lottie/compound_rect.json');
    final code = generator.generateWidgetClass();

    expect(
      code,
      allOf(
        contains('static final Path _compoundFillPath0_0 = Path()'),
        contains('..fillType = PathFillType.evenOdd'),
        contains('..addRRect('),
        contains('canvas.drawPath(_compoundFillPath0_0, compoundFillPaint0)'),
        isNot(contains('static final RRect _rrect0_0_0')),
        isNot(contains('final bodyRect0_0')),
        isNot(contains('canvas.drawRRect(body0_0, fillPaint0_0)')),
      ),
    );
  });

  test('when generating code with an identity group transform, it should omit redundant canvas stack operations', () {
    final code = GeneratorFixture.sample().generateWidgetClass();

    expect(code, isNot(contains('// Group: Group 1\n    canvas.save();')));
  });

  test('when generating code with group rotation, it should include canvas.rotate', () {
    const rotationAnimation = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 60,
      inPoint: 0,
      outPoint: 60,
      name: 'Rotation',
      layers: [
        LottieLayer(
          name: 'Layer',
          shapeGroups: [
            LottieGroup(
              name: 'Group',
              items: [
                LottieRect(positionX: 0, positionY: 0, width: 50, height: 50, cornerRadius: 0),
                LottieFill(colorR: 1, colorG: 0, colorB: 0, colorA: 1, opacity: 100),
                LottieGroupTransform(opacity: 100, rotation: 45),
              ],
            ),
          ],
          opacity: LottieAnimatedScalar(animated: false, staticValue: 100),
        ),
      ],
    );
    final generator = GeneratorFixture.build(rotationAnimation, 'assets/lottie/rotation.json');
    final code = generator.generateWidgetClass();

    expect(code, contains('canvas.rotate('));
  });

  test('when generating code with group scaling, it should include canvas.scale', () {
    const scaleAnimation = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 60,
      inPoint: 0,
      outPoint: 60,
      name: 'Scale',
      layers: [
        LottieLayer(
          name: 'Layer',
          shapeGroups: [
            LottieGroup(
              name: 'Group',
              items: [
                LottieRect(positionX: 0, positionY: 0, width: 50, height: 50, cornerRadius: 0),
                LottieFill(colorR: 1, colorG: 0, colorB: 0, colorA: 1, opacity: 100),
                LottieGroupTransform(opacity: 100, scaleX: 150, scaleY: 80),
              ],
            ),
          ],
          opacity: LottieAnimatedScalar(animated: false, staticValue: 100),
        ),
      ],
    );
    final generator = GeneratorFixture.build(scaleAnimation, 'assets/lottie/scale.json');
    final code = generator.generateWidgetClass();

    expect(code, contains('canvas.scale'));
  });

  test('when generating code with group anchor, it should include a negative translate', () {
    const anchorAnimation = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 60,
      inPoint: 0,
      outPoint: 60,
      name: 'Anchor',
      layers: [
        LottieLayer(
          name: 'Layer',
          shapeGroups: [
            LottieGroup(
              name: 'Group',
              items: [
                LottieRect(positionX: 0, positionY: 0, width: 50, height: 50, cornerRadius: 0),
                LottieFill(colorR: 1, colorG: 0, colorB: 0, colorA: 1, opacity: 100),
                LottieGroupTransform(opacity: 100, anchorX: 10, anchorY: 20),
              ],
            ),
          ],
          opacity: LottieAnimatedScalar(animated: false, staticValue: 100),
        ),
      ],
    );
    final generator = GeneratorFixture.build(anchorAnimation, 'assets/lottie/anchor.json');
    final code = generator.generateWidgetClass();

    expect(code, contains('translate(-10, -20)'));
  });
}
