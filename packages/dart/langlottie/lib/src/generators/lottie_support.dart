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

  /// Emits a bounded cache of shared artwork for live widgets.
  static String lottieBackdrop() => r'''
class _DotdartLottieBackdrop {
  _DotdartLottieBackdrop(this._key, {required this._defer})
      : _source = Rect.fromLTWH(0, 0, _key.$2, _key.$3);

  // One library can contain many animations. Limit storage by pixels and
  // leave room for small, shared tiles without retaining an unbounded map.
  static const _maxSide = 1024;
  static const _maxPixels = _maxSide * _maxSide;
  static const _maxEntries = 64;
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
    bool wholeLayer = false,
  }) {
    if (!enabled || width < 1 || height < 1 || width > _maxSide || height > _maxSide) {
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
    // A full composition may need a second, equally sharp copy while the
    // first one leaves the viewport. Both count against the same pool.
    final budget = wholeLayer ? _maxPixels * 2 : _maxPixels;
    final limit = wholeLayer ? _maxPixels : _maxPixels ~/ 4;
    if (area > limit || _pixels + area > budget || _live.length >= _maxEntries) {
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

  bool readyToRecord() {
    if (!_defer) return true;
    _defer = false;
    return false;
  }

  bool drawIfReady(Canvas canvas, Rect bounds) {
    final image = _image;
    if (image == null) return false;
    canvas.drawImageRect(image, _source, bounds, _paint);
    return true;
  }

  ui.Image image(void Function(Canvas) render) {
    final cached = _image;
    if (cached != null) return cached;
    final recorder = ui.PictureRecorder();
    render(Canvas(recorder));
    final picture = recorder.endRecording();
    try {
      return _image = picture.toImageSync(_key.$2.ceil(), _key.$3.ceil());
    } finally {
      picture.dispose();
    }
  }

  // Round the storage dimensions only. Rounding the transform would resample
  // edges even at the intended display size.
  void prepare(Canvas canvas, Rect bounds, void Function(Canvas) render) {
    if (!readyToRecord()) {
      render(canvas);
      return;
    }
    image((target) {
      target.scale(_source.width / bounds.width, _source.height / bounds.height);
      render(target);
    });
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
  bool get lottieHasMotion => true;
  double Function(double)? get lottieHold => null;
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

  // A RepaintBoundary records in local coordinates. Follow the same path
  // as getTransformTo(null), excluding the root's device pixel ratio.
  // Reuse one matrix per state and the call stack for the ancestor path.
  static void _place(RenderObject child, Matrix4 result) {
    final parent = child.parent;
    if (parent == null || parent.parent == null) return;
    _place(parent, result);
    parent.applyPaintTransform(child, result);
  }

  late final _placement = Matrix4.identity();

  double measureZoom() {
    final node = context.findRenderObject();
    if (node == null || !node.attached) return 1;
    _place(node, _placement..setIdentity());
    final m = _placement.storage;
    if (m[3] != 0 || m[7] != 0 || m[15] != 1) return double.infinity;
    final x = m[0] * m[0] + m[1] * m[1];
    final y = m[4] * m[4] + m[5] * m[5];
    final skew = m[0] * m[4] + m[1] * m[5];
    return math.sqrt(math.max(x, y) + skew.abs());
  }

  AnimationController? _controller;
  bool _externallyControlled = false;
  Timer? _delayTimer;
  Duration? _scheduledDelay;
  Duration? _activeDuration;
  LottiePlayback? _activePlayback;
  bool _hasCompletedInitialDelay = false;
  bool _canAnimateForLifecycle = true;
  Timer? _wakeTimer;
  Duration _sleepStart = Duration.zero;
  late final void Function(bool) _mute;

  // A muted Flutter ticker stops scheduling frames, but keeps elapsed
  // time. The timer only wakes it; AnimationController owns the clock.
  @override
  createTicker(void Function(Duration) onTick) {
    if (lottieHold == null) return super.createTicker(onTick);
    final ticker = super.createTicker((elapsed) {
      onTick(elapsed);
      _sleepIfStill();
    });
    _mute = (mute) => ticker.muted = mute || !TickerMode.getValuesNotifier(context).value.enabled;
    return ticker;
  }

  void _sleepIfStill() {
    final controller = _controller!;
    if (!controller.isAnimating || _wakeTimer != null) return;
    final value = controller.value;
    final until = lottieHold!(value);
    if (until <= value) return;
    final binding = WidgetsBinding.instance;
    if (binding.platformDispatcher.accessibilityFeatures.disableAnimations) {
      return;
    }
    final remaining = ((until - value) * _activeDuration!.inMicroseconds).floor();
    if (remaining <= 80000) return;
    // Resume two refreshes early at 60 Hz so the first changing pose is ready.
    _sleepStart = binding.currentSystemFrameTimeStamp;
    _mute(true);
    _wakeTimer = Timer(Duration(microseconds: remaining - 34000), _wake);
  }

  void _wake() {
    _wakeTimer?.cancel();
    _wakeTimer = null;
    _mute(false);
  }

  void _cancelHold() {
    if (_wakeTimer == null) return;
    _wake();
    // An update can change duration or playback during the hold. Carry
    // the elapsed part of the old timeline over to the new controller run.
    final elapsed = WidgetsBinding.instance.currentSystemFrameTimeStamp - _sleepStart;
    final controller = _controller!;
    final value = controller.value + elapsed.inMicroseconds / _activeDuration!.inMicroseconds;
    controller.value = _activePlayback == LottiePlayback.loop ? value % 1 : value;
  }

  bool _shouldAnimate() {
    final disableAnimations = lottieRespectDisableAnimations &&
        ((MediaQuery.maybeDisableAnimationsOf(context) ?? false) ||
            (MediaQuery.maybeReduceMotionOf(context) ?? false));
    return lottieHasMotion && lottieProgress == null && _canAnimateForLifecycle && !disableAnimations;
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
    _cancelHold();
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
    if (!lottieHasMotion) return;
    if (lottieProgress != null) {
      if (!_externallyControlled) {
        _cancelDelay();
        _cancelHold();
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
      _cancelHold();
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
    _wakeTimer?.cancel();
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
