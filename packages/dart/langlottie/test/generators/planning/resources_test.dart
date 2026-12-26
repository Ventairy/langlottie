import 'dart:io';

import 'package:langlottie/src/parsers/lottie_parser.dart';
import 'package:test/test.dart';

import '../generator_fixture.dart';

void main() {
  test('when strokes animate above a fixed paint stack, it should isolate only the fixed paints', () {
    final asset = File('test/fixtures/lotties/stroke_badge.json');
    final animation = LottieParser.parse(asset.readAsStringSync());
    final code = GeneratorFixture.build(animation, asset.path).generateWidgetClass();
    final backdrop = code.split('void _drawBackdrop(');
    expect(
      (
        backdrop.length,
        backdrop.first.contains('canvas.drawRRect('),
        backdrop.first.contains('canvas.drawPath(trimmedPath'),
      ),
      (2, false, true),
    );
  });

  for (final (property, animated) in [
    ('"w": {"k": 4}', '"w": {"a":1,"k":[{"t":0,"s":[4]},{"t":20,"s":[6]}]}'),
    ('"o": {"k": 60}', '"o": {"a":1,"k":[{"t":0,"s":[60]},{"t":20,"s":[0]}]}'),
    ('"p": {"k": [32,32]}', '"p": {"a":1,"k":[{"t":0,"s":[32,32]},{"t":20,"s":[42,32]}]}'),
    ('"s": {"k": [42,42]}', '"s": {"a":1,"k":[{"t":0,"s":[42,42]},{"t":20,"s":[54,54]}]}'),
  ]) {
    test('when a background changes at $property, it should keep the changing group live', () {
      final asset = File('test/fixtures/lotties/stroke_badge.json');
      final json = asset.readAsStringSync().replaceFirst(property, animated);
      final animation = LottieParser.parse(json);
      final code = GeneratorFixture.build(animation, asset.path).generateWidgetClass();
      expect(code, isNot(contains('_drawBackdrop(')));
    });
  }
}
