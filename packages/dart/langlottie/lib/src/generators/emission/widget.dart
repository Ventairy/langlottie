part of '../lottie_generator.dart';

extension _WidgetDeclarations on _WidgetWriter {
  void _writeOverridesClass() {
    if (!plan._hasOverrides) return;

    _line('/// Text and color values that replace defaults in `${_dartDocText(plan.sourcePath.split('/').last)}`.');
    _line('final class ${plan._overridesClassName} {');
    _line('  /// Creates Lottie value overrides.');
    _line('  const ${plan._overridesClassName}({');
    for (final text in plan._customizations.textParams) {
      _line('    this.${text.name},');
    }
    for (final color in plan._customizations.colorParams) {
      _line('    this.${color.name},');
    }
    _line('  });');
    _line();
    for (final text in plan._customizations.textParams) {
      _line('  /// Replacement text for the `${_dartDocText(text.layerName)}` Lottie layer.');
      _line('  final String? ${text.name};');
      _line();
    }
    for (final color in plan._customizations.colorParams) {
      _line('  /// Replacement color for the `${_dartDocText(color.layerName)}` Lottie layer.');
      _line('  final Color? ${color.name};');
      _line();
    }
    // A theme or localization builder may recreate the override object
    // on every build even while the rendered values stay the same.
    final values = [
      for (final text in plan._customizations.textParams) text.name,
      for (final color in plan._customizations.colorParams) color.name,
    ];
    _line('  bool _matches(${plan._overridesClassName} other) =>');
    _line('      identical(this, other) ||');
    _line('      ${values.map((name) => '$name == other.$name').join(' &&\n      ')};');
    _line('}');
    _line();
  }

  void _writeWidgetClass() {
    final className = plan.widgetClassName;
    _line('/// A generated animated widget from `${_dartDocText(plan.sourcePath)}`.');
    _line('///');
    _line('/// Renders a ${animation.durationMs}ms animation');
    _line('/// (${animation.totalFrames} frames at ${animation.frameRate}Hz)');
    _line('/// on a ${animation.width}×${animation.height} canvas.');
    _line('/// No Lottie runtime dependency — the animation is drawn');
    _line('/// entirely via [CustomPainter].');
    _line('class $className extends StatefulWidget {');
    _line('  const $className({');
    final widgetParams = plan.params;
    for (final param in widgetParams) {
      _line('    ${param.constructorInitializer},');
    }

    _line('  });');
    _line();
    _line('  static const double _lottieWidth = ${animation.width};');
    _line('  static const double _lottieHeight = ${animation.height};');
    _line('  static const int _totalFrames = ${animation.totalFrames};');
    _line('  static const Duration _nativeDuration = Duration(milliseconds: ${animation.durationMs});');
    _line();
    for (final param in widgetParams) {
      final fieldDeclaration = param.fieldDeclaration;
      if (fieldDeclaration == null) continue;
      _source.write(fieldDeclaration);
      _line();
    }

    _line('  @override');
    _line('  State<$className> createState() => _${plan._baseName}State();');
    _line('}');
    _line();
  }

  void _writeStateClass() {
    final className = plan.widgetClassName;
    final baseName = plan._baseName;
    _line('class _${baseName}State extends State<$className>');
    _line('    with SingleTickerProviderStateMixin, WidgetsBindingObserver,');
    _line('        _DotdartLottieAnimationState<$className> {');
    _line();
    _line('  _${baseName}Painter? _painter;');
    _line('  late Widget _artwork;');
    for (final field in _imageFields) {
      _line('  _DotdartLottieBackdrop? _$field;');
    }
    _line();
    _line('  @override');
    _line('  double get lastPaintedProgress => _painter?._lastPaintedProgress ?? 0;');
    _line();
    _line('  @override');
    _line('  double? get lottieWidgetWidth => widget.width;');
    _line();
    _line('  @override');
    _line('  double? get lottieWidgetHeight => widget.height;');
    _line();
    _line('  @override');
    _line('  bool get lottieMaintainAspectRatio => widget.maintainAspectRatio;');
    _line();
    _line('  @override');
    _line('  Animation<double>? get lottieProgress => widget.progress;');
    _line();
    if (plan._still) {
      _line('  @override');
      _line('  bool get lottieHasMotion => false;');
      _line();
    } else if (plan._canSkipRepaints) {
      _line('  @override');
      _line('  double Function(double) get lottieHold => _${baseName}Painter._stillUntil;');
      _line();
    }
    _line('  @override');
    _line('  Duration get lottieDelay => widget.delay;');
    _line();
    _line('  @override');
    _line('  Duration? get lottieDuration => widget.duration;');
    _line();
    _line('  @override');
    _line('  LottiePlayback get lottiePlayback => widget.playback;');
    _line();
    _line('  @override');
    _line('  bool get lottieRespectDisableAnimations => widget.respectDisableAnimations;');
    _line();
    _line('  @override');
    _line('  Duration get lottieNativeDuration => $className._nativeDuration;');
    _line();
    _line('  @override');
    _line('  double get lottieCanvasWidth => $className._lottieWidth;');
    _line();
    _line('  @override');
    _line('  double get lottieCanvasHeight => $className._lottieHeight;');
    _line();

    _line('  @override');
    _line('  Widget buildPainter({required double width, required double height}) {');
    final progress = plan._still ? 'const AlwaysStoppedAnimation<double>(0)' : '_controller!';
    _line('    final progress = widget.progress ?? $progress;');
    if (_usesDensity) {
      _line('    final density = MediaQuery.maybeDevicePixelRatioOf(context) ?? View.of(context).devicePixelRatio;');
    }
    _line('    final current = _painter;');
    _line('    if (current != null &&');
    _line('        identical(current._animationProgress, progress) &&');
    _line('        current._canvasRect.width == width && current._canvasRect.height == height &&');
    if (_usesDensity) _line('        current._density == density &&');
    if (plan._hasOverrides) _line('        current.overrides._matches(widget.overrides) &&');
    _line('        current.clip == widget.clip) {');
    _line('      return _artwork;');
    _line('    }');
    _writeImageResolution();
    _line('    final painter = _${baseName}Painter(');
    for (final field in _imageFields) {
      _line('      $field: _$field,');
    }
    if (_usesDensity) {
      _line('      density: density,');
      _line('      measureZoom: measureZoom,');
    }
    if (_textures.isNotEmpty) _line('      samples: samples,');
    _line('      animationProgress: progress,');
    _line('      lastPaintedProgress: lastPaintedProgress,');
    _line('      canvasScaleX: width / $className._lottieWidth,');
    _line('      canvasScaleY: height / $className._lottieHeight,');
    _line('      canvasRect: Rect.fromLTWH(0, 0, width, height),');
    _line('      clip: widget.clip,');
    if (plan._hasOverrides) {
      _line('      overrides: widget.overrides,');
    }
    _line('    );');
    if (_hasPainterResources) _line('    _painter?.disposeResources();');
    _line('    _painter = painter;');
    _line('    return _artwork = SizedBox.fromSize(');
    _line('      size: Size(width, height),');
    _line('      child: RepaintBoundary(');
    _line('        child: CustomPaint(');
    _line('          painter: painter,');
    _line('          size: Size(width, height),');
    _line('        ),');
    _line('      ),');
    _line('    );');
    _line('  }');
    if (_hasPainterResources || _imageFields.isNotEmpty) {
      _line();
      _line('  @override');
      _line('  void dispose() {');
      for (final field in _imageFields) {
        _line('    _$field?.release();');
      }
      if (_hasPainterResources) _line('    _painter?.disposeResources();');
      _line('    super.dispose();');
      _line('  }');
    }
    _line('}');
    _line();
  }
}
