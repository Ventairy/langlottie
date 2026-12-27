part of '../lottie_generator.dart';

// Source extents are in composition units. Reserve two transparent pixels on
// each side of a tile for bilinear filtering. Zoomed shapes stay vector.
sealed class _Texture {
  const _Texture(this.color);

  final String? color;
  String get pixelWidth;
  String get pixelHeight;
}

final class _TileGrid extends _Texture {
  const _TileGrid({
    required this.width,
    required this.height,
    required String color,
    this.columns = 1,
    this.rows = 1,
    this.padding = 2,
  }) : super(color);

  final double width;
  final double height;
  final int columns;
  final int rows;
  final int padding;

  @override
  String get pixelWidth => '(($width * samples).ceilToDouble() + ${padding * 2}) * $columns';
  @override
  String get pixelHeight => '(($height * samples).ceilToDouble() + ${padding * 2}) * $rows';
}

extension _ImageOwnership on _WidgetWriter {
  bool get _needsScale => _textures.isNotEmpty || _trimArcs.isNotEmpty || _hasRecordings;
  bool get _usesDensity => _needsScale || plan._hasBackdrop || _usesVertices;

  void _writeBackdropCall() {
    _line('    final backdrop = _backdrop;');
    _line('    if (backdrop == null || _zoom > 1.1) {');
    _line('      _drawBackdrop(canvas);');
    _line('    } else {');
    _line('      const bounds = Rect.fromLTWH(0,0,${animation.width},${animation.height});');
    _line('      if (!backdrop.drawIfReady(canvas, bounds)) {');
    _line('        backdrop.prepare(canvas, bounds, _drawBackdrop);');
    _line('      }');
    _line('    }');
  }

  Iterable<String> get _imageFields sync* {
    if (plan._hasBackdrop) yield 'backdrop';
    yield* _textures.keys;
  }

  void _writeImageResolution() {
    if (_imageFields.isEmpty) return;
    final className = plan.widgetClassName;
    _line('    final cache = widget.clip && widget.progress is! AlwaysStoppedAnimation<double>;');
    if (plan._hasBackdrop) {
      final colors = {
        for (final item in plan._backgroundItems)
          if (plan._customizations.colorByShape[item] case final param?) 'widget.overrides.${param.name}',
      };
      _line('    _backdrop = _DotdartLottieBackdrop.resolve(');
      _line('      previous: _backdrop, artwork: ($className, ${colors.join(', ')}),');
      _line('      width: width * density, height: height * density, enabled: cache,');
      _line('    );');
    }
    if (_textures.isEmpty) return;
    _line('    final scale = density * math.max(width / lottieCanvasWidth, height / lottieCanvasHeight);');
    // Round up to a half step so adjacent sizes can share a tile. Keep a
    // little more than the 1.25x required by _fits, even for tiny viewBoxes
    // on dense displays. The pixel budget still applies to the actual tile.
    _line('    final samples = (scale * 2.6).ceil().clamp(1, 36) / 2;');
    for (final MapEntry(key: id, value: spec) in _textures.entries) {
      final key = spec is _PathTexture && spec.color != null ? ', widget.overrides.${spec.color}' : '';
      final guard = switch (spec) {
        _TileGrid() => ' && scale <= 2.75 && widget.overrides.${spec.color} == null',
        _PathTexture() => ' && scale <= samples * .8',
        _GradientMatte() => '',
      };
      _line('    _$id = _DotdartLottieBackdrop.resolve(');
      _line("      previous: _$id, artwork: ($className, '$id', samples$key),");
      _line('      width: ${spec.pixelWidth}, height: ${spec.pixelHeight},');
      _line('      enabled: cache$guard,');
      _line('    );');
    }
  }

  void _writeTextureFields() {
    if (!_usesDensity) return;
    _line('''
  final double _density;
  final double Function() _measureZoom;
  double? _measuredZoom;
  double get _zoom => _measuredZoom ??= _measureZoom();
''');
    if (!_needsScale) return;
    _line('''

  // Bound the largest stretch including nested scale and skew.
  bool _withinScale(Canvas canvas, double maximum) {
    final m = canvas.getTransform();
    final x = m[0] * m[0] + m[1] * m[1];
    final y = m[4] * m[4] + m[5] * m[5];
    final skew = m[0] * m[4] + m[1] * m[5];
    final limit = maximum / (_density * _zoom);
    return m[3] == 0 && m[7] == 0 && math.max(x, y) + skew.abs() <= limit * limit;
  }
''');
    if (_textures.isEmpty) return;
    _line('  final double _samples;');
    _line('  bool _fits(Canvas canvas, _DotdartLottieBackdrop? image, [double scale = 1]) =>');
    _line('      image != null && _withinScale(canvas, _samples * .8 * scale) && image.readyToRecord();');
    _line();
  }
}
