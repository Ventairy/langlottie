import 'package:langlottie/src/models/lottie_animation.dart';
import 'package:langlottie/src/models/lottie_keyframe.dart';
import 'package:langlottie/src/models/lottie_layer.dart';
import 'package:langlottie/src/models/lottie_shape.dart';
import 'package:test/test.dart';

import '../generator_fixture.dart';

void main() {
  test('an untrimmed axis-aligned round stroke becomes a fixed capsule', () {
    final code = _curve(trim: false, collapsed: true);
    expect(
      code,
      allOf(
        contains('static const _capsule0_0 = RRect.fromLTRBXY('),
        contains('canvas.drawRRect(_capsule0_0, _strokePaint..style = PaintingStyle.fill'),
        contains('_strokePaint.style = PaintingStyle.stroke;'),
        isNot(contains('computeMetrics()')),
      ),
    );
    expect(_curve(trim: false, collapsed: true, cap: 1), isNot(contains('_capsule0_0')));
    expect(_curve(trim: false), isNot(contains('_capsule0_0')));
  });

  test('trimming a collapsed cubic preserves the distance to parameter mapping', () {
    expect(
      _curve(collapsed: true),
      allOf(
        contains('final t = _trimSample(_line0_0, trim);'),
        contains('t * t * (3 - 2 * t)'),
        contains('canvas.drawRRect('),
        isNot(contains('computeMetrics()')),
      ),
    );
    expect(_curve(collapsed: true, offset: 15), contains('_trimPath(_trimSourcePath0_0'));
  });

  for (final sign in [-1.0, 1.0]) {
    test('a round trim winding in direction $sign uses the fitted arc until magnified', () {
      expect(
        _curve(bend: sign * 4),
        allOf(
          contains('_withinScale(canvas, 3)'),
          contains('final from = _trimSample(_angles0_0,'),
          contains('canvas.drawArc(_circle0_0, from, to - from, false, ink)'),
          contains('_trimPath(_trimSourcePath0_0'),
        ),
      );
    });
  }

  for (final (caseName, code) in [
    ('a straight line', _curve(bend: 0)),
    ('a noncircular curve', _curve(bend: 42)),
    ('a changing direction', _curve(inflection: true)),
    ('a wraparound offset', _curve(offset: 90)),
    ('square stroke ends', _curve(cap: 3)),
    ('a closed contour', _curve(closed: true)),
  ]) {
    test('with $caseName the trim retains its original geometry', () {
      expect(code, allOf(contains('_trimPath(_trimSourcePath0_0'), isNot(contains('canvas.drawArc('))));
    });
  }
}

String _curve({
  bool collapsed = false,
  bool trim = true,
  double bend = 4,
  bool inflection = false,
  double offset = 0,
  int cap = 2,
  bool closed = false,
}) {
  final group = LottieGroup(
    name: 'Trail',
    items: [
      LottiePath(
        closed: closed,
        vertices: const [
          [0, 0],
          [60, 0],
        ],
        inTangents: [
          [0, 0],
          if (collapsed) [0, 0] else [-20, if (inflection) -bend else bend],
        ],
        outTangents: [
          if (collapsed) [0, 0] else [20, bend],
          [0, 0],
        ],
      ),
      LottieStroke(colorR: 1, colorG: 1, colorB: 1, colorA: 1, opacity: 100, width: 4, lineCap: cap),
      if (trim)
        LottieTrimPath(
          start: const LottieAnimatedScalar(animated: false),
          end: const LottieAnimatedScalar(
            animated: true,
            keyframes: [
              LottieScalarKeyframe(time: 0, start: 100),
              LottieScalarKeyframe(time: 60, start: 0),
            ],
          ),
          offset: LottieAnimatedScalar(animated: false, staticValue: offset),
          mode: LottieTrimPathMode.parallel,
        ),
    ],
  );
  final input = LottieAnimation(
    width: 80,
    height: 80,
    frameRate: 60,
    inPoint: 0,
    outPoint: 60,
    name: 'Wind',
    layers: [
      LottieLayer(name: 'Wind', shapeGroups: [group]),
    ],
  );
  return GeneratorFixture.build(input, 'wind.json').generateWidgetClass();
}
