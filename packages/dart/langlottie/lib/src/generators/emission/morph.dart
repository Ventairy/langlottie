part of '../lottie_generator.dart';

extension _MorphDrawing on _WidgetWriter {
  bool _writeMorphFill(String name, LottiePath path, LottieFill fill, double opacity) {
    if (_morphs.length >= 4) return false;
    final morph = _planMorph(path);
    if (morph == null) return false;
    _morphs[name] = morph;
    final color = _colorReference(fill, 'layerOpacity * ${_fmt(opacity * fill.opacity / 100)}');
    _line('    _morph$name(canvas, frame, $color);');
    return true;
  }

  String get _mesh => '_${plan._baseName}Mesh';
  String get _drawMesh => '$_mesh(canvas.drawVertices).draw';

  // Library assemblers may expose only selected dart:ui names. Bind the
  // type from Canvas.drawVertices so .raw and dispose stay statically typed
  // even when the assembler has no explicit import for Vertices.
  void _writeMeshExtension() {
    _line('''

// The canvas supplies the mesh type. Release its native storage after recording.
extension $_mesh<M> on void Function(M, BlendMode, Paint) {
  static final _paint = Paint();

  void draw(M mesh, void Function(M) release) {
    try {
      this(mesh, BlendMode.dst, _paint);
    } finally {
      release(mesh);
    }
  }
}
''');
  }

  void _writeMeshes() {
    if (!_usesVertices) return;
    _line('''
  // Some Skia backends interpolate RGB before premultiplying by alpha.
  // Keep the same RGB on both sides or light shapes get a dark outline.
  static int _transparentEdge(int ink) => ink & 0x00ffffff;

  // A changing small path can rebuild a distance field every frame on
  // Skia. Impeller already tessellates the source contours efficiently.
  double _edgeWidth(Canvas canvas, double minScale, double maxScale) {
    if (ImageFilter.isShaderFilterSupported) return 0;
    final m = canvas.getTransform();
    final x = m[0] * m[0] + m[1] * m[1];
    final y = m[4] * m[4] + m[5] * m[5];
    final skew = m[0] * m[4] + m[1] * m[5];
    if (m[3] != 0 || m[7] != 0 || (x - y).abs() + skew.abs() > x * .01) {
      return 0;
    }
    final scale = math.sqrt(x) * _density * _zoom;
    if (scale < minScale || scale > maxScale) return 0;
    return .55 / scale;
  }
''');
    for (final MapEntry(key: id, value: morph) in _morphs.entries) {
      _writeMorphData(id, morph);
    }
    for (final MapEntry(key: id, value: strip) in _strips.entries) {
      _writeStrokeStrip(id, strip);
    }
    if (_bends.isNotEmpty) _writeStrokeBends();
  }

  void _writeMorphData(String id, _Morph morph) {
    final icon = morph.icon;
    final detail = morph.detail;
    final extent = morph.extent;
    // Both samplings subdivide the same tree. Equal counts imply equal
    // contours, so one set of points can cover the whole range.
    final distinct = icon != null && detail != null && icon.rings.first.length != detail.rings.first.length;
    _writeScalarKeyframes('_phase$id', morph.timeline);
    _line('''
  void _morph$id(Canvas canvas, double frame, Color color) {
    final width = _edgeWidth(canvas, ${(icon == null ? 102 : 32) / extent}, ${(detail == null ? 108 : 440) / extent});
    if (width == 0 || color.colorSpace != const Color(0xff000000).colorSpace) {
      canvas.drawPath(__path$id(frame), _fillPaint..color = color);
      return;
    }
    final phase = _phase$id(frame);
    final ink = color.toARGB32().toSigned(32);''');
    if (distinct) {
      _line('    if (width >= ${.55 * extent / 108}) {');
      _line('      _fan${id}Icon(canvas, phase, width, ink);');
      _line('      return;');
      _line('    }');
    }
    _line('    _fan$id(canvas, phase, width, ink);');
    _line('  }');
    _line();
    if (distinct) _writeFan('${id}Icon', icon, extent);
    _writeFan(id, distinct ? detail : icon ?? detail!, extent);
  }

  void _writeFan(String id, _Fan fan, double extent) {
    final n = fan.rings.first.length;
    final u = extent / 65536;
    final origin = fan.center;
    // Integer constants keep the shared geometry compact in AOT snapshots.
    // At the largest supported draw size one position unit is <.007 px.
    _line('  static const _poses$id = <List<int>>[');
    for (final ring in fan.rings) {
      _line('    [');
      for (final v in ring) {
        final x = ((v.p.x - origin.x) / u).round();
        final y = ((v.p.y - origin.y) / u).round();
        _line('      $x, $y, ${(v.n.x * 4096).round()}, ${(v.n.y * 4096).round()},');
      }
      _line('    ],');
    }
    _line('  ];');
    _line('''
  static final _triangles$id = Uint16List.fromList([
    for (var i = 0; i < ${2 * n}; i += 2) ...[
      ${2 * n}, i, (i + 2) % ${2 * n},
      i, i + 1, (i + 2) % ${2 * n},
      (i + 2) % ${2 * n}, i + 1, (i + 3) % ${2 * n},
    ],
  ]);
  late final _coverage$id = Int32List(${2 * n + 1});
  late final _xy$id = Float32List(${4 * n + 2});

  void _fan$id(Canvas canvas, double phase, double width, int ink) {
    final coverage = _coverage$id;
    if (coverage[0] != ink) {
      final edge = _transparentEdge(ink);
      for (var i = 0; i < coverage.length - 1; i += 2) {
        coverage[i] = ink;
        coverage[i + 1] = edge;
      }
      coverage.last = ink;
    }
    final k = math.min(phase.floor(), ${fan.rings.length - 2});
    final a = _poses$id[k], b = _poses$id[k + 1];
    final t = phase - k, r = width / 4096;
    final xy = _xy$id;
    for (var i = 0; i < ${4 * n}; i += 4) {
      final x = ${origin.x} + (a[i] + (b[i] - a[i]) * t) * $u;
      final y = ${origin.y} + (a[i + 1] + (b[i + 1] - a[i + 1]) * t) * $u;
      final dx = (a[i + 2] + (b[i + 2] - a[i + 2]) * t) * r;
      final dy = (a[i + 3] + (b[i + 3] - a[i + 3]) * t) * r;
      xy[i] = x - dx;
      xy[i + 1] = y - dy;
      xy[i + 2] = x + dx;
      xy[i + 3] = y + dy;
    }
    xy[${4 * n}] = ${origin.x};
    xy[${4 * n + 1}] = ${origin.y};
    $_drawMesh(
      .raw(VertexMode.triangles, xy, colors: coverage, indices: _triangles$id),
      (mesh) => mesh.dispose(),
    );
  }
''');
  }
}
