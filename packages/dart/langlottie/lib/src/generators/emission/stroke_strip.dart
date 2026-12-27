part of '../lottie_generator.dart';

extension _StrokeStripDrawing on _WidgetWriter {
  void _writeStrokeStrip(String id, _StrokeStrip strip) {
    final radius = strip.radius;
    final size = strip.stops.length ~/ 5;
    _line('  static const _strip$id = <int>[${strip.stops.join(', ')}];');
    _line('''
  // Four vertices per section. The center pair is opaque, the outer pair
  // is transparent. Reverse alternate sections to connect them with two
  // degenerate triangles so every visible prefix is one triangle strip.
  static final _indices$id = Uint16List.fromList([
    for (var i = 0; i < ${4 * (size - 1)}; i += 4)
      if (i & 4 == 0)
        ...[i, i+4, i+1, i+5, i+2, i+6, i+3, i+7]
      else
        ...[i+3, i+7, i+2, i+6, i+1, i+5, i, i+4],
  ]);
  late final _positions$id = Float32List(${8 * size});
  late final _colors$id = Int32List(${4 * size});
  late final _caps$id = Paint();
  double _fringe$id = 0;
  int _tip$id = 0;

  void _section$id(int index, double x, double y, double nx, double ny) {
    final outer = ($radius + _fringe$id) / 32768;
    final inner = ($radius - _fringe$id) / 32768;
    final xy = _positions$id;
    final i = index * 8;
    xy[i] = x + nx * outer;
    xy[i+1] = y + ny * outer;
    xy[i+2] = x + nx * inner;
    xy[i+3] = y + ny * inner;
    xy[i+4] = x - nx * inner;
    xy[i+5] = y - ny * inner;
    xy[i+6] = x - nx * outer;
    xy[i+7] = y - ny * outer;
  }

  void _restore$id(int index) {
    final i = index * 5;
    const k = _strip$id;
    _section$id(index, k[i+1] / 1024, k[i+2] / 1024, k[i+3].toDouble(), k[i+4].toDouble());
  }

  bool _strokeStrip$id(Canvas canvas, double end, Color color) {
    if (end <= 0) return true;
    if (color.a != 1 || color.colorSpace != const Color(0xff000000).colorSpace) {
      return false;
    }
    final edge = _edgeWidth(canvas, ${1.5 / radius}, 2.5);
    if (edge == 0) return false;
    final ink = color.toARGB32().toSigned(32);
    final colors = _colors$id;
    if (colors[1] != ink) {
      final edgeInk = _transparentEdge(ink);
      for (var i = 0; i < colors.length; i += 4) {
        colors[i] = edgeInk;
        colors[i + 1] = ink;
        colors[i + 2] = ink;
        colors[i + 3] = edgeInk;
      }
      _caps$id.color = color;
    }
    const k = _strip$id;
    final distance = math.min(100.0, end) * 100000;
    var low = 1, high = ${size - 1};
    while (low < high) {
      final mid = (low + high) >> 1;
      if (k[mid * 5] < distance) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    // Rebuild the edges only on a scale change. During playback the tip
    // and its previous slot are the only geometry that can change.
    if (_fringe$id != edge) {
      _fringe$id = edge;
      for (var i = 0; i < $size; i++) {
        _restore$id(i);
      }
    } else if (_tip$id != low) {
      _restore$id(_tip$id);
    }
    _tip$id = low;
    final b = low * 5, a = b - 5;
    final t = (distance - k[a]) / (k[b] - k[a]);
    final x = (k[a+1] + (k[b+1] - k[a+1]) * t) / 1024;
    final y = (k[a+2] + (k[b+2] - k[a+2]) * t) / 1024;
    _section$id(low, x, y, k[a+3] + (k[b+3] - k[a+3]) * t, k[a+4] + (k[b+4] - k[a+4]) * t);
    $_drawMesh(
      .raw(
        VertexMode.triangleStrip, Float32List.sublistView(_positions$id, 0, 8 * (low + 1)),
        colors: Int32List.sublistView(colors, 0, 4 * (low + 1)),
        indices: Uint16List.sublistView(_indices$id, 0, 8 * low),
      ),
      (mesh) => mesh.dispose(),
    );
    canvas.drawCircle(const Offset(${strip.stops[1] / 1024}, ${strip.stops[2] / 1024}), $radius, _caps$id);
    canvas.drawCircle(Offset(x, y), $radius, _caps$id);
    return true;
  }
''');
  }
}
