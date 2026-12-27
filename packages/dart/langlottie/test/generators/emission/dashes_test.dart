import 'package:langlottie/src/generators/lottie_generator.dart';
import 'package:langlottie/src/models/lottie_animation.dart';
import 'package:langlottie/src/models/lottie_keyframe.dart';
import 'package:langlottie/src/models/lottie_layer.dart';
import 'package:langlottie/src/models/lottie_shape.dart';
import 'package:test/test.dart';

import '../generator_fixture.dart';

void main() {
  test('when enough round dashes follow a gentle curve, one batch keeps the original phase', () {
    final generator = _dashes();
    final code = generator.generateWidgetClass();
    expect(
      [generator.requiresTypedData, generator.requiresPathMetrics, generator.requiresLottieBackdrop, code],
      [
        true,
        false,
        true,
        allOf(
          contains('canvas.drawRawAtlas('),
          contains('final phase = _dash0Offset(frame) % 14;'),
          contains('canvas.drawPath(_dash0(frame), strokePaint0_0)'),
          contains('widget.overrides.outlineColor == null'),
          contains('layerOpacity == 1 && _fits(canvas, _dash0Tiles)'),
          contains('_dash0Tiles?.release()'),
          isNot(contains('computeMetrics()')),
        ),
      ],
    );
  });

  for (final (scenario, generator) in [
    ('partial opacity', _dashes(alpha: .75)),
    ('multiple ranges', _dashes(pattern: const [4, 5, 3, 2])),
    ('sharp turns', _dashes(corner: true)),
    ('touching strokes', _dashes(pattern: const [5, 1])),
    ('very few dashes', _dashes(pattern: const [12, 20])),
  ]) {
    test('when a contour has $scenario, use the measured cubic without a texture', () {
      expect(
        generator.generateWidgetClass(),
        allOf(contains('return _drawDashes('), contains('path.cubicTo('), isNot(contains('drawRawAtlas'))),
      );
    });
  }

  test('when two vertices coincide, let Flutter measure the degenerate contour', () {
    final generator = _dashes(degenerate: true);
    expect(
      [generator.requiresPathMetrics, generator.generateWidgetClass()],
      [true, allOf(contains('.computeMetrics()'), isNot(contains('_drawDashes(')))],
    );
  });

  test('when a fill shares the contour, retain the original path for both paints', () {
    final generator = _dashes(filled: true);
    expect(
      generator.generateWidgetClass(),
      allOf(contains('canvas.drawPath(__path0_0_0, fillPaint0_0)'), contains('__path0_0_0.computeMetrics()')),
    );
  });

  test('when a path is closed, include the final curve back to the first vertex', () {
    final code = _dashes(closed: true).generateWidgetClass();
    expect(code, contains('const <double>[0, 0, 50, 4, 100, 4, 150, 0, 150, 0, 0, 0, 0, 0]'));
  });
}

LottieGenerator _dashes({
  double alpha = 1,
  List<double> pattern = const [8, 6],
  bool corner = false,
  bool degenerate = false,
  bool filled = false,
  bool closed = false,
}) {
  const origin = <double>[0, 0];
  final path = LottiePath(
    closed: closed,
    vertices: [
      origin,
      if (degenerate) origin,
      if (corner) [75, 75],
      [150, 0],
    ],
    inTangents: [
      origin,
      if (degenerate) origin,
      if (corner) origin,
      [-50, 4],
    ],
    outTangents: [
      if (degenerate) origin,
      [50, 4],
      if (corner) origin,
      origin,
    ],
  );
  final line = LottieStroke(
    colorR: 1,
    colorG: 0,
    colorB: 0,
    colorA: alpha,
    width: 3,
    opacity: 100,
    lineCap: 2,
    lineJoin: 2,
    dashLengths: pattern,
    dashOffset: const LottieAnimatedScalar(
      animated: true,
      keyframes: [
        LottieScalarKeyframe(time: 0, start: -3, end: 22),
        LottieScalarKeyframe(time: 60, start: 22),
      ],
    ),
  );
  final group = LottieGroup(
    name: 'Path',
    items: [
      path,
      line,
      if (filled) const LottieFill(colorR: 1, colorG: 1, colorB: 1, colorA: 1, opacity: 100),
    ],
  );
  final animation = LottieAnimation(
    width: 160,
    height: 100,
    frameRate: 60,
    inPoint: 0,
    outPoint: 60,
    name: 'Border',
    layers: [
      LottieLayer(name: 'Outline', shapeGroups: [group]),
    ],
  );
  return GeneratorFixture.build(animation, 'border.json');
}
