import 'dart:io';

import 'package:langlottie/src/models/lottie_animation.dart';
import 'package:langlottie/src/models/lottie_composition.dart';
import 'package:langlottie/src/models/lottie_layer.dart';
import 'package:langlottie/src/models/lottie_shape.dart';
import 'package:langlottie/src/models/lottie_text.dart';
import 'package:langlottie/src/parsers/lottie_parser.dart';
import 'package:test/test.dart';

import '../generator_fixture.dart';

void main() {
  test('when an inverted matte only erases, it should omit its unused normal draw method', () {
    final source = File('test/fixtures/lotties/alpha_matte.json').readAsStringSync();
    final code = GeneratorFixture.build(LottieParser.parse(source), 'alpha_matte.json').generateWidgetClass();

    expect(code, allOf(contains('void _erase3('), isNot(contains('void _draw3('))));
  });

  test('when generating nested alpha mattes, it should isolate both mask types within the current clip', () {
    final animation = LottieParser.parse(
      File('test/fixtures/lotties/alpha_matte.json').readAsStringSync(),
    );
    final code = GeneratorFixture.build(animation, 'alpha_matte.json').generateWidgetClass();
    final rootMethod = code.substring(code.indexOf('void _draw0'), code.indexOf('void _drawMask1'));
    final eraseMethod = code.substring(
      code.indexOf('void _erase3'),
      code.indexOf('  @override', code.indexOf('void _erase3')),
    );

    expect(
      (
        RegExp(r'canvas\.saveLayer\(').allMatches(rootMethod).length,
        RegExp(r'getLocalClipBounds\(\)').allMatches(rootMethod).length,
        RegExp(r'canvas\.saveLayer\(').allMatches(eraseMethod).length,
        RegExp(r'getLocalClipBounds\(\)').allMatches(eraseMethod).length,
        rootMethod.contains('_erase3(canvas, frame, 1);'),
        eraseMethod.contains('canvas.saveLayer(matteBounds2, _invertedAlphaPaint);'),
        eraseMethod.contains('canvas.saveLayer(matteBounds2, _alphaPaint);'),
        code.contains('Radius.zero') && !code.contains('Radius.circular(0)'),
      ),
      (1, 1, 2, 1, true, true, true, true),
    );
  });

  test(
    'when an inverted matte has overlapping translucent vector draws, it should retain the exact two-layer path',
    () {
      final animation = LottieParser.parse(
        File(
          'test/fixtures/consumer/inverted_matte_overlap.json',
        ).readAsStringSync(),
      );
      final code = GeneratorFixture.build(animation, 'inverted_matte_overlap.json').generateWidgetClass();
      final guard = code.indexOf('if (frame >= 10 && frame < 20) {');
      final bounds = code.indexOf('final matteBounds1 = canvas.getLocalClipBounds();');

      expect(
        (
          RegExp(r'canvas\.saveLayer\(').allMatches(code).length,
          RegExp(r'getLocalClipBounds\(\)').allMatches(code).length,
          RegExp(r'= _eraseFillPaint\.\.color').allMatches(code).length,
          code.contains('final Paint _eraseFillPaint'),
          code.contains('final Paint _eraseStrokePaint'),
          code.contains('final Paint _invertedAlphaPaint'),
          guard >= 0 && guard < bounds,
          code.contains('} else {\n      _drawBlueTarget1(canvas, frame, 1);'),
        ),
        (2, 1, 0, false, false, true, true, true),
      );
    },
  );

  test('when an inverted source contains a text matte pair, it should fuse only the isolated pair result', () {
    final parsed = LottieParser.parse(
      File('test/fixtures/lotties/alpha_matte.json').readAsStringSync(),
    );
    final inner = parsed.compositions['inner']!;
    final animation = LottieAnimation(
      width: parsed.width,
      height: parsed.height,
      frameRate: parsed.frameRate,
      inPoint: parsed.inPoint,
      outPoint: parsed.outPoint,
      name: parsed.name,
      layers: parsed.layers,
      compositions: {
        ...parsed.compositions,
        'inner': LottieComposition(
          id: inner.id,
          width: inner.width,
          height: inner.height,
          layers: [
            const LottieLayer(
              name: 'Text matte',
              shapeGroups: [],
              text: LottieText(
                value: 'mask',
                fontFamily: 'sans-serif',
                fontWeight: 400,
                italic: false,
                fontSize: 20,
                lineHeight: 24,
                tracking: 0,
                justification: 0,
                colorR: 1,
                colorG: 1,
                colorB: 1,
                colorA: 1,
              ),
              inPoint: 0,
              outPoint: 60,
            ),
            inner.layers[1],
          ],
        ),
      },
    );
    final code = GeneratorFixture.build(animation, 'nested_text_matte.json').generateWidgetClass();
    final rootMethod = code.substring(code.indexOf('void _draw0'), code.indexOf('void _drawTextMatte1'));
    final eraseMethod = code.substring(
      code.indexOf('void _erase3'),
      code.indexOf('  @override', code.indexOf('void _erase3')),
    );

    expect(
      (
        RegExp(r'canvas\.saveLayer\(').allMatches(rootMethod).length,
        RegExp(r'canvas\.saveLayer\(').allMatches(eraseMethod).length,
        rootMethod.contains('_erase3(canvas, frame, 1);'),
        eraseMethod.contains('_drawTextMatte1(canvas, frame, 1);'),
        code.contains('void _eraseTextMatte1'),
      ),
      (1, 2, true, true, false),
    );
  });

  test('when an alpha matte source is vector-only, it should retain the exact two-layer path', () {
    final source = File(
      'test/fixtures/consumer/inverted_matte_overlap.json',
    ).readAsStringSync().replaceFirst('"tt": 2', '"tt": 1');
    final animation = LottieParser.parse(source);
    final code = GeneratorFixture.build(animation, 'alpha_matte_overlap.json').generateWidgetClass();

    expect(
      (
        RegExp(r'canvas\.saveLayer\(').allMatches(code).length,
        RegExp(r'getLocalClipBounds\(\)').allMatches(code).length,
        code.contains('_alphaPaint'),
        code.contains('_eraseFillPaint'),
      ),
      (2, 1, true, false),
    );
  });

  test('when an inverted matte source is statically empty, it should omit compositing at build time', () {
    final source = File(
      'test/fixtures/consumer/inverted_matte_overlap.json',
    ).readAsStringSync().replaceAll('"o": { "k": 50 }', '"o": { "k": 0 }');
    final animation = LottieParser.parse(source);
    final code = GeneratorFixture.build(animation, 'empty_inverted_matte.json').generateWidgetClass();

    expect(
      (
        RegExp(r'canvas\.saveLayer\(').allMatches(code).length,
        code.contains('void _drawOverlappingTranslucentSource0'),
        code.contains('_drawBlueTarget1(canvas, frame, 1);'),
      ),
      (0, false, true),
    );
  });

  test('when an inverted matte source has an empty frame range, it should omit compositing at build time', () {
    final source = File(
      'test/fixtures/consumer/inverted_matte_overlap.json',
    ).readAsStringSync().replaceFirst('"op": 20', '"op": 10');
    final animation = LottieParser.parse(source);
    final code = GeneratorFixture.build(animation, 'empty_range_inverted_matte.json').generateWidgetClass();

    expect(
      (
        RegExp(r'canvas\.saveLayer\(').allMatches(code).length,
        code.contains('void _drawOverlappingTranslucentSource0'),
        code.contains('_drawBlueTarget1(canvas, frame, 1);'),
      ),
      (0, false, true),
    );
  });

  test('when a layer has multiple additive masks, it should combine them before clipping', () {
    const maskedAnimation = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 30,
      inPoint: 0,
      outPoint: 30,
      name: 'Masks',
      layers: [
        LottieLayer(
          name: 'Masked',
          shapeGroups: [
            LottieGroup(
              name: 'Shape',
              items: [
                LottieRect(positionX: 0, positionY: 0, width: 10, height: 10, cornerRadius: 0),
                LottieFill(colorR: 1, colorG: 0, colorB: 0, colorA: 1, opacity: 100),
              ],
            ),
          ],
          masks: [
            LottiePath(
              vertices: [
                [0, 0],
                [10, 0],
                [10, 10],
              ],
              inTangents: [
                [0, 0],
                [0, 0],
                [0, 0],
              ],
              outTangents: [
                [0, 0],
                [0, 0],
                [0, 0],
              ],
              closed: true,
            ),
            LottiePath(
              vertices: [
                [5, 5],
                [15, 5],
                [15, 15],
              ],
              inTangents: [
                [0, 0],
                [0, 0],
                [0, 0],
              ],
              outTangents: [
                [0, 0],
                [0, 0],
                [0, 0],
              ],
              closed: true,
            ),
          ],
        ),
      ],
    );

    final code = GeneratorFixture.build(maskedAnimation, 'assets/lotties/masks.json').generateWidgetClass();

    expect(
      code,
      allOf(
        contains('Path.combine(PathOperation.union'),
        contains('canvas.clipPath(__maskPath0);'),
        isNot(contains('canvas.clipPath(__maskPath0_0);')),
      ),
    );
  });
}
