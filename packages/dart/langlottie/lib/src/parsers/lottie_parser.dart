import 'dart:convert';

import '../core.dart';
import '../models/lottie_animation.dart';
import '../models/lottie_composition.dart';
import '../models/lottie_fill_palette.dart';
import '../models/lottie_keyframe.dart';
import '../models/lottie_layer.dart';
import '../models/lottie_path_keyframe.dart';
import '../models/lottie_shape.dart';
import '../models/lottie_text.dart';
import 'invalid_lottie_exception.dart';

part 'lottie_fields.dart';
part 'lottie_gradient_stops.dart';
part 'lottie_paint_parser.dart';
part 'lottie_path_parser.dart';
part 'lottie_properties.dart';
part 'lottie_shape_parser.dart';
part 'lottie_text_parser.dart';

/// Translates the validated compiler output into Flutter drawing models.
/// The Rust core owns feature checks, source diagnostics and graph resolution.
abstract final class LottieParser {
  static LottieAnimation parse(String source) {
    final root = jsonDecode(NativeCompiler.instance.compile(source)) as _Json;
    final inPoint = root.number('ip').toInt();
    final outPoint = root.number('op').toInt();
    // Flutter emits integer frame bounds even when the source uses fractions.
    if (outPoint <= inPoint) {
      throw InvalidLottieException('Expected Lottie "op" ($outPoint) to be greater than "ip" ($inPoint).');
    }

    final text = _LottieTextParser(root.object('fonts'));
    List<LottieLayer> layers(_Json composition) => List.unmodifiable([
      for (final layer in composition.objects('layers')) _layer(layer, text),
    ]);

    final compositions = <String, LottieComposition>{};
    for (final asset in root.objects('assets')) {
      final id = asset['id']! as String;
      compositions[id] = LottieComposition(
        id: id,
        width: (asset['w'] as num?)?.toInt(),
        height: (asset['h'] as num?)?.toInt(),
        layers: layers(asset),
      );
    }
    return LottieAnimation(
      width: root.number('w').toInt(),
      height: root.number('h').toInt(),
      frameRate: root.number('fr').toDouble(),
      inPoint: inPoint,
      outPoint: outPoint,
      name: root['nm'] as String? ?? '',
      layers: layers(root),
      compositions: Map.unmodifiable(compositions),
    );
  }

  static LottieLayer _layer(_Json layer, _LottieTextParser text) {
    final type = layer['ty'];
    final transform = layer.object('ks') ?? const <String, Object?>{};
    final position = transform.object('p');
    final anchor = transform.object('a');
    final scale = transform.object('s');
    final rotation = transform.object('r');
    final shapes = type == 4 ? layer.objects('shapes') : const <_Json>[];
    final tree = shapes.isEmpty ? null : _LottieShapeParser.group(shapes);

    return LottieLayer(
      name: layer['nm'] as String? ?? '',
      shapeGroups: tree?.flatten() ?? const [],
      shapeTree: tree,
      layerIndex: (layer['ind'] as num?)?.toInt(),
      parentIndex: (layer['parent'] as num?)?.toInt(),
      referenceId: type == 0 ? layer['refId']! as String : null,
      width: type == 0 ? (layer['w'] as num?)?.toInt() : null,
      height: type == 0 ? (layer['h'] as num?)?.toInt() : null,
      matte: LottieMatte.fromValue(layer['tt']),
      text: type == 5 ? text.parse(layer.object('t')!) : null,
      masks: List.unmodifiable([
        for (final mask in layer.objects('masksProperties')) _LottiePathParser.parse(mask.object('pt')!),
      ]),
      opacity: _LottieProperties.scalar(transform.object('o'), fallback: 100),
      rotation: rotation == null ? null : _LottieProperties.scalar(rotation),
      positionX: _LottieProperties.position(position, axis: 0),
      positionY: _LottieProperties.position(position, axis: 1),
      anchorX: _LottieProperties.constant(anchor),
      anchorY: _LottieProperties.constant(anchor, axis: 1),
      scaleX: scale == null ? null : _LottieProperties.scalar(scale),
      scaleY: scale == null ? null : _LottieProperties.scalar(scale, axis: 1),
      inPoint: layer.number('ip').toInt(),
      outPoint: layer.number('op').toInt(),
      startTime: layer.number('st').toDouble(),
      stretch: layer.number('sr').toDouble(),
    );
  }
}
