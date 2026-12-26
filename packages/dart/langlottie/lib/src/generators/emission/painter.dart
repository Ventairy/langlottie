part of '../lottie_generator.dart';

extension _PainterDeclarations on _WidgetWriter {
  void _writePainterClass() {
    _line('class _${plan._baseName}Painter extends CustomPainter {');
    _writePainterFields();
    _writePaintFields();
    _writePainterResources();
    _writePaintMethod();
    _writeDrawingMethods();
    _writePainterLifecycle();
    _line('}');
    _line();
  }

  void _writePainterFields() {
    final baseName = plan._baseName;
    _line('  _${baseName}Painter({');
    if (plan.requiresLottieBackdrop) _line('    required this._backdrop,');
    _line('    required this._lastPaintedProgress,');
    _line('    required this._canvasScaleX,');
    _line('    required this._canvasScaleY,');
    _line('    required this._canvasRect,');
    _line('    required this.clip,');
    if (plan._hasOverrides) {
      _line('    required this.overrides,');
    }
    _line('    required this._animationProgress,');
    _line('  }) : super(repaint: _animationProgress);');
    _line();

    if (plan.requiresLottieBackdrop) _line('  final _DotdartLottieBackdrop? _backdrop;');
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
    if (plan._hasTrim) {
      _writeTrimPathHelpers();
    }
  }

  void _writePaintMethod() {
    final className = plan.widgetClassName;
    _line('  @override');
    _line('  void paint(Canvas canvas, Size size) {');
    _line('    final progress = _animationProgress.value.clamp(0.0, 1.0);');
    final frameExpression = animation.inPoint == 0
        ? 'progress * $className._totalFrames'
        : '${animation.inPoint} + progress * $className._totalFrames';
    final lastVisibleFrame = (animation.outPoint - 0.000001).toString();
    _line('    final frame = math.min($lastVisibleFrame, $frameExpression);');
    _line();
    _line('    canvas.save();');
    _line('    if (clip) canvas.clipRect(_canvasRect);');
    _line('    canvas.scale(_canvasScaleX, _canvasScaleY);');
    _line();

    _writeLayerStack(
      compositionId: null,
      frame: 'frame',
      opacity: '1',
    );

    _line();
    _line('    canvas.restore();');
    _line('    _lastPaintedProgress = progress;');
    _line('  }');
    _line();
  }

  void _writeDrawingMethods() {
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

    if (plan.requiresLottieBackdrop) {
      final layer = animation.layers.single;
      _line('  void _drawBackdrop(Canvas canvas) {');
      _line('    const layerOpacity = 1.0;');
      _writeFlatGroups(
        layer,
        0,
        renderMode: _LottieRenderMode.normal,
        from: layer.shapeGroups.length - 1,
        through: layer.shapeGroups.length - plan._backdropGroups,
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
    if (plan.requiresLottieBackdrop) _line('        || oldDelegate._backdrop != _backdrop');
    if (plan._hasOverrides) {
      _line('        || oldDelegate.overrides != overrides');
    }

    _line(';');
    _line('  }');
    if (plan._hasPainterResources) {
      _line();
      _line('  void disposeResources() {');
      for (final entry in plan._renderTextLayers) {
        _line('    _textPainter${entry.index}?.dispose();');
      }
      _line('  }');
    }
  }
}
