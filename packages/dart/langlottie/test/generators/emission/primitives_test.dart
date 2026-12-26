import 'dart:io';

import 'package:langlottie/src/models/lottie_animation.dart';
import 'package:langlottie/src/models/lottie_layer.dart';
import 'package:langlottie/src/models/lottie_shape.dart';
import 'package:langlottie/src/parsers/lottie_parser.dart';
import 'package:test/test.dart';

import '../generator_fixture.dart';

void main() {
  test('when ellipse axes animate together, it should evaluate one diameter and draw a native circle', () {
    final asset = File('test/fixtures/lotties/ellipse_size.json');
    final animation = LottieParser.parse(asset.readAsStringSync());
    final source = GeneratorFixture.build(animation, asset.path).generateWidgetClass();
    expect(
      source,
      allOf(
        contains('canvas.drawCircle(const Offset('),
        contains('canvas.drawOval('),
        isNot(contains('_ellipseRect0_0_0Height')),
        isNot(contains('Path()')),
        isNot(contains('saveLayer(')),
      ),
    );
  });

  test('when matching diameters ease differently, it should evaluate both ellipse axes', () {
    const asset = '''
  {
    "v":"5.7.0","fr":30,"ip":0,"op":30,"w":50,"h":50,
    "layers":[{"ty":4,"ip":0,"op":30,"ks":{},"shapes":[
      {"ty":"el","p":{"k":[25,25]},"s":{"a":1,"k":[
        {"t":0,"s":[8,8],"o":{"x":[0.2,0.8],"y":0},"i":{"x":0.8,"y":1}},
        {"t":30,"s":[44,44]}
      ]}},
      {"ty":"fl","c":{"k":[1,0,0,1]},"o":{"k":100},"r":2}
    ]}]
  }
  ''';
    final source = GeneratorFixture.build(LottieParser.parse(asset), 'oval.json').generateWidgetClass();
    expect(source, allOf(contains('Height(frame)'), contains('canvas.drawOval('), isNot(contains('drawCircle('))));
  });

  test('when a rectangle grows from a fixed edge, it should evaluate only its size and draw directly', () {
    final asset = File('test/fixtures/lotties/rectangle_motion.json');
    final animation = LottieParser.parse(asset.readAsStringSync());
    final code = GeneratorFixture.build(animation, asset.path).generateWidgetClass();
    expect(
      code,
      allOf(
        contains('final height = _rrect0_0_0Height(frame);'),
        contains('RRect.fromLTRBXY(10, 12, 26, 12 + height, 8, 8)'),
        contains('canvas.drawRRect(rect0_0'),
        isNot(contains('_rrect0_0_0Y(')),
        isNot(contains('canvas.translate(')),
        isNot(contains('Path()')),
      ),
    );
  });

  for (final (scenario, change) in [
    ('different easing', '"o": {"x": 0.3, "y": 0},'),
    ('an independent end value', '"e": [18,28], "o": {"x": 0.42, "y": 0},'),
    ('a different hold', '"h": 1, "o": {"x": 0.42, "y": 0},'),
    ('a curved position', '"to": [6,5], "ti": [6,-5], "o": {"x": 0.42, "y": 0},'),
  ]) {
    test('when a rectangle uses $scenario, it should calculate the center and height independently', () {
      final asset = File('test/fixtures/lotties/rectangle_motion.json');
      final source = asset.readAsStringSync().replaceFirst('"o": {"x": 0.42, "y": 0},', change);
      final code = GeneratorFixture.build(LottieParser.parse(source), asset.path).generateWidgetClass();
      expect(
        code,
        allOf(
          contains('final centerY = _rrect0_0_0Y(frame);'),
          contains('final halfHeight = _rrect0_0_0Height(frame) / 2;'),
          contains('centerY - halfHeight'),
          contains('centerY + halfHeight'),
        ),
      );
    });
  }

  test('when a rectangle grows left from its right edge, it should evaluate only the width', () {
    const source = '''
  {"w":64,"h":64,"fr":30,"ip":0,"op":31,"layers":[{"ty":4,"shapes":[
    {"ty":"rc","p":{"a":1,"k":[{"t":0,"s":[36,16],"e":[24,16]},{"t":30,"s":[24,16]}]},
     "s":{"a":1,"k":[{"t":0,"s":[8,12],"e":[32,12]},{"t":30,"s":[32,12]}]}},
    {"ty":"fl","c":{"k":[1,0,0]}}
  ]}]}
  ''';
    final code = GeneratorFixture.build(LottieParser.parse(source), 'grow.json').generateWidgetClass();
    expect(
      code,
      allOf(
        contains('RRect.fromLTRBXY(40 - width, 10, 40, 22, 0, 0)'),
        isNot(contains('_rrect0_0_0X(')),
      ),
    );
  });

  test('when a rectangle moves under a shared fill, it should invalidate only the changing geometry', () {
    const source = '''
  {"w":64,"h":64,"fr":30,"ip":0,"op":31,"layers":[{"ty":4,"shapes":[
    {"ty":"rc","s":{"k":[8,12]},"p":{"a":1,"k":[{"t":0,"s":[36,16]},{"t":30,"s":[24,16]}]}},
    {"ty":"rc","s":{"k":[16,12]},"p":{"k":[25,25]}},
    {"ty":"fl","c":{"k":[1,0,0]},"r":2}
  ]}]}
  ''';
    final code = GeneratorFixture.build(LottieParser.parse(source), 'pair.json').generateWidgetClass();
    expect(
      code,
      allOf(
        contains('_rrect0_0_0LastX == centerX'),
        contains('_compoundFillPath0_0Revision0 == _rrect0_0_0Revision'),
        contains('static final RRect _compoundFillPath0_0RRect1'),
        contains('..addRRect(_rrect0_0_0Value)'),
        contains('canvas.drawPath(_compoundFillPath0_0(frame)'),
      ),
    );
  });

  test('when a rectangle has identical position keyframes, it should emit one static rectangle', () {
    const source = '''
  {"w":64,"h":64,"fr":30,"ip":0,"op":31,"layers":[{"ty":4,"shapes":[
    {"ty":"rc","s":{"k":[8,12]},"p":{"a":1,"k":[{"t":0,"s":[36,16]},{"t":30,"s":[36,16]}]}},
    {"ty":"fl","c":{"k":[1,0,0]}}
  ]}]}
  ''';
    final code = GeneratorFixture.build(LottieParser.parse(source), 'still.json').generateWidgetClass();
    expect(code, allOf(contains('static final RRect _rrect0_0_0'), isNot(contains('_rrect0_0_0Last'))));
  });

  test('when generating code with an ellipse shape, it should include drawOval', () {
    const ellipseAnimation = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 60,
      inPoint: 0,
      outPoint: 60,
      name: 'Ellipse Anim',
      layers: [
        LottieLayer(
          name: 'Ellipse Layer',
          shapeGroups: [
            LottieGroup(
              name: 'Ellipse Group',
              items: [
                LottieEllipse(positionX: 0, positionY: 0, width: 80, height: 60, direction: 1),
                LottieFill(colorR: 1, colorG: 0, colorB: 0, colorA: 1, opacity: 100),
                LottieGroupTransform(opacity: 100),
              ],
            ),
          ],
          opacity: LottieAnimatedScalar(animated: false, staticValue: 100),
        ),
      ],
    );
    final generator = GeneratorFixture.build(ellipseAnimation, 'assets/lottie/ellipse.json');
    final code = generator.generateWidgetClass();

    expect(
      code,
      allOf(
        contains('static final Rect _ellipseRect0_0_0 = Rect.fromCenter('),
        contains('canvas.drawOval(_ellipseRect0_0_0, fillPaint0_0);'),
      ),
    );
  });

  test('when generating code for an ellipse with stroke, it should include strokePaint', () {
    const ellipseAnimation = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 60,
      inPoint: 0,
      outPoint: 60,
      name: 'Ellipse Stroke',
      layers: [
        LottieLayer(
          name: 'Ellipse Layer',
          shapeGroups: [
            LottieGroup(
              name: 'Group',
              items: [
                LottieEllipse(positionX: 0, positionY: 0, width: 80, height: 60, direction: 1),
                LottieStroke(colorR: 0, colorG: 0, colorB: 1, colorA: 1, opacity: 100, width: 3),
                LottieGroupTransform(opacity: 100),
              ],
            ),
          ],
          opacity: LottieAnimatedScalar(animated: false, staticValue: 100),
        ),
      ],
    );
    final generator = GeneratorFixture.build(ellipseAnimation, 'assets/lottie/ellipse_stroke.json');
    final code = generator.generateWidgetClass();

    expect(code, allOf(contains('drawOval'), contains('strokePaint')));
  });

  test('when generating code without strokes, it should omit the unused stroke paint', () {
    const fillOnlyAnimation = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 60,
      inPoint: 0,
      outPoint: 60,
      name: 'Fill Only',
      layers: [
        LottieLayer(
          name: 'Fill Layer',
          shapeGroups: [
            LottieGroup(
              name: 'Fill Group',
              items: [
                LottieRect(positionX: 0, positionY: 0, width: 50, height: 50, cornerRadius: 0, direction: 1),
                LottieFill(colorR: 1, colorG: 0, colorB: 0, colorA: 1, opacity: 100),
                LottieGroupTransform(opacity: 100),
              ],
            ),
          ],
          opacity: LottieAnimatedScalar(animated: false, staticValue: 100),
        ),
      ],
    );
    final generator = GeneratorFixture.build(fillOnlyAnimation, 'assets/lottie/fill_only.json');
    final code = generator.generateWidgetClass();

    expect(code, isNot(contains('final Paint _strokePaint')));
  });
}
