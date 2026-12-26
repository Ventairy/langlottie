part of 'lottie_parser.dart';

/// Decodes paints while preserving full precision for static colors.
abstract final class _LottiePaintParser {
  static LottieFill fill(_Json raw) {
    final palette = _palette(raw);
    final color = palette?.initialColor ?? _staticColor(raw);
    return LottieFill(
      colorR: color[0],
      colorG: color[1],
      colorB: color[2],
      colorA: color[3],
      opacity: _LottieProperties.constant(raw.object('o'), fallback: 100),
      fillRule: raw['r'] as int? ?? 1,
      palette: palette,
    );
  }

  static LottieStroke stroke(_Json raw) {
    final width = _LottieProperties.scalar(raw.object('w'));
    final opacity = _LottieProperties.scalar(raw.object('o'), fallback: 100);
    final lengths = <double>[];
    LottieAnimatedScalar? offset;
    for (final dash in raw.objects('d')) {
      if (dash['n'] == 'o') {
        offset = _LottieProperties.scalar(dash.object('v'));
      } else {
        lengths.add(_LottieProperties.constant(dash.object('v')));
      }
    }
    if (lengths.length == 1) lengths.add(lengths.single);

    final palette = _palette(raw);
    final color = palette?.initialColor ?? _staticColor(raw);
    return LottieStroke(
      palette: palette,
      colorR: color[0],
      colorG: color[1],
      colorB: color[2],
      colorA: color[3],
      opacity: opacity.initialValue,
      width: width.initialValue,
      animatedWidth: width.changes ? width : null,
      animatedOpacity: opacity.changes ? opacity : null,
      lineCap: raw['lc'] as int? ?? 1,
      lineJoin: raw['lj'] as int? ?? 1,
      dashLengths: List.unmodifiable(lengths),
      dashOffset: offset,
    );
  }

  static List<double> _staticColor(_Json raw) {
    final color = raw.object('c');
    if (color == null) return const [0, 0, 0, 1];
    final channels = _LottieProperties.numbers(color['k']);
    return channels.length == 3 ? [...channels, 1] : channels;
  }

  static LottieFillPalette? _palette(_Json raw) {
    final gradient = raw['ty'] == 'gf' ? raw.object('g') : null;
    final property = gradient?.object('k') ?? raw.object('c');
    if (property == null || gradient == null && property['a'] != 1) return null;

    final poses = <LottiePalettePose>[];
    final times = <LottieScalarKeyframe>[];
    _LottieGradientStops? layout;
    List<int> colors(Object? value) {
      final values = _LottieProperties.numbers(value);
      if (gradient == null) {
        return List.unmodifiable([
          argb(red: values[0], green: values[1], blue: values[2], alpha: values.length == 4 ? values[3] : 1),
        ]);
      }
      final stops = layout ??= _LottieGradientStops(values, colorCount: gradient['p']! as int);
      return stops.colors(values);
    }

    if (property['a'] == 1) {
      final keys = property.objects('k');
      for (final (index, key) in keys.indexed) {
        final start = key['s'] == null ? poses.last.end : colors(key['s']);
        final end = key['e'] == null ? const <int>[] : colors(key['e']);
        poses.add((start: start, end: end));
        times.add(_LottieProperties.keyframe(keys, index: index, start: index.toDouble()));
      }
    } else {
      poses.add((start: colors(property['k']), end: const []));
    }
    return LottieFillPalette(
      poses: List.unmodifiable(poses),
      timing: LottieAnimatedScalar(animated: times.length > 1, keyframes: List.unmodifiable(times)),
      stops: layout?.positions ?? const [],
      geometry: gradient == null ? null : _geometry(raw),
    );
  }

  static LottieGradientGeometry _geometry(_Json raw) {
    final start = raw.object('s');
    final end = raw.object('e');
    return (
      x: _LottieProperties.constant(start),
      y: _LottieProperties.constant(start, axis: 1),
      endX: _LottieProperties.constant(end),
      endY: _LottieProperties.constant(end, axis: 1),
      radial: raw['t'] == 2,
    );
  }

  static int argb({required double red, required double green, required double blue, required double alpha}) =>
      (alpha * 255).round() << 24 | (red * 255).round() << 16 | (green * 255).round() << 8 | (blue * 255).round();
}
