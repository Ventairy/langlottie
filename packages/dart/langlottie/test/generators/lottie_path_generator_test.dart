import 'dart:io';

import 'package:langlottie/src/generators/lottie_path_generator.dart';
import 'package:langlottie/src/models/lottie_shape.dart';
import 'package:langlottie/src/parsers/lottie_parser.dart';
import 'package:test/test.dart';

void main() {
  String generatePath(String fixture, {bool straightStroke = false, bool trackRevision = false}) {
    final source = File('test/fixtures/consumer/$fixture.json').readAsStringSync();
    final layer = LottieParser.parse(source).layers.first;
    final output = StringBuffer();
    const LottiePathGenerator().write(
      output,
      name: '_outline',
      path: layer.shapeGroups.single.items.whereType<LottiePath>().first,
      easing: (_) => 'progress',
      straightStroke: straightStroke,
      trackRevision: trackRevision,
    );
    return output.toString();
  }

  test('when a stroke has only straight sides, it should interpolate the endpoints directly', () {
    expect(
      generatePath('moving_stroke', straightStroke: true),
      allOf(contains('..lineTo(30 + 20 * t, 20 + 20 * t)'), isNot(contains('..cubicTo('))),
    );
  });

  test('when a closed path moves, it should interpolate absolute control points and close the contour', () {
    expect(
      generatePath('path_morph'),
      stringContainsInOrder([
        '..moveTo(10 + 40 * t, 10)',
        '..cubicTo(15 + 40 * t, 20 * t, 25 + 40 * t, 20 * t, 30 + 40 * t, 10)',
        '..close()',
      ]),
    );
  });

  test('when a path is open, it should omit the closing segment', () {
    final source = generatePath('path_morph_open');

    expect(source, allOf(isNot(contains('..close()')), isNot(contains('..cubicTo(10 + 40 * t, 30,'))));
  });

  test('when tracking a held pose, it should only increment the revision after the cache check', () {
    expect(
      generatePath('path_morph_hold', trackRevision: true),
      stringContainsInOrder([
        'int _outlineRevision = 0;',
        'if (frame < 30) {',
        'const t = 0.0;',
        'if (_outlineSegment == 0 && _outlineT == t) {',
        'return _outlineValue;',
        '}',
        '_outlineRevision++;',
        '..moveTo(10, 10)',
      ]),
    );
  });

  test('when emitting an animated path, it should specialize coordinates and reuse instance storage', () {
    expect(
      generatePath('path_morph'),
      allOf([
        contains('final Path _outlineValue = Path();'),
        contains('if (frame == _outlineFrame) return _outlineValue;'),
        contains('_outlineSegment == 0 && _outlineT == t'),
        contains('..reset()'),
        isNot(contains('..lineTo(')),
        isNot(contains('List<')),
        isNot(contains('Offset(')),
        isNot(contains('static final Path')),
      ]),
    );
  });
}
