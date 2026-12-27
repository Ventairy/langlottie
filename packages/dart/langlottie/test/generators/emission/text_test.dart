import 'dart:io';

import 'package:langlottie/src/models/lottie_animation.dart';
import 'package:langlottie/src/models/lottie_layer.dart';
import 'package:langlottie/src/models/lottie_text.dart';
import 'package:langlottie/src/parsers/lottie_parser.dart';
import 'package:test/test.dart';

import '../generator_fixture.dart';

void main() {
  test('when Lottie text contains source-breaking characters, it should emit safe generated Dart', () {
    const unsafeAnimation = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 30,
      inPoint: 0,
      outPoint: 30,
      name: 'Unsafe source',
      layers: [
        LottieLayer(
          name: 'Title\nclass Injected {}',
          shapeGroups: [],
          text: LottieText(
            value: 'Line\u2028break \$value',
            fontFamily: 'Inter',
            fontWeight: 400,
            italic: false,
            fontSize: 12,
            lineHeight: 12,
            tracking: 0,
            justification: 0,
            colorR: 0,
            colorG: 0,
            colorB: 0,
            colorA: 1,
          ),
        ),
      ],
    );

    final code = GeneratorFixture.build(unsafeAnimation, 'assets/lotties/unsafe.json').generateWidgetClass();

    expect(
      code,
      allOf([
        contains('/// Replacement text for the `Title class Injected {}` Lottie layer.'),
        isNot(contains('\nclass Injected {}')),
        contains(r"text: overrides.titleClassInjectedText ?? 'Line\u2028break \$value'"),
      ]),
    );
  });

  test('when generating the job card carousel, it should expose colors named after artwork layers', () {
    final code = GeneratorFixture.jobCards.generateWidgetClass();

    expect(
      code,
      allOf(
        contains('final Color? jobCard01ArtworkColor1;'),
        contains('final Color? jobCard02ArtworkColor1;'),
        contains('final Color? jobCard04ArtworkColor1;'),
      ),
    );
  });

  test('when generating the job card carousel, it should paint reusable compositions and custom text', () {
    final code = GeneratorFixture.jobCards.generateWidgetClass();

    expect(
      code,
      allOf(
        contains('TextPainter _textPainterFor'),
        contains("text: overrides.jobCard01TextJobTitleText ?? 'Garçom'"),
        contains(r"text: overrides.jobCard01TextPayText ?? r'R$100/dia'"),
        contains('canvas.clipPath(__maskPath'),
        contains('if (!canvas.getLocalClipBounds().overlaps(const Rect.fromLTWH(0, 0, 291, 353))) {'),
        contains('_drawJobCard01TextPostedTime'),
      ),
    );
  });

  test('when animated text opacity changes, it should reuse its laid-out text painter', () {
    final code = GeneratorFixture.jobCards.generateWidgetClass();

    expect(
      code,
      allOf(
        contains('cached.text = _textSpanFor'),
        contains('if (cached != null) {'),
        isNot(contains('cached?.dispose();')),
      ),
    );
  });

  test('when generating unboxed text, it should compute and cache its paint offset with the text layout', () {
    final source = File('test/fixtures/lotties/cataqui_job_cards_carousel.json').readAsStringSync();
    final parsedAnimation = LottieParser.parse(source);

    final code = GeneratorFixture.build(parsedAnimation, 'assets/lotties/job_cards.json').generateWidgetClass();

    expect(
      code,
      allOf(
        contains(
          '_textPainter18Offset = Offset(0, -painter.computeDistanceToActualBaseline(TextBaseline.alphabetic));',
        ),
        contains('textPainter.paint(canvas, _textPainter18Offset);'),
      ),
    );
  });
}
