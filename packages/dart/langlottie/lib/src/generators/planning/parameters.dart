part of '../lottie_generator.dart';

/// Derive constructor parameters and stable override names from the same artwork.
extension _WidgetParameters on LottieGenerator {
  static const _fixedParameters = <WidgetParameter>[
    WidgetParameter(name: 'key', type: 'Key?'),
    WidgetParameter(name: 'width', type: 'double?', documentation: 'Width in logical pixels.'),
    WidgetParameter(name: 'height', type: 'double?', documentation: 'Height in logical pixels.'),
    WidgetParameter(
      name: 'maintainAspectRatio',
      type: 'bool',
      defaultValue: 'true',
      documentation:
          'When true (default), keeps the native aspect ratio using the larger '
          'requested value as the reference. When false, both dimensions are applied as-is and '
          'the asset may distort.',
    ),
    WidgetParameter(
      name: 'clip',
      type: 'bool',
      defaultValue: 'true',
      documentation: 'Whether painting is clipped to the Lottie canvas bounds.',
    ),
    WidgetParameter(
      name: 'progress',
      type: 'Animation<double>?',
      documentation: 'Controls playback from 0 to 1. Omit for automatic playback.',
    ),
    WidgetParameter(
      name: 'delay',
      type: 'Duration',
      defaultValue: 'Duration.zero',
      documentation: 'Non-negative time to wait once before automatic playback starts.',
    ),
    WidgetParameter(
      name: 'duration',
      type: 'Duration?',
      documentation: 'Positive total playback time. When null, uses the duration from the Lottie file.',
    ),
    WidgetParameter(
      name: 'playback',
      type: 'LottiePlayback',
      defaultValue: 'LottiePlayback.once',
      documentation: 'Whether automatic playback runs once or loops continuously.',
    ),
    WidgetParameter(
      name: 'respectDisableAnimations',
      type: 'bool',
      defaultValue: 'true',
      documentation: 'Whether reduced-motion settings pause playback.',
    ),
  ];

  List<WidgetParameter> _parameters() => [
    ..._fixedParameters,
    if (_hasOverrides)
      WidgetParameter(
        name: 'overrides',
        type: _overridesClassName,
        defaultValue: 'const $_overridesClassName()',
        documentation: 'Text and color values that replace defaults from the Lottie file.',
      ),
  ];

  _CustomizationPlan _collectCustomizations() {
    final textParams = <_OverrideField>[];
    final colorParams = <_OverrideField>[];
    final textByLayer = <int, _OverrideField>{};
    final colorByShape = <LottieShape, _OverrideField>{};
    final colorByTextLayer = <int, _OverrideField>{};
    final usedNames = {for (final parameter in _fixedParameters) parameter.name, 'overrides'};
    var genericTextIndex = 0;
    var genericColorIndex = 0;

    for (final entry in _renderLayers) {
      if (entry.layer.text == null) continue;
      final named = _textParameterName(entry.layer.name);
      final candidate = named ?? 'text${++genericTextIndex}';
      final param = (
        name: _availableName(candidate, usedNames),
        layerName: entry.layer.name.isEmpty ? 'unnamed text' : entry.layer.name,
      );
      textParams.add(param);
      textByLayer[entry.index] = param;
    }

    for (final entry in _renderLayers) {
      final layer = entry.layer;
      if (layer.text != null) {
        final textParam = textByLayer[entry.index]!;
        final hasNamedLayer = _parameterName(layer.name) != null;
        final candidate = hasNamedLayer ? '${textParam.name}Color' : 'color${++genericColorIndex}';
        final param = (
          name: _availableName(candidate, usedNames),
          layerName: layer.name.isEmpty ? 'unnamed text' : layer.name,
        );
        colorParams.add(param);
        colorByTextLayer[entry.index] = param;
      }

      final coloredShapes = <String, List<LottieShape>>{};
      for (final item in _layerShapes(layer)) {
        final key = switch (item) {
          LottieFill() when item.palette?.geometry != null => null,
          LottieFill() => '${item.colorR},${item.colorG},${item.colorB},${item.colorA}',
          LottieStroke() => '${item.colorR},${item.colorG},${item.colorB},${item.colorA}',
          _ => null,
        };
        if (key != null) coloredShapes.putIfAbsent(key, () => []).add(item);
      }
      final layerName = _parameterName(layer.name);
      for (final (index, shapes) in coloredShapes.values.indexed) {
        final candidate = layerName == null
            ? 'color${++genericColorIndex}'
            : '${layerName}Color${coloredShapes.length == 1 ? '' : index + 1}';
        final param = (
          name: _availableName(candidate, usedNames),
          layerName: layer.name.isEmpty ? 'unnamed shape' : layer.name,
        );
        colorParams.add(param);
        for (final shape in shapes) {
          colorByShape[shape] = param;
        }
      }
    }

    return (
      textParams: textParams,
      colorParams: colorParams,
      textByLayer: textByLayer,
      colorByShape: colorByShape,
      colorByTextLayer: colorByTextLayer,
    );
  }

  String? _parameterName(String layerName) {
    final name = _identifier(layerName);
    if (name.isEmpty || RegExp('^[0-9]').hasMatch(name)) return null;
    if (_dartReservedWords.contains(name)) return null;
    return name;
  }

  String? _textParameterName(String layerName) {
    final name = _parameterName(layerName);
    if (name == null || name.toLowerCase().endsWith('text')) return name;
    return '${name}Text';
  }

  String _availableName(String candidate, Set<String> usedNames) {
    if (usedNames.add(candidate)) return candidate;
    var suffix = 2;
    while (!usedNames.add('$candidate$suffix')) {
      suffix++;
    }
    return '$candidate$suffix';
  }

  String _identifier(String name) {
    final words = name.split(RegExp('[^A-Za-z0-9]+')).where((word) => word.isNotEmpty).toList();
    if (words.isEmpty) return '';
    return words.first.toLowerCase() +
        words.skip(1).map((word) => '${word[0].toUpperCase()}${word.substring(1).toLowerCase()}').join();
  }
}

typedef _OverrideField = ({String name, String layerName});
typedef _CustomizationPlan = ({
  List<_OverrideField> textParams,
  List<_OverrideField> colorParams,
  Map<int, _OverrideField> textByLayer,
  Map<LottieShape, _OverrideField> colorByShape,
  Map<int, _OverrideField> colorByTextLayer,
});
const _dartReservedWords = {
  'abstract',
  'as',
  'assert',
  'async',
  'await',
  'base',
  'break',
  'case',
  'catch',
  'class',
  'const',
  'continue',
  'covariant',
  'default',
  'deferred',
  'do',
  'dynamic',
  'else',
  'enum',
  'export',
  'extends',
  'extension',
  'external',
  'factory',
  'false',
  'final',
  'finally',
  'for',
  'function',
  'get',
  'hide',
  'if',
  'implements',
  'import',
  'in',
  'interface',
  'is',
  'late',
  'library',
  'mixin',
  'new',
  'null',
  'of',
  'on',
  'operator',
  'part',
  'required',
  'rethrow',
  'return',
  'sealed',
  'set',
  'show',
  'static',
  'super',
  'switch',
  'sync',
  'this',
  'throw',
  'true',
  'try',
  'typedef',
  'var',
  'void',
  'when',
  'while',
  'with',
  'yield',
};
