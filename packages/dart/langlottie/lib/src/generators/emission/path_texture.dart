part of '../lottie_generator.dart';

final class _PathTexture extends _Texture {
  const _PathTexture(super.color, this.path, this.ink, this.bounds, this.scale);

  final String path;
  final String ink;
  final String bounds;
  final double scale;

  String resolution(String samples) => scale == 1 ? samples : '$samples * $scale';

  @override
  String get pixelWidth => "$bounds.width * ${resolution('samples')}";
  @override
  String get pixelHeight => "$bounds.height * ${resolution('samples')}";
}

extension _PathTextures on _WidgetWriter {
  String _pathTile(String path, LottieFill fill, double scale) {
    final id = 'tile${_textures.length}';
    final ink = _colorToHex((fill.colorR, fill.colorG, fill.colorB, 1));
    final bounds = '_${plan._baseName}Painter._${id}Bounds';
    final color = fill.palette == null ? plan._customizations.colorByShape[fill]!.name : null;
    _textures[id] = _PathTexture(color, path, ink, bounds, scale);
    return id;
  }

  void _writePathTexture(String path, LottieFill fill, String paint, double scale) {
    final id = _pathTile(path, fill, scale);
    final factor = scale == 1 ? '' : ', $scale';
    _line('    if (_fits(canvas, _$id$factor)) {');
    _line('      final tile = _$id!;');
    final tint = fill.palette != null;
    if (tint) {
      // Tint an opaque silhouette. Using the original paint for both the
      // tint and drawImageRect would apply the layer's opacity twice.
      _line('      if (_${id}Tint != $paint.color) {');
      _line('        _${id}Tint = $paint.color;');
      _line('        _${id}Paint.colorFilter = ColorFilter.mode($paint.color, BlendMode.srcIn);');
      _line('      }');
    }
    final imagePaint = tint ? '_${id}Paint' : paint;
    _line('      canvas.drawImageRect(');
    _line('        tile._image ?? tile.image(_${id}Record), tile._source, _${id}Bounds,');
    // Mipmapping a picture snapshot can rebuild its pyramid at every draw
    // on older GL backends. The tile already targets the display density.
    _line('        $imagePaint..filterQuality = FilterQuality.low,');
    _line('      );');
    _line('    } else {');
    _line('      canvas.drawPath($path, $paint);');
    _line('    }');
  }

  void _writePathTextures() {
    for (final MapEntry(key: id, value: spec) in _textures.entries) {
      if (spec is! _PathTexture) continue;
      if (spec.color == null) {
        _line('  Color? _${id}Tint;');
        _line('  late final _${id}Paint = Paint();');
      }
      _line('''
  static final _${id}Bounds = ${spec.path}.getBounds().inflate(${4 / spec.scale});

  void _${id}Record(Canvas canvas) {
    canvas.scale(${spec.resolution('_samples')});
    canvas.translate(-_${id}Bounds.left, -_${id}Bounds.top);''');
      if (spec.color == null) {
        _line('    canvas.drawPath(${spec.path}, Paint());');
      } else {
        _line('    final tint = overrides.${spec.color};');
        _line(
          '    canvas.drawPath(${spec.path}, Paint()..color = tint?.withValues(alpha: 1) ?? const Color(${spec.ink}));',
        );
      }
      _line('  }');
      _line();
    }
  }
}
