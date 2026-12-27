part of '../lottie_generator.dart';

extension _DashBatches on _WidgetWriter {
  void _writeDashBatch(String name, LottieStroke stroke, _MeasuredContour contour, String period, _DashAtlas atlas) {
    final id = '${name}Tiles';
    _textures[id.substring(1)] = _TileGrid(
      width: atlas.cellWidth,
      height: atlas.cellHeight,
      columns: atlas.columns,
      rows: atlas.rows,
      color: plan._customizations.colorByShape[stroke]!.name,
    );
    final color = _colorToHex((stroke.colorR, stroke.colorG, stroke.colorB, stroke.colorA));
    final cells = [
      for (final tile in atlas.tiles) ...[tile.length, tile.first, tile.second],
    ];
    String values(List<double> values) => 'const <double>[${values.map(_dashLiteral).join(', ')}]';
    _line('''
  void ${name}Record(Canvas canvas) {
    final source = $id!._source;
    final width = source.width / ${atlas.columns};
    final height = source.height / ${atlas.rows};
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = ${_fmt(stroke.width)}
      ..strokeCap = StrokeCap.round
      ..color = const Color($color);
    final path = Path();
    final tiles = ${values(cells)};
    for (var i = 0; i < tiles.length; i += 3) {
      final col = i ~/ 3 % ${atlas.columns};
      final row = i ~/ 3 ~/ ${atlas.columns};
      final half = tiles[i] / 2;
      canvas.save();
      canvas.translate((col + .5) * width, (row + .5) * height);
      canvas.scale(_samples);
      if (half == 0) {
        canvas.drawCircle(Offset.zero, paint.strokeWidth / 2, paint..style = PaintingStyle.fill);
        paint.style = PaintingStyle.stroke;
      } else {
        path..reset()..moveTo(-half, 0)
          ..cubicTo(-half / 3, tiles[i + 1], half / 3, tiles[i + 2], half, 0);
        canvas.drawPath(path, paint);
      }
      canvas.restore();
    }
  }

  final ${name}Transforms = Float32List(${atlas.capacity * 4});
  final ${name}Rects = Float32List(${atlas.capacity * 4});
  double ${name}BatchPhase = double.nan;

  void ${name}Batch(Canvas canvas, double frame) {
    final atlas = $id!;
    final phase = ${name}Offset(frame) % $period;
    if (phase != ${name}BatchPhase) {
      ${name}BatchPhase = phase;
      _placeDashes(
        ${name}Transforms, ${name}Rects, phase, ${_dashLiteral(stroke.dashLengths.first)}, $period,
        ${atlas.columns}, atlas._source.width / ${atlas.columns}, atlas._source.height / ${atlas.rows}, _samples,
        const <int>[${atlas.runs.join(', ')}],
        ${values(contour.points)},
        ${values(contour.knots)},
      );
    }
    canvas.drawRawAtlas(
      atlas._image ?? atlas.image(${name}Record), ${name}Transforms, ${name}Rects, null, null, null, _dashBlit,
    );
  }
''');
  }

  void _writeDashInstances() {
    _line('''
  static final _dashBlit = Paint()..filterQuality = FilterQuality.low;

  static (double, double) _dashPosition(List<double> points, double at) {
    final i = math.min(points.length - 8, at.floor() * 6);
    final t = at - i ~/ 6;
    final s = 1 - t;
    final a = s * s * s, b = 3 * s * s * t, c = 3 * s * t * t, d = t * t * t;
    return (
      a * points[i] + b * points[i + 2] + c * points[i + 4] + d * points[i + 6],
      a * points[i + 1] + b * points[i + 3] + c * points[i + 5] + d * points[i + 7],
    );
  }

  static void _placeDashes(
    Float32List transforms, Float32List rects, double phase, double dash, double period,
    int columns, double width, double height, double samples, List<int> runs, List<double> points, List<double> knots,
  ) {
    final length = knots[knots.length - 2];
    var knot = 2, run = 0, index = 0;
    for (var base = -phase; base < length; base += period) {
      final start = math.max(base, 0.0);
      final end = math.min(base + dash, length);
      if (end <= start) continue;
      while (knots[knot] < start) { knot += 2; }
      final (ax, ay) = _dashPosition(points, _dashParameter(knots, knot, start));
      while (knots[knot] < end) { knot += 2; }
      final (bx, by) = _dashPosition(points, _dashParameter(knots, knot, end));
      final dx = bx - ax, dy = by - ay;
      final distance = math.sqrt(dx * dx + dy * dy);
      if (distance == 0) continue;
      final sample = (base + dash) * ${_DashAtlas.steps};
      while (run + 2 < runs.length && runs[run + 2] <= sample) { run += 2; }
      final tile = runs[run + 1];
      final scale = 1 / (samples * distance);
      final cos = dx * scale, sin = dy * scale;
      transforms[index] = cos;
      transforms[index + 1] = sin;
      transforms[index + 2] = (ax + bx - cos * width + sin * height) * .5;
      transforms[index + 3] = (ay + by - sin * width - cos * height) * .5;
      final x = (tile % columns) * width, y = (tile ~/ columns) * height;
      rects[index] = x;
      rects[index + 1] = y;
      rects[index + 2] = x + width;
      rects[index + 3] = y + height;
      index += 4;
    }
    rects.fillRange(index, rects.length, 0);
  }
''');
  }
}
