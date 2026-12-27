import 'dart:convert';
import 'dart:io';

import 'package:langlottie/langlottie.dart';
import 'package:test/test.dart';

void main() {
  for (final sign in [-1, 1]) {
    test('layered strokes share their quarter turn in direction $sign', () {
      final compiled = _compile(sign: sign);
      expect(compiled.widgetSource, contains('canvas.drawVertices).draw('));
      final code = compiled.toLibrary();
      expect(
        code,
        allOf([
          contains('if (!_bend0_0(canvas, frame,'),
          contains('final t = _trimSample(_leg0_0, end)'),
          contains('half0 < radius || half0 > limit'),
          contains('if (alpha1 > 0) _drawBend('),
          contains('mesh.dispose()'),
          contains('ink[1] = outer;'),
          contains('ink[i + 3] = outer;'),
          contains('metric.extractPath('),
        ]),
      );
      expect(code.contains('canvas.scale(1, -1);'), sign < 0);
    });
  }

  for (final (reason, compiled) in [
    ('noncircular turn', _compile(handle: 1.2)),
    ('nonperpendicular leg', _compile(shift: 1)),
    ('square cap', _compile(cap: 3)),
    ('trim with offset', _compile(offset: 12)),
  ]) {
    test('a $reason keeps the original stroke', () {
      expect(compiled.widgetSource, isNot(contains('canvas.drawVertices')));
      expect(compiled.toLibrary(), contains('canvas.drawPath(trimmedPath0_0, trimStrokePaint0_0'));
    });
  }
}

CompiledLottie _compile({int sign = 1, double handle = 1.105, int shift = 0, int cap = 2, int offset = 0}) {
  final input = jsonDecode(File('test/fixtures/lotties/trim_path.json').readAsStringSync()) as _Object;
  final layer = (input['layers']! as List<Object?>).first! as _Object;
  final group = (layer['shapes']! as List<Object?>).first! as _Object;
  final items = (group['it']! as List<Object?>).cast<_Object>();
  final stroke = items[1];
  (items.first['ks']! as _Object)['k'] = {
    'v': [
      [0, 20],
      [10, 20],
      [12, 20 + sign * 2],
      [12 + shift, 20 + sign * 16],
    ],
    'i': [
      [0, 0],
      [0, 0],
      [0, -sign * handle],
      [0, 0],
    ],
    'o': [
      [0, 0],
      [handle, 0],
      [0, 0],
      [0, 0],
    ],
    'c': false,
  };
  (items[2]['o']! as _Object)['k'] = offset;
  items.insert(2, {
    ...stroke,
    'lc': cap,
    'w': {
      'a': 1,
      'k': [
        {
          't': 0,
          's': [6],
          'e': [8],
        },
        {
          't': 30,
          's': [8],
        },
      ],
    },
  });
  return compileLottie(source: jsonEncode(input), sourcePath: 'turn.json', widgetClassName: 'Turn');
}

typedef _Object = Map<String, Object?>;
