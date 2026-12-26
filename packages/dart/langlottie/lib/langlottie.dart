/// Build-time compilation of Lottie animations to Flutter source.
library;

import 'src/generators/lottie_generator.dart';
import 'src/generators/lottie_support.dart';
import 'src/generators/widget_parameter.dart';
import 'src/parsers/invalid_lottie_exception.dart';
import 'src/parsers/lottie_parser.dart';
import 'src/parsers/unsupported_lottie_feature.dart';

export 'src/generators/lottie_support.dart';
export 'src/generators/widget_parameter.dart';
export 'src/parsers/invalid_lottie_exception.dart';
export 'src/parsers/unsupported_lottie_feature.dart';

/// Compiles one animation into a widget and the metadata needed to assemble
/// a Flutter library. Pass a private [widgetClassName] for generated accessors.
///
/// Invalid input throws [InvalidLottieException]. Features the Flutter target
/// cannot represent throw [UnsupportedLottieFeature].
CompiledLottie compileLottie({
  required String source,
  required String sourcePath,
  required String widgetClassName,
}) {
  if (!RegExp(r'^_?[A-Z][a-zA-Z0-9_]*$').hasMatch(widgetClassName)) {
    throw ArgumentError.value(widgetClassName, 'widgetClassName', 'Expected a Dart class name such as CoinFlip.');
  }
  final animation = LottieParser.parse(source);
  return CompiledLottie._(LottieGenerator(animation, sourcePath, widgetClassName: widgetClassName));
}

/// Source and requirements for a generated Flutter widget.
final class CompiledLottie {
  CompiledLottie._(LottieGenerator generator)
    : widgetClassName = generator.widgetClassName,
      widgetSource = generator.generateWidgetClass(),
      params = generator.params,
      requiresGradient = generator.requiresGradient,
      requiresLottieBackdrop = generator.requiresLottieBackdrop,
      requiresImageFilter = generator.requiresImageFilter,
      requiresPathMetrics = generator.requiresPathMetrics,
      requiresTypedData = generator.requiresTypedData;

  /// Dart declarations for the widget, painter and its private helpers.
  final String widgetSource;

  /// The exact class name used in [widgetSource].
  final String widgetClassName;

  /// Constructor metadata for integrations generating their own accessors.
  final List<WidgetParameter> params;

  /// Whether the containing library needs dart:ui's Gradient.
  final bool requiresGradient;

  /// Whether the generated painter uses the shared backdrop cache.
  final bool requiresLottieBackdrop;

  /// Whether the containing library needs dart:ui's ImageFilter.
  final bool requiresImageFilter;

  /// Whether the containing library needs dart:ui's PathMetric.
  final bool requiresPathMetrics;

  /// Whether the containing library needs dart:typed_data.
  final bool requiresTypedData;

  /// A self-contained Flutter library, including the playback declarations.
  ///
  /// Integrations assembling several animations into one library should combine
  /// [widgetSource] with one copy of the required [LottieSupport] declarations.
  String toLibrary() {
    final ui = [
      if (requiresGradient) 'Gradient',
      if (requiresLottieBackdrop) ...['Image', 'PictureRecorder'],
    ];
    return [
      '// GENERATED CODE - DO NOT MODIFY BY HAND',
      '',
      "import 'dart:async';",
      "import 'dart:math' as math;",
      if (requiresTypedData) "import 'dart:typed_data';",
      if (requiresImageFilter) "import 'dart:ui' show ImageFilter;",
      if (ui.isNotEmpty) "import 'dart:ui' as ui show ${ui.join(', ')};",
      if (requiresPathMetrics) "import 'dart:ui' show PathMetric;",
      "import 'package:flutter/rendering.dart' show OverflowBoxFit;",
      "import 'package:flutter/widgets.dart';",
      '',
      LottieSupport.playback,
      '',
      LottieSupport.applyOpacityFunction(),
      LottieSupport.lottieAnimationStateMixin(),
      if (requiresLottieBackdrop) LottieSupport.lottieBackdrop(),
      widgetSource,
    ].join('\n');
  }
}
