part of '../lottie_generator.dart';

extension _ShapePainting on _WidgetWriter {
  _DrawGeometry _rectDraw(LottieRect rect, {required String name, required String suffix}) {
    final bodyName = rect.hasAnimatedGeometry ? 'rect$suffix' : name;
    if (rect.hasAnimatedGeometry) _line('    final $bodyName = $name(frame);');
    return (
      path: '(Path()..addRRect($bodyName))',
      draw: 'canvas.drawRRect($bodyName',
      fixed: !rect.hasAnimatedGeometry,
    );
  }

  _DrawGeometry _ellipseDraw(LottieEllipse ellipse, {required String name, required String suffix}) {
    final rectName = ellipse.hasAnimatedSize ? 'oval$suffix' : name;
    final circle = _hasMatchingKeyframes(ellipse.animatedWidth, ellipse.animatedHeight);
    final center = _offset(x: ellipse.positionX, y: ellipse.positionY);
    if (ellipse.hasAnimatedSize) {
      final width = ellipse.animatedWidth == null ? _fmt(ellipse.width) : '${name}Width(frame)';
      if (circle) {
        _line('    final radius$suffix = $width / 2;');
      } else {
        final height = ellipse.animatedHeight == null ? _fmt(ellipse.height) : '${name}Height(frame)';
        _line('    final $rectName = Rect.fromCenter(center: $center, width: $width, height: $height);');
      }
    }
    final draw = circle ? 'canvas.drawCircle($center, radius$suffix' : 'canvas.drawOval($rectName';
    final bounds = circle ? 'Rect.fromCircle(center: $center, radius: radius$suffix)' : rectName;
    return (path: '(Path()..addOval($bounds))', draw: draw, fixed: !ellipse.hasAnimatedSize);
  }

  _DrawGeometry _pathDraw(LottiePath path, {required String name, required String suffix, required bool shared}) {
    var pathName = _pathReference(name, path);
    if (path.hasAnimatedGeometry && shared) {
      _line('    final sharedPath$suffix = $pathName;');
      pathName = 'sharedPath$suffix';
    }
    return (path: pathName, draw: null, fixed: !path.hasAnimatedGeometry);
  }

  void _writePaints(
    List<LottieShape> paints,
    double groupOpacity, {
    required _LottieRenderMode renderMode,
    required String path,
    required String suffix,
    required bool staticGeometry,
    double? textureScale,
    String? draw,
    String? strokeUnits,
    String prefix = '',
  }) {
    var strokeIndex = 0;
    for (final paint in paints) {
      if (paint is LottieFill) {
        final name = prefix.isEmpty ? 'fillPaint$suffix' : '${prefix}FillPaint$suffix';
        final opacity = _fmt(paint.opacity / 100 * groupOpacity);
        final setup = _fillSetup(paint, 'layerOpacity * $opacity');
        _line('    final $name = ${renderMode.fillPaint}$setup;');
        if (textureScale != null &&
            staticGeometry &&
            renderMode == _LottieRenderMode.normal &&
            paint.palette?.geometry == null) {
          _writePathTexture(path, paint, name, textureScale);
        } else {
          _line('    ${draw ?? 'canvas.drawPath($path'}, $name);');
        }
      } else if (paint is LottieStroke) {
        final name = prefix.isEmpty ? 'strokePaint$suffix' : '${prefix}StrokePaint$suffix';
        _writeStroke(
          paint,
          groupOpacity,
          renderMode: renderMode,
          strokeUnits: strokeUnits,
          paint: strokeIndex == 0 ? name : '${name}_$strokeIndex',
          path: path,
          draw: draw,
          staticGeometry: staticGeometry,
        );
        strokeIndex++;
      }
    }
  }

  String _strokeScalar(LottieAnimatedScalar animation) =>
      _strokeScalars.putIfAbsent(animation, () => '_strokeScalar${_strokeScalars.length}');

  void _writeStroke(
    LottieStroke stroke,
    double groupOpacity, {
    required _LottieRenderMode renderMode,
    required String path,
    required String paint,
    required bool staticGeometry,
    String? draw,
    String? strokeUnits,
  }) {
    var opacity = _fmt(stroke.opacity / 100 * groupOpacity);
    var width = _fmt(stroke.width);
    // Resolve opacity first so fully transparent strokes skip all remaining work.
    if (stroke.animatedOpacity case final animation?) {
      final name = _strokeScalar(animation);
      _line('    final ${paint}Opacity = $name(frame);');
      _line('    if (${paint}Opacity > 0) {');
      opacity = '${paint}Opacity * ${_fmt(groupOpacity / 100)}';
    }
    if (stroke.animatedWidth case final animation?) {
      final name = _strokeScalar(animation);
      width = '${paint}Width';
      _line('    final $width = $name(frame);');
      _line('    if ($width > 0) {');
    }
    if (strokeUnits != null) width = '$width * $strokeUnits';
    final color = _colorReference(stroke, 'layerOpacity * $opacity');
    _line(
      '    final $paint = ${renderMode.strokePaint}..color = $color..strokeWidth = $width'
      '..strokeCap = ${_lineCap(stroke.lineCap)}..strokeJoin = ${_lineJoin(stroke.lineJoin)};',
    );
    if (stroke.dashLengths.isEmpty) {
      _line('    ${draw ?? 'canvas.drawPath($path'}, $paint);');
    } else {
      _writeDashedStroke(
        stroke,
        path: path,
        paint: paint,
        staticGeometry: staticGeometry,
        allowTexture: renderMode == _LottieRenderMode.normal && strokeUnits == null && groupOpacity == 1,
      );
    }
    if (stroke.animatedWidth != null) _line('    }');
    if (stroke.animatedOpacity != null) _line('    }');
  }

  String _lineCap(int value) => switch (value) {
    2 => 'StrokeCap.round',
    3 => 'StrokeCap.square',
    _ => 'StrokeCap.butt',
  };

  String _lineJoin(int value) => switch (value) {
    2 => 'StrokeJoin.round',
    3 => 'StrokeJoin.bevel',
    _ => 'StrokeJoin.miter',
  };
}

// A dashed stroke needs path metrics even if the fill uses a native canvas draw.
typedef _DrawGeometry = ({String path, String? draw, bool fixed});
