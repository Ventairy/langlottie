part of '../lottie_generator.dart';

extension _PrimitiveGeometry on _WidgetWriter {
  void _writeGeometryData() {
    for (final entry in plan._renderLayers) {
      if (plan._isDefinitelyEmptyLayer(entry)) continue;
      final layerIndex = entry.index;
      final layer = entry.layer;
      if (plan._shapeTreeFor(layer) != null) continue;
      for (var groupIndex = 0; groupIndex < layer.shapeGroups.length; groupIndex++) {
        final group = layer.shapeGroups[groupIndex];
        if (plan._isDefinitelyEmptyGroup(group)) continue;
        final parts = plan._groupParts(group);
        final compoundFill = parts._compoundFill;
        final compoundStroke = parts._compoundStroke;
        final directPaint = (!compoundFill && parts.fill != null) || (!compoundStroke && parts.stroke != null);
        if (!directPaint && !compoundFill) continue;

        final shapes = parts.shapes;
        for (var shapeIndex = 0; shapeIndex < shapes.length; shapeIndex++) {
          final shape = shapes[shapeIndex];
          if (shape is LottieRect) {
            final name = '_rrect${layerIndex}_${groupIndex}_$shapeIndex';
            if (shape.hasAnimatedGeometry) {
              _writeAnimatedRect(name, shape, trackRevision: compoundFill);
            } else if (directPaint) {
              _line('  static final RRect $name = ${_rrectExpression(shape)};');
            }
          } else if (shape is LottieEllipse && directPaint) {
            final name = '_ellipseRect${layerIndex}_${groupIndex}_$shapeIndex';
            if (shape.hasAnimatedSize) {
              _writeScalarKeyframes('${name}Width', shape.animatedWidth);
              if (!_hasMatchingKeyframes(shape.animatedWidth, shape.animatedHeight)) {
                _writeScalarKeyframes('${name}Height', shape.animatedHeight);
              }
            } else {
              _line('  static final Rect $name = ${_ellipseRectExpression(shape)};');
            }
          }
        }
      }
    }
    _line();
  }

  // A moving center and changing extent can describe a rectangle anchored
  // to one edge. Only fold them if the edge is constant between poses too.
  ({bool leading, double value})? _fixedRectEdge(LottieAnimatedScalar? position, LottieAnimatedScalar? size) {
    if (position == null || size == null) return null;
    final centers = position.keyframes;
    final extents = size.keyframes;
    if (centers.length != extents.length || centers.isEmpty) return null;
    final start = centers.first.start - extents.first.start / 2;
    final end = centers.first.start + extents.first.start / 2;
    var leading = true;
    var trailing = true;
    for (var i = 0; i < centers.length; i++) {
      final p = centers[i];
      final s = extents[i];
      if (!_sameTiming(p, s) || p.motionSamples.isNotEmpty || s.motionSamples.isNotEmpty) return null;
      if (p.start - s.start / 2 != start) leading = false;
      if (p.start + s.start / 2 != end) trailing = false;
      if (!p.hold && i + 1 < centers.length && (p.end != null || s.end != null)) {
        final center = p.end ?? centers[i + 1].start;
        final half = (s.end ?? extents[i + 1].start) / 2;
        if (center - half != start) leading = false;
        if (center + half != end) trailing = false;
      }
      if (!leading && !trailing) return null;
    }
    return (leading: leading, value: leading ? start : end);
  }

  void _writeAnimatedRect(String name, LottieRect rect, {required bool trackRevision}) {
    final changing = <String, String>{};
    final evaluations = StringBuffer();
    (String, String) bounds({
      required String axis,
      required String dimension,
      required double center,
      required double extent,
      required LottieAnimatedScalar? position,
      required LottieAnimatedScalar? size,
    }) {
      if (position == null && size == null) return (_fmt(center - extent / 2), _fmt(center + extent / 2));
      _writeScalarKeyframes('$name$dimension', size);
      final fixed = _fixedRectEdge(position, size);
      if (fixed != null) {
        final edge = _fmt(fixed.value);
        final length = dimension.toLowerCase();
        changing[dimension] = length;
        evaluations.writeln('    final $length = $name$dimension(frame);');
        return fixed.leading ? (edge, '$edge + $length') : ('$edge - $length', edge);
      }

      var origin = _fmt(center);
      if (position != null) {
        _writeScalarKeyframes('$name$axis', position);
        origin = 'center$axis';
        changing[axis] = origin;
        evaluations.writeln('    final $origin = $name$axis(frame);');
      }
      var half = _fmt(extent / 2);
      if (size != null) {
        half = 'half$dimension';
        changing[dimension] = half;
        evaluations.writeln('    final $half = $name$dimension(frame) / 2;');
      }
      return ('$origin - $half', '$origin + $half');
    }

    final (left, right) = bounds(
      axis: 'X',
      dimension: 'Width',
      center: rect.positionX,
      extent: rect.width,
      position: rect.animatedPositionX,
      size: rect.animatedWidth,
    );
    final (top, bottom) = bounds(
      axis: 'Y',
      dimension: 'Height',
      center: rect.positionY,
      extent: rect.height,
      position: rect.animatedPositionY,
      size: rect.animatedHeight,
    );
    if (trackRevision) _line('  int ${name}Revision = 0;');
    _line('  late RRect ${name}Value;');
    for (final axis in changing.keys) {
      _line('  double ${name}Last$axis = double.nan;');
    }
    _line('  RRect $name(double frame) {');
    _source.write(evaluations);
    final matches = changing.entries.map((e) => '${name}Last${e.key} == ${e.value}').join(' && ');
    _line('    if ($matches) { return ${name}Value; }');
    for (final entry in changing.entries) {
      _line('    ${name}Last${entry.key} = ${entry.value};');
    }
    if (trackRevision) _line('    ${name}Revision++;');
    final radius = _fmt(rect.cornerRadius);
    _line('    return ${name}Value = RRect.fromLTRBXY($left, $top, $right, $bottom, $radius, $radius);');
    _line('  }');
  }

  String _rrectExpression(LottieRect rect) {
    return 'RRect.fromRectAndRadius('
        '${_rectExpression(positionX: rect.positionX, positionY: rect.positionY, width: rect.width, height: rect.height)}, '
        '${rect.cornerRadius == 0 ? 'Radius.zero' : 'const Radius.circular(${_fmt(rect.cornerRadius)})'})';
  }

  String _ellipseRectExpression(LottieEllipse ellipse) {
    return _rectExpression(
      positionX: ellipse.positionX,
      positionY: ellipse.positionY,
      width: ellipse.width,
      height: ellipse.height,
    );
  }

  String _rectExpression({
    required double positionX,
    required double positionY,
    required double width,
    required double height,
  }) {
    final center = _offset(x: positionX, y: positionY);
    return 'Rect.fromCenter(center: $center, '
        'width: ${_fmt(width)}, height: ${_fmt(height)})';
  }
}
