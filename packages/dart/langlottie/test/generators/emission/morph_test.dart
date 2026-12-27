import 'dart:convert';

import 'package:langlottie/langlottie.dart';
import 'package:test/test.dart';

void main() {
  for (final clockwise in [true, false]) {
    test('a closed shape in winding order $clockwise can reuse a fan between poses', () {
      final result = _compile(reverse: clockwise);
      expect(result.requiresTypedData, isTrue);
      expect(result.requiresImageFilter, isTrue);
      expect(result.widgetSource, contains('canvas.drawVertices).draw('));
      expect(
        result.toLibrary(),
        allOf([
          isNot(contains('ui.Vertices')),
          isNot(contains('show Vertices;')),
          contains('if (ImageFilter.isShaderFilterSupported) return 0'),
          contains('canvas.drawPath(__path0_0_0(frame)'),
          contains('.raw(VertexMode.triangles,'),
          contains('coverage[i + 1] = edge;'),
          contains('coverage.last = ink;'),
          contains('mesh.dispose()'),
        ]),
      );
    });
  }

  for (final (scenario, result) in [
    ('open contours', _compile(closed: false)),
    (
      'a zero-length edge',
      _compile(
        end: [
          [0, 0],
          [40, 0],
          [40, 0],
          [0, 40],
        ],
      ),
    ),
    (
      'a self-intersection',
      _compile(
        end: [
          [0, 0],
          [40, 40],
          [40, 0],
          [0, 40],
        ],
      ),
    ),
    (
      'a pose that collapses between keyframes',
      _compile(
        end: [
          [40, 40],
          [0, 40],
          [0, 0],
          [40, 0],
        ],
      ),
    ),
    ('easing that can overshoot', _compile(overshoot: true)),
    ('an unchanging contour', _compile(end: _square)),
  ]) {
    test('$scenario keeps the vector path without importing vertex resources', () {
      expect(result.widgetSource, isNot(contains('canvas.drawVertices')));
      expect(result.toLibrary(), allOf(contains('canvas.drawPath('), isNot(contains('Vertices'))));
    });
  }
}

const _square = [
  [0, 0],
  [40, 0],
  [40, 40],
  [0, 40],
];

CompiledLottie _compile({
  bool reverse = false,
  bool closed = true,
  bool overshoot = false,
  List<List<int>> end = const [
    [1, 1],
    [39, 0],
    [40, 38],
    [2, 40],
  ],
}) {
  const handles = [
    [0, 0],
    [0, 0],
    [0, 0],
    [0, 0],
  ];
  Map<String, Object> pose(List<List<int>> points) => {
    'v': reverse ? points.reversed.toList() : points,
    'i': handles,
    'o': handles,
    'c': closed,
  };
  return compileLottie(
    widgetClassName: 'Shape',
    sourcePath: 'shape.json',
    source: jsonEncode({
      'v': '5.5.2',
      'fr': 60,
      'ip': 0,
      'op': 60,
      'w': 40,
      'h': 40,
      'layers': [
        {
          'ty': 4,
          'ip': 0,
          'op': 60,
          'shapes': [
            {
              'ty': 'sh',
              'ks': {
                'a': 1,
                'k': [
                  {
                    't': 0,
                    's': [pose(_square)],
                    'o': {'x': 0.25, 'y': overshoot ? -1 : 0},
                    'i': {'x': 0.75, 'y': 1},
                  },
                  {
                    't': 40,
                    's': [pose(end)],
                  },
                ],
              },
            },
            {
              'ty': 'fl',
              'c': {
                'k': [1, 0, 0, 1],
              },
            },
          ],
        },
      ],
    }),
  );
}
