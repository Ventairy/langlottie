import 'package:langlottie/src/models/lottie_animation.dart';
import 'package:langlottie/src/models/lottie_composition.dart';
import 'package:langlottie/src/models/lottie_fill_palette.dart';
import 'package:langlottie/src/models/lottie_keyframe.dart';
import 'package:langlottie/src/models/lottie_layer.dart';
import 'package:langlottie/src/models/lottie_shape.dart';
import 'package:test/test.dart';

import '../generator_fixture.dart';

void main() {
  test('a chain of moving parents translates a fixed drawing in one step', () {
    final shape = _moving();
    final code = _scene([
      LottieLayer(
        name: 'Child',
        parentIndex: 2,
        positionX: const LottieAnimatedScalar(animated: false, staticValue: 12),
        shapeGroups: shape.shapeGroups,
        outPoint: 60,
      ),
      const LottieLayer(
        name: 'Parent',
        layerIndex: 2,
        parentIndex: 3,
        positionY: _turn,
        shapeGroups: [],
        outPoint: 60,
      ),
      const LottieLayer(
        name: 'Root',
        layerIndex: 3,
        positionX: _turn,
        anchorY: 4,
        shapeGroups: [],
        outPoint: 60,
      ),
    ]);
    expect(
      code,
      allOf(
        contains('canvas.translate(_keyframes2PositionX(frame) + 12, -4 + _keyframes1PositionY(frame));'),
        contains('final samples = (scale * 2.6).ceil().clamp(1, 36) / 2;'),
        contains('enabled: cache && scale <= samples * .8'),
        contains('if (_fits(canvas, _tile0))'),
        contains('canvas.drawPath(__path0_0_0, fillPaint0_0);'),
      ),
    );
  });

  test('a moving composition reuses its fixed layer only at full incoming opacity', () {
    const instance = LottieLayer(
      name: 'Instance',
      referenceId: 'art',
      positionX: _turn,
      shapeGroups: [],
      outPoint: 60,
    );
    final code = _scene(
      [instance, instance],
      compositions: {
        'art': LottieComposition(id: 'art', width: 14, height: 12, layers: [_fixed('Dots')]),
      },
    );
    expect(
      code,
      allOf([
        contains('if (inheritedOpacity == 1 && _drawFixedLayer('),
        contains('_paintLayer2(canvas, frame, inheritedOpacity);'),
        contains('_resolution2 = _layerResolution(14, 12, 1.0, text: false)'),
        contains('_visible[id] ?? _previous.remove(id)'),
        contains('_releaseHiddenLayers();'),
        contains('void disposeResources()'),
        contains('_painter?.disposeResources();'),
        isNot(contains('_tile0')),
      ]),
    );
  });

  test('a mixed stack records its fixed layer and still evaluates its moving neighbor', () {
    final code = _scene(
      [const LottieLayer(name: 'Slide', referenceId: 'art', positionX: _turn, shapeGroups: [], outPoint: 60)],
      compositions: {
        'art': LottieComposition(
          id: 'art',
          width: 14,
          height: 12,
          layers: [
            _fixed('Spinning', rotation: _turn),
            _fixed('Background'),
          ],
        ),
      },
    );
    expect(
      code,
      allOf([
        contains('void _record2('),
        contains('_keyframes1Rotation(frame)'),
        isNot(contains('void _record1(')),
        isNot(contains('void _composition1(')),
      ]),
    );
  });

  test('scrolling text cards skip offscreen work and retain type at the higher sampling density', () {
    expect(
      GeneratorFixture.jobCards.generateWidgetClass(),
      allOf([
        contains('canvas.getLocalClipBounds().overlaps('),
        contains('_layerResolution(291, 353, 1.0, text: true)'),
        contains('scale * (text ? 1.4 : 1.25)'),
        contains('layer.release();'),
      ]),
    );
  });

  test('moving content, partial lifetimes and different placement bounds stay vector', () {
    for (final (layer, width) in [
      (_fixed('Change', rotation: _turn), 14),
      (_fixed('Short', end: 39), 14),
      (_fixed('Cropped'), 10),
    ]) {
      final code = _scene(
        [
          LottieLayer(
            name: 'Instance',
            referenceId: 'art',
            positionX: _turn,
            width: width,
            shapeGroups: const [],
            outPoint: 60,
          ),
        ],
        compositions: {
          'art': LottieComposition(id: 'art', width: 14, height: 12, layers: [layer]),
        },
      );
      expect(code, isNot(contains('_drawFixedLayer')));
      expect(code, contains('canvas.drawOval('));
    }
  });

  test('a nested drawing reserves the largest scale across all its placements', () {
    LottieLayer instance(double percent) {
      final scale = LottieAnimatedScalar(animated: false, staticValue: percent);
      return LottieLayer(
        name: 'Instance',
        referenceId: 'art',
        shapeGroups: const [],
        scaleX: scale,
        scaleY: scale,
        outPoint: 60,
      );
    }

    for (final scales in [
      [12.5, 25.0],
      [25.0, 12.5],
    ]) {
      final code = _scene(
        scales.map(instance).toList(),
        compositions: {
          'art': LottieComposition(id: 'art', layers: [_moving()]),
        },
      );
      expect(
        code,
        allOf(
          contains('.width * samples * 0.25'),
          contains('if (_fits(canvas, _tile0, 0.25))'),
          contains('canvas.scale(_samples * 0.25);'),
          contains('FilterQuality.low'),
          isNot(contains('FilterQuality.medium')),
        ),
      );
    }
  });

  test('a changing solid paint colors a shared silhouette once per draw', () {
    const palette = LottieFillPalette(
      poses: [
        (start: [0xffff0000], end: [0xff0000ff]),
        (start: [0xff0000ff], end: <int>[]),
      ],
      timing: LottieAnimatedScalar(
        animated: true,
        keyframes: [
          LottieScalarKeyframe(time: 0, start: 0),
          LottieScalarKeyframe(time: 60, start: 1),
        ],
      ),
      stops: [0],
    );
    const tint = LottieFill(colorR: 1, colorG: 0, colorB: 0, colorA: 1, opacity: 50, palette: palette);
    final code = _scene([_moving(fill: tint)]);
    expect(
      code,
      allOf(
        contains("artwork: (_Scene, 'tile0', samples)"),
        contains('if (_tile0Tint != fillPaint0_0.color)'),
        contains('ColorFilter.mode(fillPaint0_0.color, BlendMode.srcIn)'),
        contains('canvas.drawPath(__path0_0_0, Paint());'),
        contains('_tile0Paint..filterQuality = FilterQuality.low'),
      ),
    );
  });

  test('fixed groups can share a recording without flattening their moving neighbors', () {
    const moving = LottieGroup(
      name: 'Spinning',
      items: [
        _dot,
        _ink,
        LottieGroupTransform(animatedRotation: _turn),
      ],
    );
    final dots = _fixed('Dots').shapeGroups;
    String grouped(List<LottieGroup> groups) => _scene([
      LottieLayer(name: 'Group', shapeGroups: groups, outPoint: 60),
    ]);
    expect(grouped([moving, ...dots, moving]), contains('backdrop.prepare(canvas, bounds, _drawBackdrop)'));
    expect(grouped([dots.first, moving, ...dots.skip(1)]), isNot(contains('backdrop.prepare(')));
  });

  test('only consecutive fixed bottom layers can share a background image', () {
    final code = _scene([_fixed('Top'), _moving(), _fixed('Back'), _fixed('Base')]);
    expect(
      code,
      stringContainsInOrder([
        'artwork: (_Scene, widget.overrides.',
        'if (!backdrop.drawIfReady(canvas, bounds))',
        '_drawMoving1(canvas, frame, 1);',
        '_drawTop0(canvas, frame, 1);',
        'void _drawBackdrop(Canvas canvas) {',
        '_drawBase3(canvas, 0, 1);',
        '_drawBack2(canvas, 0, 1);',
      ]),
    );
  });

  for (final (condition, layer) in [
    ('appears late', _fixed('Base', start: 1)),
    ('disappears', _fixed('Base', end: 59)),
    ('has a parent', _fixed('Base', parent: 1)),
    ('moves independently', _fixed('Base', rotation: _turn)),
  ]) {
    test('when the lowest layer $condition, keep its live drawing order', () {
      expect(_scene([_moving(), layer]), isNot(contains('void _drawBackdrop(')));
    });
  }

  test('an unchanging composition never incurs a second render target', () {
    expect(_scene([_fixed('Top'), _fixed('Base')]), isNot(contains('_DotdartLottieBackdrop.resolve(')));
  });

  test('a painter measures ancestor zoom on demand and invalidates it between paints', () {
    expect(
      _scene([_moving()]),
      allOf(
        contains('measureZoom: measureZoom,'),
        contains('double get _zoom => _measuredZoom ??= _measureZoom();'),
        contains('_measuredZoom = null;'),
      ),
    );
  });

  test('rotating solid artwork shares matching colors and keeps vectors for zoom and cache pressure', () {
    final code = _scene([_moving()]);
    expect(
      code,
      allOf(
        contains("artwork: (_Scene, 'tile0', samples, widget.overrides.movingColor)"),
        contains('final tint = overrides.movingColor;'),
        contains('_tile0?.release();'),
        contains('oldDelegate._tile0 != _tile0'),
        contains('if (_fits(canvas, _tile0))'),
        contains('canvas.drawImageRect('),
        contains('canvas.drawPath(__path0_0_0, fillPaint0_0);'),
      ),
    );
  });

  test('a rotating rim leaves its stationary holes in one vector mask', () {
    expect(
      _scene([_badge()]),
      allOf(
        contains('Rim.contains(Offset.zero)'),
        contains('Solid || tile == null || !_fits(canvas, tile, 1.0)'),
        contains('canvas.drawPath(_treePaintPath0_0_2(frame), paint)'),
        contains('canvas.drawPath(_treePaintPath0_0_2Mask, paint)'),
        contains('paint.shader = null;'),
        contains('shader.dispose();'),
      ),
    );
  });

  for (final (reason, badge) in [
    ('the fill uses nonzero winding', _badge(rule: 1)),
    ('a control handle crosses the rotating boundary', _badge(handle: 6)),
    ('the rotation uses a different pivot', _badge(anchor: 2)),
  ]) {
    test('keep compound paths when $reason', () {
      final code = _scene([badge]);
      expect(code, contains('canvas.drawPath(_treePaintPath0_0_2(frame),'));
      expect(code, isNot(contains('ImageShader(')));
    });
  }
}

LottieLayer _badge({int rule = 2, double handle = 0, double anchor = 0}) {
  LottiePath contour(List<List<double>> points, {double handle = 0}) {
    final handles = List<List<double>>.filled(points.length, const [0, 0]);
    return LottiePath(
      closed: true,
      vertices: points,
      inTangents: handles,
      outTangents: [...handles]..first = [handle, 0],
    );
  }

  return LottieLayer(
    name: 'Badge',
    inPoint: 0,
    outPoint: 60,
    shapeGroups: const [],
    shapeTree: LottieGroup(
      name: 'Compound',
      items: [
        LottieGroup(
          name: 'Rim',
          items: [
            contour(const [
              [-1, -5],
              [1, -5],
              [5, -1],
              [5, 1],
              [1, 5],
              [-1, 5],
              [-5, 1],
              [-5, -1],
            ]),
            LottieGroupTransform(animatedRotation: _turn, anchorX: anchor),
          ],
        ),
        contour(const [
          [0, -1],
          [1, 0],
          [0, 1],
          [-1, 0],
        ], handle: handle),
        LottieFill(colorR: 1, colorG: 0, colorB: 0, colorA: 1, opacity: 100, fillRule: rule),
      ],
    ),
  );
}

const _turn = LottieAnimatedScalar(
  animated: true,
  keyframes: [
    LottieScalarKeyframe(time: 0, start: 0, end: 90),
    LottieScalarKeyframe(time: 60, start: 90),
  ],
);
const _ink = LottieFill(colorR: 1, colorG: 0, colorB: 0, colorA: 1, opacity: 100);
const _dot = LottieEllipse(positionX: 5, positionY: 5, width: 10, height: 10);

LottieLayer _fixed(String name, {int start = 0, int end = 60, int? parent, LottieAnimatedScalar? rotation}) =>
    LottieLayer(
      name: name,
      inPoint: start,
      outPoint: end,
      parentIndex: parent,
      rotation: rotation,
      shapeGroups: [
        for (var n = 0; n < 4; n++) LottieGroup(name: 'Dot $n', items: const [_dot, _ink]),
      ],
    );

LottieLayer _moving({LottieFill fill = _ink}) {
  final handles = List<List<double>>.filled(8, const [0, 0]);
  final path = LottiePath(
    closed: true,
    vertices: const [
      [4, 2],
      [6, 2],
      [8, 4],
      [8, 6],
      [6, 8],
      [4, 8],
      [2, 6],
      [2, 4],
    ],
    inTangents: handles,
    outTangents: handles,
  );
  return LottieLayer(
    name: 'Moving',
    layerIndex: 1,
    rotation: _turn,
    shapeGroups: [
      LottieGroup(name: 'Shape', items: [path, fill]),
    ],
  );
}

String _scene(List<LottieLayer> layers, {Map<String, LottieComposition> compositions = const {}}) {
  final animation = LottieAnimation(
    width: 40,
    height: 40,
    frameRate: 60,
    inPoint: 0,
    outPoint: 60,
    name: 'Scene',
    layers: layers,
    compositions: compositions,
  );
  return GeneratorFixture.build(animation, 'scene.json').generateWidgetClass();
}
