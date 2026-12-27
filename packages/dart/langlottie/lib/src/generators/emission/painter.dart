part of '../lottie_generator.dart';

typedef _Drawing = ({String resources, String stack, String methods});

extension _PainterDeclarations on _WidgetWriter {
  _Drawing _drawingSource() {
    // Drawing commands discover which optional resources the host and paint
    // method need. Emit both only once the entire layer stack is known.
    _writePaintFields();
    _writePainterResources();
    final resources = _takeSource();
    _writeLayerStack(compositionId: null, frame: 'frame', opacity: '1');
    final stack = _takeSource();
    _writeDrawingMethods();
    _writeCutouts();
    _writePathTextures();
    _writeGradientMattes();
    _writeMeshes();
    return (resources: resources, stack: stack, methods: _takeSource());
  }

  String _takeSource() {
    final source = _source.toString();
    _source.clear();
    return source;
  }

  void _writePainterClass(_Drawing drawing) {
    final filter = plan._canSkipRepaints ? ' with ChangeNotifier' : '';
    _line('class _${plan._baseName}Painter extends CustomPainter$filter {');
    _writePainterFields();
    if (plan._canSkipRepaints) _writeHoldFilter();
    _source.write(drawing.resources);
    _writePaintMethod(drawing.stack);
    _source.write(drawing.methods);
    _writePainterLifecycle();
    _line('}');
    _line();
  }

  void _writePainterFields() {
    final baseName = plan._baseName;
    _line('  _${baseName}Painter({');
    for (final field in _imageFields) {
      _line('    required this._$field,');
    }
    if (_usesDensity) {
      _line('    required this._density,');
      _line('    required this._measureZoom,');
    }
    if (_textures.isNotEmpty) _line('    required this._samples,');
    _line('    required this._lastPaintedProgress,');
    _line('    required this._canvasScaleX,');
    _line('    required this._canvasScaleY,');
    _line('    required this._canvasRect,');
    _line('    required this.clip,');
    if (plan._hasOverrides) {
      _line('    required this.overrides,');
    }
    _line('    required this._animationProgress,');
    _line(plan._holds.isEmpty ? '  }) : super(repaint: _animationProgress);' : '  });');
    _line();

    for (final field in _imageFields) {
      _line('  final _DotdartLottieBackdrop? _$field;');
    }
    _writeTextureFields();
    if (_hasRecordings) _writeFixedLayerCache();
    _line('  double _lastPaintedProgress;');
    _line('  final double _canvasScaleX;');
    _line('  final double _canvasScaleY;');
    _line('  final Rect _canvasRect;');
    _line('  final Animation<double> _animationProgress;');
    _line();
    _line('  final bool clip;');
    _line();
    if (plan._hasOverrides) {
      _line('  final ${plan._overridesClassName} overrides;');
      _line();
    }
  }

  void _writePaintFields() {
    if (plan._usesShape<LottieFill>()) {
      _line('  final Paint _fillPaint = Paint()..style = PaintingStyle.fill;');
    }
    if (plan._usesShape<LottieStroke>()) {
      _line('  final Paint _strokePaint = Paint()..style = PaintingStyle.stroke;');
    }
    if (_mattes.eraseEntries.any((entry) => plan._layerUsesPaint<LottieFill>(entry.layer))) {
      _line(
        '  final Paint _eraseFillPaint = Paint()..style = PaintingStyle.fill..blendMode = BlendMode.dstOut;',
      );
    }
    if (_mattes.eraseEntries.any((entry) => plan._layerUsesPaint<LottieStroke>(entry.layer))) {
      _line(
        '  final Paint _eraseStrokePaint = Paint()..style = PaintingStyle.stroke..blendMode = BlendMode.dstOut;',
      );
    }
    if (_mattes.activeModes.isNotEmpty) {
      _line('  final Paint _matteContentPaint = Paint();');
      if (_mattes.activeModes.contains(LottieMatte.alpha)) {
        _line('  final Paint _alphaPaint = Paint()..blendMode = BlendMode.dstIn;');
      }
    }
    if (_mattes.invertedPaint) {
      _line('  final Paint _invertedAlphaPaint = Paint()..blendMode = BlendMode.dstOut;');
    }
    _line();
  }

  void _writePainterResources() {
    _writeKeyframeData();
    for (final (id, palette) in plan._palettes.unique.indexed) {
      _writePalette(palette, id);
    }

    _writeGeometryData();
    _writePathData();
    if (_scaledTrims.isNotEmpty) {
      // The Skia Android small-path atlas rebuilds a distance field when stroke geometry changes.
      // Changing local units by a power of two keeps the device geometry and trim lengths intact.
      _line('  static final _strokeUnits = ImageFilter.isShaderFilterSupported ? 1.0 : 32.0;');
      _line('  static final _strokeMatrix = Matrix4.diagonal3Values(_strokeUnits, _strokeUnits, 1).storage;');
      for (final suffix in _scaledTrims) {
        _line('  static final _scaledSource$suffix = _trimSourcePath$suffix.transform(_strokeMatrix);');
        final held = _heldTrimEnds[suffix];
        if (held != null && held.start < 100) {
          _line('  static final _scaledHeld$suffix = _heldTrim$suffix.transform(_strokeMatrix);');
        }
      }
    }
    if (_scaledCompoundStrokes.isNotEmpty) {
      // Scale while appending contours to the cached path. Impeller keeps the original points.
      _line('  static final _compoundStrokeUnits = ImageFilter.isShaderFilterSupported ? 1.0 : 8.0;');
      _line(
        '  static final _compoundStrokeMatrix = _compoundStrokeUnits == 1 ? null : '
        'Matrix4.diagonal3Values(_compoundStrokeUnits, _compoundStrokeUnits, 1).storage;',
      );
    }
    _writeTextPainterData();

    _writeEvalHelpers();
    if (_trimLines.isNotEmpty || _trimArcs.isNotEmpty || _bends.isNotEmpty) _writeTrimLookup();
    if (_usesTrimMetrics) _writeTrimPathHelpers();
  }

  void _writePaintMethod(String stack) {
    final className = plan.widgetClassName;
    _line('  @override');
    _line('  void paint(Canvas canvas, Size size) {');
    _line('    final progress = _animationProgress.value.clamp(0.0, 1.0);');
    final frameExpression = animation.inPoint == 0
        ? 'progress * $className._totalFrames'
        : '${animation.inPoint} + progress * $className._totalFrames';
    final lastVisibleFrame = (animation.outPoint - 0.000001).toString();
    _line('    final frame = math.min($lastVisibleFrame, $frameExpression);');
    if (_usesDensity) _line('    _measuredZoom = null;');
    _line();
    _line('    canvas.save();');
    _line('    if (clip) canvas.clipRect(_canvasRect);');
    _line('    canvas.scale(_canvasScaleX, _canvasScaleY);');
    _line();

    if (plan._backdropLayers.isNotEmpty) _writeBackdropCall();
    _source.write(stack);
    if (_hasRecordings) _line('    _releaseHiddenLayers();');

    _line();
    _line('    canvas.restore();');
    _line('    _lastPaintedProgress = progress;');
    _line('  }');
    _line();
  }

  void _writeDrawingMethods() {
    _writeFixedStacks();
    for (final entry in plan._renderLayers) {
      // Direct inverted mattes always call the erase method. A nested layer
      // may still need both modes when its composition is also drawn normally.
      if (_mattes.matteSources.contains(entry) || plan._isDefinitelyEmptyLayer(entry)) continue;
      _writeDrawMethod(entry);
    }
    for (final entry in _mattes.eraseEntries) {
      _writeDrawMethod(
        entry,
        renderMode: _LottieRenderMode.erase,
      );
    }

    if (plan._backdropLayers.isNotEmpty) {
      _line('  void _drawBackdrop(Canvas canvas) {');
      for (final entry in plan._backdropLayers) {
        _writeLayerCall(entry, frame: '${animation.inPoint}', opacity: '1');
      }
      _line('  }');
    } else if (plan._backdropGroups case final run?) {
      _line('  void _drawBackdrop(Canvas canvas) {');
      _line('    const layerOpacity = 1.0;');
      _writeFlatGroups(
        run.entry.layer,
        run.entry.index,
        renderMode: _LottieRenderMode.normal,
        from: run.last,
        through: run.first,
      );
      _line('  }');
    }

    for (final entry in _strokeScalars.entries) {
      _writeScalarKeyframes(entry.value, entry.key);
    }
    if (_dashedPaths.isNotEmpty) _writeDashHelpers();
  }

  void _writePainterLifecycle() {
    final baseName = plan._baseName;
    _line('  @override');
    _line('  bool shouldRepaint(covariant _${baseName}Painter oldDelegate) {');
    _line('    return !identical(oldDelegate._animationProgress, _animationProgress)');
    _line('        || oldDelegate._canvasScaleX != _canvasScaleX');
    _line('        || oldDelegate._canvasScaleY != _canvasScaleY');
    _line('        || oldDelegate._canvasRect != _canvasRect');
    _line('        || oldDelegate.clip != clip');
    for (final field in _imageFields) {
      _line('        || oldDelegate._$field != _$field');
    }
    if (_usesDensity) _line('        || oldDelegate._density != _density');
    if (plan._hasOverrides) {
      _line('        || !oldDelegate.overrides._matches(overrides)');
    }

    _line(';');
    _line('  }');
    if (_hasPainterResources) {
      _line();
      _line('  void disposeResources() {');
      if (_hasRecordings) {
        _line('    for (final layer in _previous.values.followedBy(_visible.values)) {');
        _line('      layer.release();');
        _line('    }');
      }
      for (final entry in plan._renderTextLayers) {
        _line('    _textPainter${entry.index}?.dispose();');
      }
      _line('  }');
    }
  }
}
