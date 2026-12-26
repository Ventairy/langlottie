import 'package:langlottie/src/models/lottie_animation.dart';
import 'package:langlottie/src/models/lottie_layer.dart';
import 'package:langlottie/src/models/lottie_shape.dart';
import 'package:langlottie/src/models/lottie_text.dart';
import 'package:test/test.dart';

import '../generator_fixture.dart';

void main() {
  test('when text and color layers are unnamed, it should expose generic parameters in source order', () {
    const unnamedAnimation = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 30,
      inPoint: 0,
      outPoint: 30,
      name: 'Unnamed',
      layers: [
        LottieLayer(
          name: '',
          shapeGroups: [],
          text: LottieText(
            value: 'Default',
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
        LottieLayer(
          name: '',
          shapeGroups: [
            LottieGroup(
              name: '',
              items: [
                LottieRect(positionX: 0, positionY: 0, width: 10, height: 10, cornerRadius: 0),
                LottieFill(colorR: 1, colorG: 0, colorB: 0, colorA: 1, opacity: 100),
              ],
            ),
          ],
        ),
      ],
    );

    final code = GeneratorFixture.build(unnamedAnimation, 'assets/lotties/unnamed.json').generateWidgetClass();

    expect(
      code,
      allOf(contains('final String? text1;'), contains('final Color? color1;'), contains('final Color? color2;')),
    );
  });

  test('when Lottie values are customizable, it should expose one generated overrides parameter', () {
    final params = GeneratorFixture.jobCards.params;

    expect(
      params.map((param) => param.name),
      allOf(contains('overrides'), isNot(contains('jobTitleText')), isNot(contains('payTextColor'))),
    );
  });

  test('when naming text overrides, it should append Text once and keep colors inside the overrides class', () {
    const namedTextAnimation = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 30,
      inPoint: 0,
      outPoint: 30,
      name: 'Named text',
      layers: [
        LottieLayer(
          name: 'Pay',
          shapeGroups: [],
          text: LottieText(
            value: '100',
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
        LottieLayer(
          name: 'Summary Text',
          shapeGroups: [],
          text: LottieText(
            value: 'Summary',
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

    final code = GeneratorFixture.build(namedTextAnimation, 'assets/lotties/named_text.json').generateWidgetClass();

    expect(
      code,
      allOf([
        contains('final class NamedTextOverrides'),
        contains('final String? payText;'),
        contains('final String? summaryText;'),
        contains('final Color? payTextColor;'),
        contains('final Color? summaryTextColor;'),
        isNot(contains('summaryTextText')),
      ]),
    );
  });

  test('when named text layers are unique, it should expose a separate text and color override for each layer', () {
    final code = GeneratorFixture.jobCards.generateWidgetClass();

    expect(
      code,
      allOf([
        contains('final String? jobCard01TextPostedTimeText;'),
        contains('final String? jobCard01TextJobTitleText;'),
        contains('final String? jobCard01TextPayText;'),
        contains('final String? jobCard01TextDescriptionText;'),
        contains('final String? jobCard02TextPostedTimeText;'),
        contains('final String? jobCard02TextJobTitleText;'),
        contains('final String? jobCard02TextPayText;'),
        contains('final String? jobCard02TextDescriptionText;'),
        contains('final String? jobCard06TextPostedTimeText;'),
        contains('final String? jobCard06TextJobTitleText;'),
        contains('final String? jobCard06TextPayText;'),
        contains('final String? jobCard06TextDescriptionText;'),
        contains('final Color? jobCard01TextPostedTimeTextColor;'),
        contains('final Color? jobCard01TextJobTitleTextColor;'),
        contains('final Color? jobCard01TextPayTextColor;'),
        contains('final Color? jobCard01TextDescriptionTextColor;'),
        contains('final Color? jobCard02TextPostedTimeTextColor;'),
        contains('final Color? jobCard02TextJobTitleTextColor;'),
        contains('final Color? jobCard02TextPayTextColor;'),
        contains('final Color? jobCard02TextDescriptionTextColor;'),
        contains('final Color? jobCard06TextPostedTimeTextColor;'),
        contains('final Color? jobCard06TextJobTitleTextColor;'),
        contains('final Color? jobCard06TextPayTextColor;'),
        contains('final Color? jobCard06TextDescriptionTextColor;'),
      ]),
    );
  });

  test('when getting params, it should include standard constructor parameters', () {
    final params = GeneratorFixture.sample().params;

    expect(params.any((p) => p.name == 'key' && p.type == 'Key?'), isTrue);
  });

  test('when getting params, it should include width and height', () {
    final params = GeneratorFixture.sample().params;

    expect(params.any((p) => p.name == 'width' && p.type == 'double?'), isTrue);
    expect(params.any((p) => p.name == 'height' && p.type == 'double?'), isTrue);
  });

  test('when getting params, it should include progress', () {
    final params = GeneratorFixture.sample().params;

    expect(params.any((p) => p.name == 'progress' && p.type == 'Animation<double>?'), isTrue);
  });

  test('when getting params, it should include delay and duration timing controls', () {
    final params = GeneratorFixture.sample().params;
    final delay = params.firstWhere((candidate) => candidate.name == 'delay');
    final duration = params.firstWhere((candidate) => candidate.name == 'duration');

    expect(
      (delay.type, delay.defaultValue, duration.type, duration.defaultValue),
      ('Duration', 'Duration.zero', 'Duration?', null),
    );
  });

  test('when getting params, it should include playback with a one-time default', () {
    final params = GeneratorFixture.sample().params;
    final playback = params.firstWhere((candidate) => candidate.name == 'playback');

    expect(
      (playback.type, playback.defaultValue),
      ('LottiePlayback', 'LottiePlayback.once'),
    );
  });

  test('when getting params, it should include respectDisableAnimations with default true', () {
    final params = GeneratorFixture.sample().params;

    final param = params.firstWhere((p) => p.name == 'respectDisableAnimations');
    expect(param.type, 'bool');
    expect(param.defaultValue, 'true');
  });

  test('when getting params, it should include maintainAspectRatio with default true', () {
    final params = GeneratorFixture.sample().params;

    final param = params.firstWhere((p) => p.name == 'maintainAspectRatio');
    expect(param.type, 'bool');
    expect(param.defaultValue, 'true');
  });

  test('when getting params, it should include clip with default true', () {
    final params = GeneratorFixture.sample().params;

    final param = params.firstWhere((candidate) => candidate.name == 'clip');
    expect((param.type, param.defaultValue), ('bool', 'true'));
  });

  test('when getting params, it should include one overrides object for customizable colors', () {
    final params = GeneratorFixture.sample().params;

    expect(params.any((p) => p.name == 'overrides' && p.type == 'TestOverrides'), isTrue);
  });

  test('when extracting colors from the animation, it should produce correct color entries', () {
    final code = GeneratorFixture.sample().generateWidgetClass();

    expect(RegExp(r'final Color\? layer1Color\d;').allMatches(code).length, 2);
  });

  test('when two shapes use the same color, it should not duplicate the color parameter', () {
    const dedupAnimation = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 60,
      inPoint: 0,
      outPoint: 60,
      name: 'Dedup',
      layers: [
        LottieLayer(
          name: 'Layer',
          shapeGroups: [
            LottieGroup(
              name: 'Group',
              items: [
                LottieRect(positionX: 0, positionY: 0, width: 50, height: 50, cornerRadius: 0),
                LottieFill(colorR: 1, colorG: 0, colorB: 0, colorA: 1, opacity: 100),
                LottieStroke(colorR: 1, colorG: 0, colorB: 0, colorA: 1, opacity: 100, width: 2),
                LottieGroupTransform(opacity: 100),
              ],
            ),
          ],
          opacity: LottieAnimatedScalar(animated: false, staticValue: 100),
        ),
      ],
    );
    final generator = GeneratorFixture.build(dedupAnimation, 'assets/lottie/dedup.json');
    final code = generator.generateWidgetClass();

    expect(code, allOf(isNot(contains('layerColor2')), contains('layerColor')));
  });
}
