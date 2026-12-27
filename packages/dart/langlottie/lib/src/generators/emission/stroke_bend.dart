part of '../lottie_generator.dart';

extension _StrokeBendDrawing on _WidgetWriter {
  void _writeStrokeBends() {
    for (final MapEntry(key: id, value: bend) in _bends.entries) {
      _writeBend(id, bend);
    }

    // Two semicircular caps and one quarter turn. At most 48 physical
    // pixels of radius keeps the chord error below a quarter pixel.
    const steps = 8;
    const count = 5 * steps + 4;
    _line('  static const _directions = <double>[');
    for (final (start, sweep) in [(steps, 2 * steps), (-steps, steps), (0, 2 * steps)]) {
      for (var i = start; i <= start + sweep; i++) {
        final angle = i * math.pi / (steps * 2);
        _line('    ${math.cos(angle)}, ${math.sin(angle)},');
      }
    }
    _line('  ];');
    _line('''
  // The concave corner (vertex zero) sees both legs. Draw a fan
  // from it, then a one-pixel coverage fringe around the perimeter.
  static final _bendIndices = Uint16List.fromList([
    for (var i = 0; i < ${2 * count}; i += 2) ...[
      if (i != 0 && i + 2 < ${2 * count}) ...[0, i, i + 2],
      i, (i + 2) % ${2 * count}, i + 1,
      i + 1, (i + 2) % ${2 * count}, (i + 3) % ${2 * count},
    ],
  ]);
  late final _bendXY = Float32List(${4 * count});
  late final _bendInk = Int32List(${2 * count});

  void _drawBend(Canvas canvas, double head, double tail, double radius, double half, double edge, Color color) {
    final xy = _bendXY;
    final ink = _bendInk;
    final argb = color.toARGB32();
    final outer = _transparentEdge(argb);
    xy[0] = radius - half + edge;
    xy[1] = -xy[0];
    xy[2] = radius - half - edge;
    xy[3] = -xy[2];
    ink[0] = argb;
    ink[1] = outer;
    var x = -head, y = -radius, r = half;
    for (var i = 0; i < _directions.length; i += 2) {
      if (i == ${4 * steps + 2}) {
        x = y = 0;
        r = radius + half;
      }
      if (i == ${6 * steps + 4}) {
        x = radius;
        y = tail;
        r = half;
      }
      final j = 4 + 2 * i;
      final u = _directions[i], v = _directions[i + 1];
      xy[j] = x + u * (r - edge);
      xy[j + 1] = y + v * (r - edge);
      xy[j + 2] = x + u * (r + edge);
      xy[j + 3] = y + v * (r + edge);
      ink[i + 2] = argb;
      ink[i + 3] = outer;
    }
    $_drawMesh(
      .raw(VertexMode.triangles, xy, colors: ink, indices: _bendIndices),
      (mesh) => mesh.dispose(),
    );
  }
''');
  }

  void _writeBend(String id, _StrokeBend bend) {
    _line('  static const _leg$id = <double>[${bend.stops.map(_dashLiteral).join(', ')}];');
    _line('''
  bool _bend$id(Canvas canvas, double frame, double end, double opacity) {
    if (end <= 0) return true;
    final t = _trimSample(_leg$id, end);
    if (t <= 0) return false;
    const radius = ${bend.radius};
    const head = ${bend.head};
    final edge = _edgeWidth(canvas, ${1 / bend.radius}, 4);
    if (edge == 0) return false;
    final tail = ${bend.tail} * t * t * (3 - 2 * t);
    // A thinner stroke has a rounded inner edge. A shorter leg would
    // intersect its own cap. Keep the exact path in both cases.
    final limit = math.min(math.min(head, tail) + radius - edge, 48 * edge / .55 - radius);''');
    String scalar(double fixed, LottieAnimatedScalar? animated) =>
        animated == null ? _fmt(fixed) : '${_strokeScalar(animated)}(frame)';
    for (final (i, stroke) in bend.strokes.indexed) {
      final alpha = scalar(stroke.opacity, stroke.animatedOpacity);
      final width = scalar(stroke.width, stroke.animatedWidth);
      final color = _colorReference(stroke, 'opacity * alpha$i * .01');
      _line('    final alpha$i = $alpha;');
      _line('    final half$i = $width * .5;');
      _line('    if (alpha$i > 0 && (half$i < radius || half$i > limit)) return false;');
      _line('    final ink$i = $color;');
      _line('    if (ink$i.colorSpace != const Color(0xff000000).colorSpace) return false;');
    }
    _line('    canvas.save();');
    _line('    canvas.translate(${bend.corner.x}, ${bend.corner.y});');
    _line('    canvas.rotate(${bend.rotation});');
    if (bend.reflected) _line('    canvas.scale(1, -1);');
    _line('    canvas.translate(0, radius);');
    for (var i = 0; i < bend.strokes.length; i++) {
      _line('    if (alpha$i > 0) _drawBend(canvas, head, tail, radius, half$i, edge, ink$i);');
    }
    _line('    canvas.restore();');
    _line('    return true;');
    _line('  }');
    _line();
  }
}
