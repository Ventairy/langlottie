import 'dart:io';

import 'package:langlottie/src/generators/lottie_generator.dart';
import 'package:langlottie/src/models/lottie_animation.dart';
import 'package:langlottie/src/models/lottie_layer.dart';
import 'package:langlottie/src/models/lottie_shape.dart';
import 'package:langlottie/src/parsers/lottie_parser.dart';

/// Shared input and class naming for the generated-source tests.
abstract final class GeneratorFixture {
  static LottieGenerator build(LottieAnimation animation, String path) {
    final stem = path.split('/').last.split('.').first;
    final words = stem.split(RegExp('[^a-zA-Z0-9]+')).where((word) => word.isNotEmpty);
    final name = words.map((word) => word[0].toUpperCase() + word.substring(1).toLowerCase()).join();
    return LottieGenerator(animation, path, widgetClassName: '_$name');
  }

  static LottieGenerator sample() => build(animation, 'assets/lottie/test.json');

  static final LottieGenerator jobCards = build(
    LottieParser.parse(File('test/fixtures/lotties/cataqui_job_cards_carousel.json').readAsStringSync()),
    'assets/lotties/job_cards.json',
  );

  static const animation = LottieAnimation(
    width: 200,
    height: 200,
    frameRate: 60,
    inPoint: 0,
    outPoint: 60,
    name: 'Test',
    layers: [
      LottieLayer(
        name: 'Layer 1',
        shapeGroups: [
          LottieGroup(
            name: 'Group 1',
            items: [
              LottieRect(positionX: 0, positionY: 0, width: 100, height: 50, cornerRadius: 10, direction: 1),
              LottieFill(colorR: 1, colorG: 0, colorB: 0, colorA: 1, opacity: 100, fillRule: 1),
              LottieStroke(colorR: 0, colorG: 0, colorB: 1, colorA: 1, opacity: 100, width: 2, lineCap: 2, lineJoin: 2),
              LottieGroupTransform(
                positionX: 0,
                positionY: 0,
                anchorX: 0,
                anchorY: 0,
                scaleX: 100,
                scaleY: 100,
                rotation: 0,
                opacity: 100,
              ),
            ],
          ),
        ],
        opacity: LottieAnimatedScalar(animated: false, staticValue: 100),
        rotation: LottieAnimatedScalar(animated: false, staticValue: 0),
        positionX: LottieAnimatedScalar(animated: false, staticValue: 100),
        positionY: LottieAnimatedScalar(animated: false, staticValue: 100),
        anchorX: 0,
        anchorY: 0,
        scaleX: LottieAnimatedScalar(animated: false, staticValue: 100),
        scaleY: LottieAnimatedScalar(animated: false, staticValue: 100),
        inPoint: 0,
        outPoint: 60,
      ),
    ],
  );
}
