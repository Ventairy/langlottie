part of '../lottie_generator.dart';

/// Writes exactly one widget. Temporary names and caches are scoped to this
/// pass and discarded once the complete source and required imports are known.
final class _WidgetWriter {
  _WidgetWriter(this.plan);

  final LottieGenerator plan;
  final _source = StringBuffer();
  late final _MattePlan _mattes = plan._planMattes();
  var _usesMatrices = false;

  LottieAnimation get animation => plan.animation;

  final _heldTrimEnds = <String, LottieScalarKeyframe>{};
  final _scaledTrims = <String>{};
  final _scaledCompoundStrokes = <String>{};
  final _strokeScalars = <LottieAnimatedScalar, String>{};
  final _dashedPaths = <({LottieStroke stroke, String path, bool staticGeometry}), String>{};

  void _line([String text = '']) => _source.writeln(text);

  _WidgetSource generate() {
    _writeOverridesClass();
    _writeWidgetClass();
    _writeStateClass();
    _writePainterClass();
    return (
      source: _source.toString(),
      imageFilter: _scaledTrims.isNotEmpty || _scaledCompoundStrokes.isNotEmpty,
      typedData: _usesMatrices,
      pathMetrics: plan._hasTrim || _dashedPaths.isNotEmpty,
    );
  }
}

typedef _WidgetSource = ({String source, bool imageFilter, bool pathMetrics, bool typedData});
