part of '../lottie_generator.dart';

extension _FixedLayers on _WidgetWriter {
  void _writeFixedStacks() {
    for (final MapEntry(key: id, value: drawing) in _recordings.stacks.entries) {
      _line('  void _composition${drawing.index}(Canvas canvas, double frame, double inheritedOpacity) {');
      _writeFixedLayer(drawing);
      _writeLayerStack(compositionId: id, frame: 'frame', opacity: 'inheritedOpacity');
      _line('  }');
      _line();
    }
  }

  void _writeFixedLayer(_FixedDrawing drawing) {
    final (:index, :width, :height, :scale, :text) = drawing;
    _line('''
    // Partial opacity belongs to each original paint, not to the group.
    if (inheritedOpacity == 1 && _drawFixedLayer(
      canvas, $index, const Rect.fromLTWH(0, 0, $width, $height), _resolution$index, _record$index,
    )) {
      return;
    }
    _paintLayer$index(canvas, frame, inheritedOpacity);
  }

  late final _resolution$index = _layerResolution($width, $height, $scale, text: $text);
  void _record$index(Canvas canvas) => _paintLayer$index(canvas, 0, 1);

  void _paintLayer$index(Canvas canvas, double frame, double inheritedOpacity) {''');
  }

  void _writeFixedLayerCache() {
    final key = plan._hasOverrides ? 'overrides' : plan.widgetClassName;
    _line('''
  var _visible = <int, _DotdartLottieBackdrop>{};
  var _previous = <int, _DotdartLottieBackdrop>{};

  // Leave room for bilinear filtering, especially on small type. Large
  // drawings and enlarged ancestors use the original vector operations.
  double _layerResolution(double w, double h, double factor, {required bool text}) {
    final scale = _density * math.max(_canvasScaleX, _canvasScaleY) * factor;
    const side = _DotdartLottieBackdrop._maxSide - 1;
    return math.min(scale * (text ? 1.4 : 1.25), side / math.max(w, h));
  }

  bool _drawFixedLayer(
    Canvas canvas, int id, Rect bounds, double scale, void Function(Canvas) record,
  ) {
    if (!clip || _animationProgress is AlwaysStoppedAnimation<double> ||
        scale <= 0 || !_withinScale(canvas, scale * .82)) {
      return false;
    }
    final layer = _visible[id] ?? _previous.remove(id) ?? _DotdartLottieBackdrop.resolve(
      previous: null,
      artwork: ($key, id),
      width: bounds.width * scale,
      height: bounds.height * scale,
      enabled: true,
      wholeLayer: true,
    );
    if (layer == null) return false;
    _visible[id] = layer;
    if (!layer.drawIfReady(canvas, bounds)) layer.prepare(canvas, bounds, record);
    return true;
  }

  void _releaseHiddenLayers() {
    for (final layer in _previous.values) {
      layer.release();
    }
    final spare = _previous..clear();
    _previous = _visible;
    _visible = spare;
  }
''');
  }
}
