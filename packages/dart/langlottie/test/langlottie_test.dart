import 'dart:io';

import 'package:langlottie/langlottie.dart';
import 'package:test/test.dart';

void main() {
  final input = File('test/fixtures/lotties/pulse.json');
  final source = input.readAsStringSync();

  test('when a public widget is requested, it should emit a standalone Flutter library', () {
    final animation = compileLottie(source: source, sourcePath: input.path, widgetClassName: 'Pulse');

    expect(
      animation.toLibrary(),
      allOf(
        contains("import 'package:flutter/widgets.dart';"),
        contains('enum LottiePlayback'),
        contains('class Pulse extends StatefulWidget'),
        isNot(contains('package:langlottie')),
        isNot(contains('jsonDecode')),
      ),
    );
  });

  test('when an integration requests a private widget, it should expose its constructor metadata', () {
    final animation = compileLottie(source: source, sourcePath: input.path, widgetClassName: '_Pulse');

    expect(
      [animation.widgetClassName, animation.params.map((parameter) => parameter.name), animation.widgetSource],
      [
        '_Pulse',
        containsAll(['key', 'progress', 'playback']),
        isNot(contains('enum LottiePlayback')),
      ],
    );
  });

  test('when a shape group has a multiline name, it should stay inside the generated comment', () {
    final animation = compileLottie(
      source: source.replaceFirst('"shape"', r'"shape\r\npart two"'),
      sourcePath: input.path,
      widgetClassName: 'Pulse',
    );

    expect(animation.widgetSource, contains('// Group: shape part two'));
  });

  test('when a class name contains Dart syntax, it should reject it before generation', () {
    expect(
      () => compileLottie(source: source, sourcePath: input.path, widgetClassName: 'Pulse {}'),
      throwsArgumentError,
    );
  });

  test('when a parent is an image, it should reject the unsupported layer before generating a widget', () {
    const input = '{"fr":60,"op":30,"w":32,"h":32,"layers":[{"ty":2,"ind":1},{"ty":3,"parent":1}]}';

    expect(
      () => compileLottie(source: input, sourcePath: 'parent.json', widgetClassName: 'Child'),
      throwsA(isA<UnsupportedLottieFeature>().having((e) => e.message, 'location', contains(r'$.layers[0].ty'))),
    );
  });

  test('when the input is malformed, it should distinguish a document error from an unsupported feature', () {
    expect(
      () => compileLottie(source: '{', sourcePath: 'broken.json', widgetClassName: 'Broken'),
      throwsA(isA<InvalidLottieException>().having((e) => e.message, 'reason', contains('Invalid JSON'))),
    );
  });

  test('when a layer uses an expression, it should fail compilation with the property location', () {
    const input = '{"fr":60,"op":30,"w":32,"h":32,"layers":[{"ty":4,"ks":{"o":{"k":100,"x":"value * 2"}}}]}';

    expect(
      () => compileLottie(source: input, sourcePath: 'expression.json', widgetClassName: 'Opacity'),
      throwsA(isA<UnsupportedLottieFeature>().having((e) => e.message, 'location', contains(r'$.layers[0].ks.o.x'))),
    );
  });

  test('when a precomposition uses an effect, it should report the nested layer before emitting a widget', () {
    const input = '''
      {
        "fr": 60, "op": 30, "w": 32, "h": 32,
        "assets": [{"id": "badge", "w": 32, "h": 32, "layers": [{"ty": 4, "ef": [{"ty": 29}]}]}],
        "layers": [{"ty": 0, "refId": "badge"}]
      }
    ''';

    expect(
      () => compileLottie(source: input, sourcePath: 'badge.json', widgetClassName: 'Badge'),
      throwsA(
        isA<UnsupportedLottieFeature>().having(
          (e) => e.message,
          'location',
          contains(r'$.assets["badge"].layers[0].ef'),
        ),
      ),
    );
  });
}
