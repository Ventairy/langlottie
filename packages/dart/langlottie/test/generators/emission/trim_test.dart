import 'dart:io';

import 'package:langlottie/src/models/lottie_animation.dart';
import 'package:langlottie/src/models/lottie_layer.dart';
import 'package:langlottie/src/models/lottie_shape.dart';
import 'package:langlottie/src/parsers/lottie_parser.dart';
import 'package:test/test.dart';

import '../generator_fixture.dart';

void main() {
  test('when strokes share a trim, it should trim once and skip invisible draws', () {
    final asset = File('test/fixtures/lotties/stroke_motion.json');
    final animation = LottieParser.parse(asset.readAsStringSync());
    final code = GeneratorFixture.build(animation, asset.path).generateWidgetClass();
    expect(
      code,
      allOf(
        contains('var trimmedPath0_0 = _trimPath('),
        contains('if (trimStrokePaint0_0_1Opacity > 0)'),
        contains('if (trimStrokePaint0_0_1Width > 0)'),
        contains('canvas.drawPath(trimmedPath0_0, trimStrokePaint0_0);'),
        contains('canvas.drawPath(trimmedPath0_0, trimStrokePaint0_0_1);'),
      ),
    );
  });

  test('when small animated strokes share a trim, it should change units only after measuring the path', () {
    final asset = File('test/fixtures/lotties/stroke_motion.json');
    final animation = LottieParser.parse(asset.readAsStringSync());
    final code = GeneratorFixture.build(animation, asset.path).generateWidgetClass();
    expect(
      code,
      allOf(
        contains('ImageFilter.isShaderFilterSupported ? 1.0 : 32.0'),
        contains('canvas.scale(1 / _strokeUnits)'),
        contains('..strokeWidth = trimStrokePaint0_0_1Width * _strokeUnits'),
        contains('trimmedPath0_0 = trimmedPath0_0.transform(_strokeMatrix)'),
        contains('_trimSourcePath0_0.computeMetrics()'),
      ),
    );
  });

  for (final (scenario, from, to) in [
    ('large', '[56,10]', '[150,10]'),
    ('dashed', '"w": {"k": 12}', '"w": {"k": 12}, "d": [{"n":"d","v":{"k":3}}]'),
    ('filled', '"ty": "tm"', '"ty": "fl", "c":{"k":[1,0,0]}}, {"ty": "tm"'),
  ]) {
    test('when a trimmed stack is $scenario, it should keep the original stroke coordinates', () {
      final source = File('test/fixtures/lotties/stroke_motion.json').readAsStringSync().replaceFirst(from, to);
      final animation = LottieParser.parse(source);
      final generator = GeneratorFixture.build(animation, 'stack.json');
      expect((generator.requiresImageFilter, generator.generateWidgetClass().contains('_strokeUnits')), (false, false));
    });
  }

  test('when a full trim holds, it should draw the original path without trimming again', () {
    final source = File('test/fixtures/lotties/stroke_motion.json')
        .readAsStringSync()
        .replaceAll('"op": 31', '"op": 45');
    final animation = LottieParser.parse(source);
    final code = GeneratorFixture.build(animation, 'complete.json').generateWidgetClass();
    expect(code, contains('frame >= 30 ? _trimSourcePath0_0 : _trimPath('));
  });

  test('when a partial curve trim holds before the layer ends, it should reuse the final path', () {
    final source = File('test/fixtures/lotties/color_stroke.json')
        .readAsStringSync()
        .replaceFirst('"i": [[0,0],[0,0]]', '"i": [[0,0],[-8,10]]')
        .replaceAll('"op": 31', '"op": 45');
    final animation = LottieParser.parse(source);
    final code = GeneratorFixture.build(animation, 'held.json').generateWidgetClass();
    expect(
      code,
      allOf(contains('static final Path _heldTrim0_0'), contains('frame >= 30 ? _heldTrim0_0 : _trimPath(')),
    );
  });

  test('when a trimmed stroke changes color, it should use the eased color unless overridden', () {
    final asset = File('test/fixtures/lotties/color_stroke.json');
    final animation = LottieParser.parse(asset.readAsStringSync());
    final source = GeneratorFixture.build(animation, asset.path).generateWidgetClass();
    expect(
      source,
      allOf(
        contains('overrides.lineColor ?? _palette0(frame)'),
        contains('Color.lerp('),
        contains('_transformCurve0('),
      ),
    );
  });

  test('an animated line keeps cubic timing without creating paths or metrics', () {
    final source = File('test/fixtures/lotties/trim_path.json').readAsStringSync();
    final generator = GeneratorFixture.build(LottieParser.parse(source), 'line.json');
    expect(generator.requiresPathMetrics, isFalse);
    expect(
      generator.generateWidgetClass(),
      allOf([
        contains('final t = _trimSample(_line0_0, trim)'),
        contains('* t * t * (3 - 2 * t)'),
        contains('_distance0_0(_keyframes0Trim0End(frame))'),
        contains('if (from0_0 != to0_0)'),
        contains('math.min(from0_0, to0_0) - 3.0, -3.0,'),
        contains('canvas.drawRRect('),
        contains('ink.style = PaintingStyle.stroke'),
        isNot(contains('PathMetric')),
        isNot(contains('Path()')),
      ]),
    );
  });

  test('when generating an animated trim curve, it should extract the visible path segment', () {
    final source = File('test/fixtures/lotties/trim_path.json')
        .readAsStringSync()
        .replaceFirst('"i": [[0, 0], [0, 0]]', '"i": [[0, 0], [-12, 20]]');
    final animation = LottieParser.parse(source);

    final code = GeneratorFixture.build(animation, 'assets/lotties/trim_path.json').generateWidgetClass();

    expect(
      code,
      allOf(
        contains('double _keyframes0Trim0End(double frame)'),
        contains('final trimmedPath0_0 = _trimPath('),
        contains('_trimSourcePath0_0, _trimMetrics0_0, 0, 0, _keyframes0Trim0End(frame), 0'),
        contains('sequential: false'),
        contains('metrics.length == 1 && normalizedEnd <= 1'),
        contains('return metric.extractPath('),
      ),
    );
  });

  test('when trimming multiple geometric shapes sequentially, it should emit one continuous source path', () {
    const trimAnimation = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 30,
      inPoint: 0,
      outPoint: 30,
      name: 'Sequential trim',
      layers: [
        LottieLayer(
          name: 'Shapes',
          shapeGroups: [
            LottieGroup(
              name: 'Trimmed shapes',
              items: [
                LottieRect(positionX: 25, positionY: 50, width: 20, height: 20, cornerRadius: 2),
                LottieEllipse(positionX: 75, positionY: 50, width: 20, height: 20),
                LottieStroke(colorR: 1, colorG: 0, colorB: 0, colorA: 1, opacity: 100, width: 2),
                LottieTrimPath(
                  start: LottieAnimatedScalar(animated: false, staticValue: 10),
                  end: LottieAnimatedScalar(animated: false, staticValue: 60),
                  offset: LottieAnimatedScalar(animated: false, staticValue: 90),
                  mode: LottieTrimPathMode.sequential,
                ),
              ],
            ),
          ],
        ),
      ],
    );

    final code = GeneratorFixture.build(trimAnimation, 'assets/lotties/sequential.json').generateWidgetClass();

    expect(
      code,
      allOf(
        contains('static final Path _trimSourcePath0_0 = Path()'),
        contains('..addRRect('),
        contains('..addOval('),
        contains('static final double _trimTotalLength0_0 = _trimMetrics0_0.fold<double>('),
        contains('_trimSourcePath0_0, _trimMetrics0_0, _trimTotalLength0_0, 10, 60, 90, sequential: true'),
      ),
    );
  });
}
