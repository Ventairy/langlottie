part of 'lottie_parser.dart';

/// A channel at a merged stop, interpolated between two source components.
typedef _Sample = ({int left, int right, double fraction});

/// Flutter needs one stop list for color and opacity. Rust guarantees fixed
/// positions across keyframes, so the interpolation weights can be reused.
final class _LottieGradientStops {
  _LottieGradientStops(List<double> values, {required int colorCount}) {
    final opacityStart = 4 * colorCount;
    final rgb = [for (var i = 0; i < opacityStart; i += 4) values[i]];
    final alpha = [for (var i = opacityStart; i < values.length; i += 2) values[i]];
    positions = List.unmodifiable({...rgb, ...alpha}.toList()..sort());
    _colors = _samples(rgb, offset: 1, stride: 4);
    _opacity = alpha.isEmpty ? null : _samples(alpha, offset: opacityStart + 1, stride: 2);
  }

  late final List<double> positions;
  late final List<_Sample> _colors;
  late final List<_Sample>? _opacity;

  List<_Sample> _samples(List<double> stops, {required int offset, required int stride}) {
    final result = <_Sample>[];
    var right = 0;
    for (final stop in positions) {
      while (right < stops.length - 1 && stops[right] < stop) {
        right++;
      }
      final upper = offset + right * stride;
      if (right == 0 || stop >= stops[right]) {
        result.add((left: upper, right: upper, fraction: 0));
      } else {
        final fraction = (stop - stops[right - 1]) / (stops[right] - stops[right - 1]);
        result.add((left: upper - stride, right: upper, fraction: fraction));
      }
    }
    return result;
  }

  List<int> colors(List<double> values) {
    double sample(_Sample point, {int channel = 0}) {
      final left = values[point.left + channel];
      final right = values[point.right + channel];
      return left + (right - left) * point.fraction;
    }

    return List.unmodifiable([
      for (final (index, rgb) in _colors.indexed)
        _LottiePaintParser.argb(
          red: sample(rgb),
          green: sample(rgb, channel: 1),
          blue: sample(rgb, channel: 2),
          alpha: _opacity == null ? 1 : sample(_opacity[index]),
        ),
    ]);
  }
}
