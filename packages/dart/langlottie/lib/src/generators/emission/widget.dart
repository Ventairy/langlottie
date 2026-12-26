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
    final hasPainterResources = plan._hasPainterResources;
    _line('class _${baseName}State extends State<$className>');
    _line('    with SingleTickerProviderStateMixin, WidgetsBindingObserver,');
    _line('        _DotdartLottieAnimationState<$className> {');
    _line();
    _line('  _${baseName}Painter? _painter;');
    if (plan.requiresLottieBackdrop) _line('  _DotdartLottieBackdrop? _backdrop;');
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
    if (plan.requiresLottieBackdrop) {
      final colors = {
        for (final group in animation.layers.single.shapeGroups.reversed.take(plan._backdropGroups))
          for (final item in group.items)
            if (plan._customizations.colorByShape[item] case final param?) 'widget.overrides.${param.name}',
      };
      _line(
        '    final density = MediaQuery.maybeDevicePixelRatioOf(context) ?? View.of(context).devicePixelRatio;',
      );
      _line('    _backdrop = _DotdartLottieBackdrop.resolve(');
      _line('      previous: _backdrop, artwork: ($className, ${colors.join(', ')}),');
      _line('      width: width * density, height: height * density,');
      _line('      enabled: widget.clip && widget.progress is! AlwaysStoppedAnimation<double>,');
      _line('    );');
    }
    _line('    final painter = _${baseName}Painter(');
    if (plan.requiresLottieBackdrop) _line('      backdrop: _backdrop,');
    _line('      animationProgress: widget.progress ?? _controller!,');
    _line('      lastPaintedProgress: lastPaintedProgress,');
    _line('      canvasScaleX: width / $className._lottieWidth,');
    _line('      canvasScaleY: height / $className._lottieHeight,');
    _line('      canvasRect: Rect.fromLTWH(0, 0, width, height),');
    _line('      clip: widget.clip,');
    if (plan._hasOverrides) {
      _line('      overrides: widget.overrides,');
    }
    _line('    );');
    if (hasPainterResources) _line('    _painter?.disposeResources();');
    _line('    _painter = painter;');
    _line('    return SizedBox.fromSize(');
    _line('      size: Size(width, height),');
    _line('      child: RepaintBoundary(');
    _line('        child: CustomPaint(');
    _line('          painter: painter,');
    _line('          size: Size(width, height),');
    _line('        ),');
    _line('      ),');
    _line('    );');
    _line('  }');
    if (hasPainterResources || plan.requiresLottieBackdrop) {
      _line();
      _line('  @override');
      _line('  void dispose() {');
      if (plan.requiresLottieBackdrop) _line('    _backdrop?.release();');
      if (hasPainterResources) _line('    _painter?.disposeResources();');
      _line('    super.dispose();');
      _line('  }');
    }
    _line('}');
    _line();
  }
}
