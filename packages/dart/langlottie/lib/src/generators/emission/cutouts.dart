part of '../lottie_generator.dart';

extension _CutoutDrawing on _WidgetWriter {
  String _opaqueCutouts(List<_Cutout> clips) {
    final colors = {
      for (final clip in clips) plan._customizations.colorByShape[clip.stroke]!.name,
    };
    return colors.map((name) => '(overrides.$name?.a ?? 1) == 1').join(' && ');
  }

  void _writeCutouts() {
    if (_cutouts.isEmpty) return;
    _line('  final Path _cutout = Path();');
    if (_cutouts.values.any((clips) => clips.any((clip) => clip.moving))) {
      _line('  final Matrix4 _cutoutMatrix = Matrix4.identity();');
    }
    for (final MapEntry(key: source, value: clips) in _cutouts.entries) {
      final id = source.index;
      final prefixes = _flatGroupTransformPrefixes(source.layer, id);
      for (final (index, clip) in clips.indexed) {
        _writeStrokeShape('_cutout${id}_$index', clip, prefixes);
        if (clip.moving) {
          _line('  void _place${id}_$index(double frame) {');
          _line('    _cutoutMatrix..setIdentity()');
          _writeStrokeTransforms(clip, prefixes);
          _line('    ;');
          _line('  }');
        }
      }
      if (_cutoutTextures[source] case final spec?) {
        _writeCutoutTexture(id, clips, spec);
      }
      _line('  void _clip$id(Canvas canvas, double frame, Rect bounds) {');
      for (final (index, clip) in clips.indexed) {
        final matrix = clip.moving ? ', matrix4: _cutoutMatrix.storage' : '';
        if (clip.moving) _line('    _place${id}_$index(frame);');
        _line('    _cutout..reset()');
        _line('      ..fillType = PathFillType.evenOdd');
        _line('      ..addRect(bounds)');
        _line('      ..addPath(_cutout${id}_$index, Offset.zero$matrix);');
        _line('    canvas.clipPath(_cutout);');
      }
      _line('  }');
      _line();
    }
  }

  void _writeStrokeTransforms(_Cutout clip, Map<LottieGroupTransform, String> prefixes) {
    for (final t in clip.transforms) {
      if (t.animatedRotation == null && t.rotation == 0 && t.positionX == t.anchorX && t.positionY == t.anchorY) {
        continue;
      }
      if (t.positionX != 0 || t.positionY != 0) {
        _line('      ..translateByDouble(${_fmt(t.positionX)}, ${_fmt(t.positionY)}, 0, 1)');
      }
      if (t.animatedRotation != null || t.rotation != 0) {
        final angle = t.animatedRotation == null ? _fmt(t.rotation) : '${prefixes[t]!}Rotation(frame)';
        _line('      ..rotateZ($angle * math.pi / 180)');
      }
      if (t.anchorX != 0 || t.anchorY != 0) {
        _line('      ..translateByDouble(${_fmt(-t.anchorX)}, ${_fmt(-t.anchorY)}, 0, 1)');
      }
    }
  }

  // The filled outline of a straight stroke is a rectangle with the original
  // cap geometry. Orient it once, leaving only group motion for the painter.
  void _writeStrokeShape(String name, _Cutout clip, Map<LottieGroupTransform, String> prefixes) {
    final first = clip.line.vertices.first;
    final last = clip.line.vertices.last;
    final dx = last[0] - first[0];
    final dy = last[1] - first[1];
    final length = math.sqrt(dx * dx + dy * dy);
    final half = clip.stroke.width / 2;
    final cap = clip.stroke.lineCap;
    final overhang = cap == 2 || cap == 3 ? half : 0.0;
    final radius = cap == 2 ? 'const Radius.circular($half)' : 'Radius.zero';
    _line('  static final $name = (Path()..addRRect(RRect.fromLTRBR(');
    _line('    ${-overhang}, ${-half}, ${length + overhang}, $half, $radius,');
    _line('  ))).transform((Matrix4.identity()');
    if (!clip.moving) _writeStrokeTransforms(clip, prefixes);
    _line('      ..translateByDouble(${_fmt(first[0])}, ${_fmt(first[1])}, 0, 1)');
    _line('      ..rotateZ(${math.atan2(dy, dx)})).storage);');
  }
}
