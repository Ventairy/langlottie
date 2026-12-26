import 'dart:io';

import 'package:langlottie/src/parsers/lottie_parser.dart';
import 'package:test/test.dart';

import 'generator_fixture.dart';

void main() {
  test('when an integration receives constructor metadata, it should be read-only', () {
    final generator = GeneratorFixture.sample();

    expect(generator.params.clear, throwsUnsupportedError);
  });

  test('when generating twice, it should preserve the same source and constructor names', () {
    final generator = GeneratorFixture.sample();
    final source = generator.generateWidgetClass();

    expect(
      generator.generateWidgetClass(),
      allOf([
        equals(source),
        for (final parameter in generator.params) contains('    ${parameter.constructorInitializer},'),
      ]),
    );
  });

  test('when import flags are queried first, they should match the generated painter', () {
    final asset = File('test/fixtures/lotties/dashed_line.json');
    final generator = GeneratorFixture.build(LottieParser.parse(asset.readAsStringSync()), asset.path);
    final flags = (generator.requiresImageFilter, generator.requiresPathMetrics, generator.requiresTypedData);
    final source = generator.generateWidgetClass();

    expect(
      flags,
      (source.contains('ImageFilter.'), source.contains('PathMetric'), source.contains('Float64List.')),
    );
  });
}
