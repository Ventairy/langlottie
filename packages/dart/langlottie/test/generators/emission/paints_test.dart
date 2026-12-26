import 'dart:convert';
import 'dart:io';

import 'package:langlottie/src/models/lottie_animation.dart';
import 'package:langlottie/src/models/lottie_layer.dart';
import 'package:langlottie/src/models/lottie_shape.dart';
import 'package:langlottie/src/parsers/lottie_parser.dart';
import 'package:test/test.dart';

import '../generator_fixture.dart';

void main() {
  final movingStroke = File('test/fixtures/consumer/moving_stroke.json').readAsStringSync();

  test('when a small compound stroke morphs, it should scale both contours during assembly on Skia', () {
    final generator = GeneratorFixture.build(LottieParser.parse(movingStroke), 'moving.json');
    expect(
      [generator.requiresImageFilter, generator.generateWidgetClass()],
      [
        true,
        allOf([
          contains('ImageFilter.isShaderFilterSupported ? 1.0 : 8.0'),
          contains('..addPath(__path0_0_0Value, Offset.zero, matrix4: _compoundStrokeMatrix)'),
          contains('..addPath(__path0_0_1, Offset.zero, matrix4: _compoundStrokeMatrix)'),
          contains('canvas.scale(1 / _compoundStrokeUnits)'),
          contains('..strokeWidth = 6 * _compoundStrokeUnits'),
          isNot(contains('.transform(_compoundStrokeMatrix)')),
        ]),
      ],
    );
  });

  for (final (scenario, from, to) in [
    ('static', '[[10,40],[50,40]]', '[[10,20],[30,20]]'),
    ('large at the end', '[50,40]', '[50,98]'),
    ('spread across contours', '[50,60]', '[-70,60]'),
    ('curved at the end', '[50,40]],"i":[[0,0],[0,0]]', '[50,40]],"i":[[0,0],[2,4]]'),
    ('curved at the start', '"o":[[0,0],[0,0]]', '"o":[[4,2],[0,0]]'),
    ('dashed', '"w":{"k":6}', '"w":{"k":6},"d":[{"n":"d","v":{"k":2}}]'),
    ('filled', '{"ty":"st"', '{"ty":"fl","c":{"k":[1,0,0,1]}},{"ty":"st"'),
  ]) {
    test('when a compound stroke is $scenario, it should preserve the original path units', () {
      final animation = LottieParser.parse(movingStroke.replaceFirst(from, to));
      final generator = GeneratorFixture.build(animation, 'moving.json');
      expect(
        [generator.requiresImageFilter, generator.generateWidgetClass()],
        [false, allOf(isNot(contains('_compoundStrokeUnits')), isNot(contains('..lineTo(')))],
      );
    });
  }

  test('when stroke keyframes never change, it should emit only static paint values', () {
    final source = File('test/fixtures/lotties/stroke_motion.json')
        .readAsStringSync()
        .replaceFirst('"s": [0]', '"s": [8]')
        .replaceFirst('"s": [0]', '"s": [100]');
    final animation = LottieParser.parse(source);
    final code = GeneratorFixture.build(animation, 'constant.json').generateWidgetClass();
    expect(code, allOf(contains('..strokeWidth = 8'), isNot(contains('_strokeScalar'))));
  });

  test('when fill and stroke share color keyframes, it should interpolate once per frame', () {
    final source = File('test/fixtures/lotties/color_stroke.json').readAsStringSync();
    final json = jsonDecode(source) as Map<String, Object?>;
    final layers = (json['layers']! as List<Object?>).cast<Map<String, Object?>>();
    final line = (layers.first['shapes']! as List<Object?>).cast<Map<String, Object?>>();
    final background = (layers.last['shapes']! as List<Object?>).cast<Map<String, Object?>>();
    background.last['c'] = line[1]['c'];
    final animation = LottieParser.parse(jsonEncode(json));
    final code = GeneratorFixture.build(animation, 'shared.json').generateWidgetClass();
    expect((RegExp(r'Color\.lerp\(').allMatches(code).length, code.contains('_palette0Frame == frame')), (1, true));
  });

  test('when a stroke has dashes and an animated offset, it should cache metrics and evaluate the offset', () {
    final asset = File('test/fixtures/lotties/dashed_line.json');
    final animation = LottieParser.parse(asset.readAsStringSync());
    final generator = GeneratorFixture.build(animation, asset.path);
    expect(
      (generator.requiresPathMetrics, generator.generateWidgetClass()),
      allOf(
        predicate<(bool, String)>((result) => result.$1),
        predicate<(bool, String)>(
          (result) =>
              result.$2.contains('static final List<PathMetric> _dash0Metrics') &&
              result.$2.contains('_dash0Offset(frame)'),
        ),
      ),
    );
  });

  test('when compiling color fills, it should cache the static shader and emit native animated colors', () {
    final animation = LottieParser.parse(File('test/fixtures/lotties/color_fills.json').readAsStringSync());
    final source = GeneratorFixture.build(animation, 'color_fills.json').generateWidgetClass();
    expect(
      source,
      allOf(
        contains('static final _palette2 = ui.Gradient.radial'),
        contains('ui.Gradient.linear'),
        contains('Color.lerp'),
        isNot(contains('saveLayer(')),
      ),
    );
  });

  test('when generating code with stroke butt cap and bevel join, it should emit the correct options', () {
    const lineStyleAnimation = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 60,
      inPoint: 0,
      outPoint: 60,
      name: 'Line Style',
      layers: [
        LottieLayer(
          name: 'Layer',
          shapeGroups: [
            LottieGroup(
              name: 'Group',
              items: [
                LottieRect(positionX: 0, positionY: 0, width: 50, height: 50, cornerRadius: 0),
                LottieStroke(
                  colorR: 0,
                  colorG: 0,
                  colorB: 0,
                  colorA: 1,
                  opacity: 100,
                  width: 2,
                  lineCap: 1,
                  lineJoin: 3,
                ),
                LottieGroupTransform(opacity: 100),
              ],
            ),
          ],
          opacity: LottieAnimatedScalar(animated: false, staticValue: 100),
        ),
      ],
    );
    final generator = GeneratorFixture.build(lineStyleAnimation, 'assets/lottie/line_style.json');
    final code = generator.generateWidgetClass();

    expect(code, allOf(contains('StrokeCap.butt'), contains('StrokeJoin.bevel')));
  });
}
