part of '../lottie_generator.dart';

extension _PaletteEmission on _WidgetWriter {
  String _colorToHex((double, double, double, double) color) {
    final (r, g, b, a) = color;
    final ri = (r * 255).round().clamp(0, 255);
    final gi = (g * 255).round().clamp(0, 255);
    final bi = (b * 255).round().clamp(0, 255);
    final ai = (a * 255).round().clamp(0, 255);
    return '0x${ai.toRadixString(16).padLeft(2, '0')}${ri.toRadixString(16).padLeft(2, '0')}${gi.toRadixString(16).padLeft(2, '0')}${bi.toRadixString(16).padLeft(2, '0')}';
  }

  String _paletteReference(LottieFillPalette palette) =>
      '_palette${plan._palettes.ids[palette]}${palette.poses.length > 1 ? '(frame)' : ''}';

  String _fillSetup(LottieFill fill, String opacity) {
    if (fill.palette?.geometry != null) {
      return '..shader = ${_paletteReference(fill.palette!)}..color = _dotdartApplyOpacity(const Color(0xffffffff), $opacity)';
    }
    final reset = plan.requiresGradient ? '..shader = null' : '';
    return '$reset..color = ${_colorReference(fill, opacity)}';
  }

  void _writePalette(LottieFillPalette palette, int id) {
    final geometry = palette.geometry;
    final name = '_palette$id';
    String color(int argb, {bool implicitConst = false}) =>
        '${implicitConst ? '' : 'const '}Color(0x${argb.toRadixString(16).padLeft(8, '0')})';
    String paint(List<String> colors, {required bool constant}) {
      if (geometry == null) return colors.single;
      final start = _offset(x: geometry.x, y: geometry.y);
      final dx = geometry.endX - geometry.x;
      final dy = geometry.endY - geometry.y;
      final constructor = geometry.radial
          ? 'radial($start, ${_fmt(math.sqrt(dx * dx + dy * dy))}'
          : 'linear($start, ${_offset(x: geometry.endX, y: geometry.endY)}';
      final list = constant ? 'const [${colors.join(', ')}]' : '${name}Colors';
      return 'ui.Gradient.$constructor, $list, const ${palette.stops})';
    }

    final type = geometry == null ? 'Color' : 'ui.Gradient';
    final poses = palette.poses;
    final samples = <String, String>{};
    String sample(List<int> values) {
      if (geometry == null) return color(values.single);
      final expression = paint([for (final value in values) color(value, implicitConst: true)], constant: true);
      return samples.putIfAbsent(expression, () => '${name}Stop${samples.length}');
    }

    if (poses.length == 1) {
      final expression = paint([
        for (final value in poses.single.start) color(value, implicitConst: true),
      ], constant: geometry != null);
      _line('  static ${geometry == null ? 'const' : 'final'} $name = $expression;');
      return;
    }
    var needsColorBuffer = false;
    if (plan._palettes.shared.contains(id)) {
      _line('  double ${name}Frame = double.nan;');
      _line('  late Color ${name}Color;');
      _line('  Color $name(double frame) {');
      _line('    if (${name}Frame == frame) return ${name}Color;');
      _line('    ${name}Color = ${name}At(frame);');
      _line('    ${name}Frame = frame;');
      _line('    return ${name}Color;');
      _line('  }');
      _line('  Color ${name}At(double frame) {');
    } else {
      _line('  $type $name(double frame) {');
    }
    _line('    if (frame <= ${palette.timing.keyframes.first.time}) return ${sample(poses.first.start)};');
    for (var index = 0; index < poses.length - 1; index++) {
      final timing = palette.timing.keyframes[index];
      final until = palette.timing.keyframes[index + 1].time;
      final a = poses[index].start;
      final z = poses[index].end.isEmpty ? poses[index + 1].start : poses[index].end;
      _line('    if (frame < $until) {');
      if (timing.hold || a.indexed.every((e) => e.$2 == z[e.$1])) {
        _line('      return ${sample(a)};');
      } else {
        final offset = timing.time == 0 ? 'frame' : '(frame - ${timing.time})';
        final t = '$offset / ${until - timing.time}';
        _line('      final t = ${_eased(timing, t)};');
        final colors = [
          for (var j = 0; j < a.length; j++)
            if (a[j] == z[j]) color(a[j]) else 'Color.lerp(${color(a[j])}, ${color(z[j])}, t)!',
        ];
        if (geometry != null) {
          needsColorBuffer = true;
          for (var j = 0; j < colors.length; j++) {
            if (poses.length == 2 && a[j] == z[j]) continue;
            _line('      ${name}Colors[$j] = ${colors[j]};');
          }
        }
        _line('      return ${paint(colors, constant: false)};');
      }
      _line('    }');
    }
    _line('    return ${sample(poses.last.start)};');
    _line('  }');
    if (needsColorBuffer) {
      _line('  final ${name}Colors = <Color>[${poses.first.start.map(color).join(', ')}];');
    }
    for (final entry in samples.entries) {
      _line('  static final ${entry.value} = ${entry.key};');
    }
  }

  String _colorReference(
    LottieShape shape,
    String opacity,
  ) {
    final color = plan._customizations.colorByShape[shape]!;
    final rgba = switch (shape) {
      LottieFill() => (shape.colorR, shape.colorG, shape.colorB, shape.colorA),
      LottieStroke() => (shape.colorR, shape.colorG, shape.colorB, shape.colorA),
      _ => throw StateError('Only Lottie fills and strokes have customizable colors.'),
    };
    final palette = plan._paletteOf(shape);
    final defaultColor = palette != null ? _paletteReference(palette) : 'const Color(${_colorToHex(rgba)})';
    return '_dotdartApplyOpacity(overrides.${color.name} ?? $defaultColor, $opacity)';
  }
}
