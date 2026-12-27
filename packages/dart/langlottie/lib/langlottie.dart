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
  CompiledLottie._(this._generator);

  final LottieGenerator _generator;

  /// Dart declarations for the widget, painter and its private helpers.
  String get widgetSource => _generator.generateWidgetClass();

  /// The exact class name used in [widgetSource].
  String get widgetClassName => _generator.widgetClassName;

  /// Constructor metadata for integrations generating their own accessors.
  List<WidgetParameter> get params => _generator.params;

  /// Whether the containing library needs dart:ui's Gradient.
  bool get requiresGradient => _generator.requiresGradient;

  /// Whether the generated painter uses the shared backdrop cache.
  bool get requiresLottieBackdrop => _generator.requiresLottieBackdrop;

  /// Whether the containing library needs dart:ui's ImageFilter.
  bool get requiresImageFilter => _generator.requiresImageFilter;

  /// Whether the containing library needs dart:ui's PathMetric.
  bool get requiresPathMetrics => _generator.requiresPathMetrics;

  /// Whether the containing library needs dart:typed_data.
  bool get requiresTypedData => _generator.requiresTypedData;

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
