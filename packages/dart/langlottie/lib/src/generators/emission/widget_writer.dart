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
  final _trimArcs = <String, _TrimArc>{};
  final _trimLines = <String, _MeasuredContour>{};
  final _capsules = <String>{};
  bool _usesTrimMetrics = false;
  final _scaledCompoundStrokes = <String>{};
  final _strokeScalars = <LottieAnimatedScalar, String>{};
  final _cutouts = <_LayerEntry, List<_Cutout>>{};
  final _cutoutTextures = <_LayerEntry, _CutoutTexture>{};
  final _contours = <String, _MeasuredContour>{};
  final _dashAtlases = <String, _DashAtlas>{};
  final _textures = <String, _Texture>{};
  late final _Recordings _recordings = _planRecordings();
  bool get _hasRecordings => _recordings.layers.isNotEmpty || _recordings.stacks.isNotEmpty;
  bool get _usesImages => plan._hasBackdrop || _textures.isNotEmpty || _hasRecordings;
  bool get _hasPainterResources => _hasRecordings || plan._renderTextLayers.isNotEmpty;
  final _compositionScales = <String, _ArtworkScale>{};
  final _rotationMasks = <String>{};
  final _morphs = <String, _Morph>{};
  final _bends = <String, _StrokeBend>{};
  final _strips = <String, _StrokeStrip>{};
  bool get _usesVertices => _morphs.isNotEmpty || _strips.isNotEmpty || _bends.isNotEmpty;
  final _dashedPaths = <({LottieStroke stroke, String path, bool staticGeometry}), String>{};

  void _line([String text = '']) => _source.writeln(text);

  _WidgetSource generate() {
    // Drawing sites request only the resources they can actually use. Emit
    // their owners afterwards so unreachable layers never reserve storage.
    final drawing = _drawingSource();
    _writeOverridesClass();
    _writeWidgetClass();
    _writeStateClass();
    _writePainterClass(drawing);
    if (_usesVertices) _writeMeshExtension();
    return (
      source: _source.toString(),
      backdrop: _usesImages,
      imageFilter: _scaledTrims.isNotEmpty || _scaledCompoundStrokes.isNotEmpty || _usesVertices,
      typedData: _usesMatrices || _dashAtlases.isNotEmpty || _usesVertices,
      pathMetrics: _usesTrimMetrics || _usesDashMetrics,
    );
  }
}

typedef _WidgetSource = ({
  String source,
  bool backdrop,
  bool imageFilter,
  bool pathMetrics,
  bool typedData,
});
