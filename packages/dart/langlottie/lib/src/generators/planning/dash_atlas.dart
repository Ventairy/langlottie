part of '../lottie_generator.dart';

// Round dashes on smooth contours recur in just a few local shapes. Group
// these by chord length and curvature. At playback only the centers and
// angles change continuously. A partial dash at either seam has its own tile.
typedef _DashTile = ({double length, double first, double second});

final class _DashAtlas {
  _DashAtlas(this.tiles, this.runs, this.capacity, double strokeWidth) {
    final width = tiles.map((tile) => tile.length).reduce(math.max);
    final bend = tiles.map((tile) => math.max(tile.first.abs(), tile.second.abs())).reduce(math.max);
    cellWidth = width + strokeWidth;
    cellHeight = 2 * bend + strokeWidth;
    columns = math.sqrt(tiles.length * cellHeight / cellWidth).ceil().clamp(1, tiles.length);
  }

  static const steps = 16;

  final List<_DashTile> tiles;
  final List<int> runs;
  final int capacity;
  late final double cellWidth;
  late final double cellHeight;
  late final int columns;
  int get rows => (tiles.length + columns - 1) ~/ columns;
}

extension _DashAtlasPlanning on _WidgetWriter {
  _DashAtlas? _planDashAtlas(_MeasuredContour contour, LottieStroke stroke) {
    if (stroke.lineCap != 2 ||
        stroke.lineJoin != 2 ||
        stroke.dashLengths.length != 2 ||
        stroke.animatedWidth != null ||
        stroke.animatedOpacity != null ||
        stroke.palette != null ||
        stroke.opacity != 100 ||
        stroke.colorA != 1 ||
        stroke.width < 1 ||
        stroke.width > 12) {
      return null;
    }
    final dash = stroke.dashLengths.first;
    final gap = stroke.dashLengths.last;
    final length = contour.knots[contour.knots.length - 2];
    if (dash < 1 || dash > 16 || gap < stroke.width || length > 1024) return null;
    final count = (length / (dash + gap)).ceil();
    if (count < 8 || count > 128) return null;

    final tiles = <_DashTile, int>{};
    final runs = <int>[];
    final steps = ((length + dash) * _DashAtlas.steps).ceil();
    for (var i = 0; i < steps; i++) {
      final base = (i + .5) / _DashAtlas.steps - dash;
      final start = math.max(0, base).toDouble();
      final end = math.min(length, base + dash);
      if (end <= start) break;
      final tile = _fitDash(contour, start, end);
      if (tile == null) return null;
      final id = tiles.putIfAbsent(tile, () => tiles.length);
      if (runs.isEmpty || runs.last != id) runs.addAll([i, id]);
      if (tiles.length > 192 || runs.length > 1024) return null;
    }
    return _DashAtlas(tiles.keys.toList(), runs, count + 1, stroke.width);
  }

  // In the chord's coordinate space fit y(x) at thirds. Reject folds,
  // corners, and curves whose residual would exceed a fraction of a pixel.
  _DashTile? _fitDash(_MeasuredContour contour, double start, double end) {
    final a = _positionOnDash(contour, start);
    final b = _positionOnDash(contour, end);
    final dx = b.x - a.x;
    final dy = b.y - a.y;
    final length = math.sqrt(dx * dx + dy * dy);
    if (length < .001 || (end - start >= .5 && length < (end - start) * .5)) {
      return end - start < .125 ? (length: 0, first: 0, second: 0) : null;
    }
    final cos = dx / length;
    final sin = dy / length;
    _Point local(double fraction) {
      final p = _positionOnDash(contour, start + (end - start) * fraction);
      final x = p.x - a.x;
      final y = p.y - a.y;
      return (x: (x * cos + y * sin) / length, y: y * cos - x * sin);
    }

    final u = (local(1 / 3).y * 16).round() / 16;
    final v = (local(2 / 3).y * 16).round() / 16;
    final first = 3 * u - 1.5 * v;
    final second = 3 * v - 1.5 * u;
    var previous = 0.0;
    for (var i = 1; i < 12; i++) {
      final p = local(i / 12);
      final t = p.x;
      if (t < previous || t > 1) return null;
      final height = 3 * t * (1 - t) * ((1 - t) * first + t * second);
      if ((height - p.y).abs() > .125) return null;
      previous = t;
    }
    return (length: (length * 8).round() / 8, first: first, second: second);
  }

  _Point _positionOnDash(_MeasuredContour contour, double distance) {
    final knots = contour.knots;
    var low = 1;
    var high = knots.length ~/ 2 - 1;
    while (low < high) {
      final mid = (low + high) >> 1;
      if (knots[mid * 2] < distance) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    final k = low * 2;
    final fraction = (distance - knots[k - 2]) / (knots[k] - knots[k - 2]);
    final parameter = knots[k - 1] + fraction * (knots[k + 1] - knots[k - 1]);
    final points = contour.points;
    final i = math.min(points.length - 8, parameter.floor() * 6);
    final t = parameter - i ~/ 6;
    final s = 1 - t;
    double at(int axis) =>
        s * s * s * points[axis] +
        3 * s * s * t * points[axis + 2] +
        3 * s * t * t * points[axis + 4] +
        t * t * t * points[axis + 6];
    return (x: at(i), y: at(i + 1));
  }
}
