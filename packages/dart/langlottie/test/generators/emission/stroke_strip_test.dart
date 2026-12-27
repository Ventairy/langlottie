import 'dart:io';

import 'package:langlottie/langlottie.dart';
import 'package:test/test.dart';

void main() {
  test('a smooth round stroke updates the tip and reuses the finished prefix', () {
    final compiled = _compile();
    expect(compiled.widgetSource, isNot(contains('ui.Vertices')));
    expect(compiled.widgetSource, contains('canvas.drawVertices).draw('));
    expect(
      compiled.toLibrary(),
      allOf([
        contains('if (color.a != 1'),
        contains('if (ImageFilter.isShaderFilterSupported) return 0'),
        contains('if (_tip0_0 != low)'),
        contains('_restore0_0(_tip0_0)'),
        contains('VertexMode.triangleStrip'),
        contains('int _transparentEdge(int ink) => ink & 0x00ffffff;'),
        contains('colors[i] = edgeInk;'),
        contains('colors[i + 3] = edgeInk;'),
        contains('mesh.dispose()'),
        contains('canvas.drawCircle(Offset(x, y)'),
        contains('_trimPath(_trimSourcePath0_0'),
      ]),
    );
  });

  for (final (scenario, compiled) in [
    ('a corner', _compile(corner: true)),
    ('a wraparound offset', _compile(offset: 20)),
    ('a butt cap', _compile(cap: 1)),
    ('a nonzero start', _compile(start: 10)),
    ('a sharp join', _compile(join: 1)),
  ]) {
    test('$scenario keeps the original path', () {
      expect(compiled.widgetSource, isNot(contains('canvas.drawVertices')));
      expect(compiled.toLibrary(), contains('metric.extractPath('));
    });
  }
}

CompiledLottie _compile({bool corner = false, int offset = 0, int start = 0, int cap = 2, int join = 2}) {
  final source = File('test/fixtures/lotties/trim_path.json')
      .readAsStringSync()
      .replaceFirst('[[10, 20], [90, 20]]', '[[10,20],[35,15],[65,25],[90,20]]')
      .replaceFirst('[[0, 0], [0, 0]]', '[[0,0],[-8,0],[-8,0],[-8,0]]')
      .replaceFirst('[[0, 0], [0, 0]]', '[[8,0],[8,${corner ? 20 : 0}],[8,0],[0,0]]')
      .replaceFirst('"s": { "a": 0, "k": 0 }', '"s": {"k":$start}')
      .replaceFirst('"o": { "a": 0, "k": 0 }', '"o": {"k":$offset}')
      .replaceFirst('"lc": 2', '"lc": $cap')
      .replaceFirst('"lj": 2', '"lj": $join');
  return compileLottie(source: source, sourcePath: 'curve.json', widgetClassName: 'Curve');
}
