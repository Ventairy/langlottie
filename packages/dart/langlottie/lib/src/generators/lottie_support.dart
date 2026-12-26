/// Shared Dart declarations for generated Flutter libraries.
///
/// Emit [playback] once across the output package. Each widget library needs
/// [applyOpacityFunction] and [lottieAnimationStateMixin]. Emit [lottieBackdrop]
/// only if a widget in that library requests it.
abstract final class LottieSupport {
  /// Playback modes shared by all generated widgets.
  static const playback = '''
/// Controls automatic playback for generated Lottie widgets.
enum LottiePlayback {
  /// Plays the animation once and keeps the final frame visible.
  once,

  /// Repeats the animation continuously.
  loop,
}''';

  /// Emits the color-opacity helper shared by every painter in a library.
  static String applyOpacityFunction() => '''
Color _dotdartApplyOpacity(Color color, double opacity) {
  if (opacity == 1) return color;
  return color.withValues(alpha: math.min(1, math.max(0, color.a * opacity)));
}

''';

  /// Emits a bounded cache of display-sized images for widgets with identical artwork.
  static String lottieBackdrop() => r'''
class _DotdartLottieBackdrop {
  _DotdartLottieBackdrop(this._key, {required this._defer})
      : _source = Rect.fromLTWH(0, 0, _key.$2, _key.$3);

  // Bound the total live pixel count per library, including size and color variants.
  static const _maxPixels = 1024 * 1024;
  static final _live = <(Object, double, double), _DotdartLottieBackdrop>{};
  static int _pixels = 0;
  static final _paint = Paint()..filterQuality = FilterQuality.low;

  final (Object, double, double) _key;
  final Rect _source;
  int _owners = 1;
  bool _defer;
  ui.Image? _image;

  static _DotdartLottieBackdrop? resolve({
    required _DotdartLottieBackdrop? previous,
    required Object artwork,
    required double width,
    required double height,
    required bool enabled,
  }) {
    if (!enabled || width < 1 || height < 1 || width > 1024 || height > 1024) {
      previous?.release();
      return null;
    }
    final key = (artwork, width, height);
    if (previous?._key == key) return previous;
    previous?.release();
    final shared = _live[key];
    if (shared != null) {
      shared._owners++;
      return shared;
    }
    final area = width.ceil() * height.ceil();
    if (area > _maxPixels ~/ 4 || _pixels + area > _maxPixels || _live.length >= 16) {
      return null;
    }
    _pixels += area;
    // During animated resizing or recoloring, wait for a second paint at the
    // new settings before spending GPU memory on it.
    return _live[key] = _DotdartLottieBackdrop(key, defer: previous != null);
  }

  void release() {
    if (--_owners != 0) return;
    _live.remove(_key);
    _pixels -= _key.$2.ceil() * _key.$3.ceil();
    _image?.dispose();
  }

  bool drawIfReady(Canvas canvas, Rect bounds) {
    final image = _image;
    if (image == null) return false;
    canvas.drawImageRect(image, _source, bounds, _paint);
    return true;
  }

  // Round the storage dimensions only. Rounding the transform would resample
  // edges even at the intended display size.
  void prepare(Canvas canvas, Rect bounds, void Function(Canvas) render) {
    if (_defer) {
      _defer = false;
      render(canvas);
      return;
    }
    final recorder = ui.PictureRecorder();
    final target = Canvas(recorder)..scale(_source.width / bounds.width, _source.height / bounds.height);
    render(target);
    final picture = recorder.endRecording();
    try {
      _image = picture.toImageSync(_key.$2.ceil(), _key.$3.ceil());
    } finally {
      picture.dispose();
    }
    drawIfReady(canvas, bounds);
  }
}

''';

  /// Emits the mixin that manages playback, app lifecycle and widget sizing.
  ///
  /// Each generated state supplies its widget's properties and `buildPainter`.
  static String lottieAnimationStateMixin() => '''
mixin _DotdartLottieAnimationState<T extends StatefulWidget> on State<T>, SingleTickerProviderStateMixin<T>, WidgetsBindingObserver {
  double? get lottieWidgetWidth;
  double? get lottieWidgetHeight;
  Animation<double>? get lottieProgress;
  double get lastPaintedProgress;
  Duration get lottieDelay;
  Duration? get lottieDuration;
  LottiePlayback get lottiePlayback;
  bool get lottieRespectDisableAnimations;
  bool get lottieMaintainAspectRatio;
  Duration get lottieNativeDuration;
  double get lottieCanvasWidth;
  double get lottieCanvasHeight;

  Widget buildPainter({required double width, required double height});

  AnimationController? _controller;
  bool _externallyControlled = false;
  Timer? _delayTimer;
  Duration? _scheduledDelay;
  Duration? _activeDuration;
  LottiePlayback? _activePlayback;
  bool _hasCompletedInitialDelay = false;
  bool _canAnimateForLifecycle = true;

  bool _shouldAnimate() {
    final disableAnimations = lottieRespectDisableAnimations &&
        ((MediaQuery.maybeDisableAnimationsOf(context) ?? false) ||
            (MediaQuery.maybeReduceMotionOf(context) ?? false));
    return lottieProgress == null && _canAnimateForLifecycle && !disableAnimations;
  }

  void _validateTiming() {
    if (lottieDelay.isNegative) {
      throw ArgumentError.value(lottieDelay, 'delay', 'must not be negative');
    }
    if (lottieDuration != null && lottieDuration! <= Duration.zero) {
      throw ArgumentError.value(lottieDuration, 'duration', 'must be greater than zero');
    }
  }

  void _startPlayback() {
    final controller = _controller!;
    final duration = lottieDuration ?? lottieNativeDuration;
    if (controller.isAnimating &&
        _activeDuration == duration &&
        _activePlayback == lottiePlayback) {
      return;
    }
    controller.stop();
    controller.duration = duration;
    _activeDuration = duration;
    _activePlayback = lottiePlayback;
    switch (lottiePlayback) {
      case LottiePlayback.once:
        if (!controller.isCompleted) controller.forward();
      case LottiePlayback.loop:
        controller.repeat();
    }
  }

  void _cancelDelay() {
    _delayTimer?.cancel();
    _delayTimer = null;
    _scheduledDelay = null;
  }

  void _syncController() {
    _validateTiming();
    if (lottieProgress != null) {
      if (!_externallyControlled) {
        _cancelDelay();
        _controller?.stop();
        _hasCompletedInitialDelay = true;
        _externallyControlled = true;
      }
      return;
    }

    if (_controller == null) {
      final binding = WidgetsBinding.instance;
      binding.addObserver(this);
      _canAnimateForLifecycle = binding.lifecycleState == null ||
          binding.lifecycleState == AppLifecycleState.resumed;
      _controller = AnimationController(vsync: this, value: lastPaintedProgress);
    } else if (_externallyControlled) {
      _controller!.value = lastPaintedProgress;
    }
    _externallyControlled = false;

    if (!_shouldAnimate()) {
      _cancelDelay();
      _controller!.stop();
      return;
    }

    if (_hasCompletedInitialDelay || lottieDelay == Duration.zero) {
      _hasCompletedInitialDelay = true;
      _cancelDelay();
      _startPlayback();
      return;
    }

    if ((_delayTimer?.isActive ?? false) && _scheduledDelay == lottieDelay) {
      return;
    }
    _delayTimer?.cancel();
    _scheduledDelay = lottieDelay;
    _delayTimer = Timer(lottieDelay, () {
      _delayTimer = null;
      _scheduledDelay = null;
      if (!_shouldAnimate()) return;
      _hasCompletedInitialDelay = true;
      _startPlayback();
    });
  }

  Size _defaultSizeFor(BoxConstraints constraints) {
    final aspect = lottieCanvasHeight / lottieCanvasWidth;
    var w = lottieCanvasWidth;
    if (constraints.hasBoundedWidth) {
      w = math.min(w, constraints.maxWidth);
    }
    if (constraints.hasBoundedHeight) {
      w = math.min(w, constraints.maxHeight / aspect);
    }
    return Size(w, w * aspect);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncController();
  }

  @override
  void didUpdateWidget(covariant T oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncController();
  }

  @override
  void dispose() {
    if (_controller != null) WidgetsBinding.instance.removeObserver(this);
    _delayTimer?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _canAnimateForLifecycle = state == AppLifecycleState.resumed;
    _syncController();
  }

  Size _resolveSize(double aspect) {
    if (lottieWidgetWidth != null && lottieWidgetHeight != null) {
      if (!lottieMaintainAspectRatio) {
        return Size(lottieWidgetWidth!, lottieWidgetHeight!);
      }
      return lottieWidgetWidth! >= lottieWidgetHeight!
          ? Size(lottieWidgetWidth!, lottieWidgetWidth! * aspect)
          : Size(lottieWidgetHeight! / aspect, lottieWidgetHeight!);
    }

    final w = lottieWidgetWidth ?? lottieWidgetHeight! / aspect;
    return Size(w, lottieWidgetHeight ?? w * aspect);
  }

  @override
  Widget build(BuildContext context) {
    final hasExplicitSize = lottieWidgetWidth != null || lottieWidgetHeight != null;

    if (!hasExplicitSize) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final size = _defaultSizeFor(constraints);
          return buildPainter(width: size.width, height: size.height);
        },
      );
    }

    final aspect = lottieCanvasHeight / lottieCanvasWidth;
    final size = _resolveSize(aspect);

    return OverflowBox(
      alignment: Alignment.topLeft,
      fit: OverflowBoxFit.deferToChild,
      minWidth: size.width,
      maxWidth: size.width,
      minHeight: size.height,
      maxHeight: size.height,
      child: buildPainter(width: size.width, height: size.height),
    );
  }
}

''';
}
