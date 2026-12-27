part of '../lottie_generator.dart';

extension _TrimPaths on _WidgetWriter {
  void _writeTrimLookup() {
    _line('''
  static double _trimSample(List<double> stops, double trim) {
    if (trim <= 0) return stops[1];
    if (trim >= 100) return stops.last;
    var low = 1, high = stops.length ~/ 2 - 1;
    while (low < high) {
      final mid = (low + high) >> 1;
      if (stops[mid * 2] < trim) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    final i = low * 2;
    final fraction = (trim - stops[i - 2]) / (stops[i] - stops[i - 2]);
    return stops[i - 1] + fraction * (stops[i + 1] - stops[i - 1]);
  }
''');
  }

  void _writeTrimPathHelpers() {
    _line('  static Path _trimPath(');
    _line('    Path source,');
    _line('    List<PathMetric> metrics,');
    _line('    double totalLength,');
    _line('    double start,');
    _line('    double end,');
    _line('    double offset, {');
    _line('    required bool sequential,');
    _line('  }) {');
    _line('    final lower = math.min(start, end).clamp(0, 100).toDouble() / 100;');
    _line('    final upper = math.max(start, end).clamp(0, 100).toDouble() / 100;');
    _line('    final visibleFraction = upper - lower;');
    _line('    if (visibleFraction <= 0) return Path();');
    _line('    if (visibleFraction >= 1) return source;');
    _line('    final normalizedStart = (lower + offset / 360) % 1;');
    _line('    final normalizedEnd = normalizedStart + visibleFraction;');
    // A single unwrapped contour needs neither an aggregate path nor an addPath copy.
    _line('    if (metrics.length == 1 && normalizedEnd <= 1) {');
    _line('      final metric = metrics.first;');
    _line('      return metric.extractPath(normalizedStart * metric.length, normalizedEnd * metric.length)');
    _line('        ..fillType = source.fillType;');
    _line('    }');
    _line('    final result = Path()..fillType = source.fillType;');
    _line('    if (sequential) {');
    _line('      if (totalLength <= 0) return result;');
    _line(
      '      _appendTrimRange(result, metrics, normalizedStart * totalLength, math.min(1, normalizedEnd) * totalLength);',
    );
    _line('      if (normalizedEnd > 1) {');
    _line('        _appendTrimRange(result, metrics, 0, (normalizedEnd - 1) * totalLength);');
    _line('      }');
    _line('      return result;');
    _line('    }');
    _line('    for (final metric in metrics) {');
    _line('      result.addPath(');
    _line(
      '        metric.extractPath(normalizedStart * metric.length, math.min(1, normalizedEnd) * metric.length),',
    );
    _line('        Offset.zero,');
    _line('      );');
    _line('      if (normalizedEnd > 1) {');
    _line('        result.addPath(metric.extractPath(0, (normalizedEnd - 1) * metric.length), Offset.zero);');
    _line('      }');
    _line('    }');
    _line('    return result;');
    _line('  }');
    _line();
    _line('  static void _appendTrimRange(');
    _line('    Path destination,');
    _line('    List<PathMetric> metrics,');
    _line('    double start,');
    _line('    double end,');
    _line('  ) {');
    _line('    var metricStart = 0.0;');
    _line('    for (final metric in metrics) {');
    _line('      final metricEnd = metricStart + metric.length;');
    _line('      final overlapStart = math.max(start, metricStart);');
    _line('      final overlapEnd = math.min(end, metricEnd);');
    _line('      if (overlapStart < overlapEnd) {');
    _line('        destination.addPath(');
    _line('          metric.extractPath(overlapStart - metricStart, overlapEnd - metricStart),');
    _line('          Offset.zero,');
    _line('        );');
    _line('      }');
    _line('      metricStart = metricEnd;');
    _line('    }');
    _line('  }');
    _line();
  }

  // Reuse the source path for a completed trim and cache only partial paths that hold.
  LottieScalarKeyframe? _heldTrimEnd(LottieTrimPath trim, LottieLayer layer) {
    if (trim.mode != LottieTrimPathMode.parallel ||
        trim.start.changes ||
        trim.start.initialValue != 0 ||
        trim.offset.changes ||
        trim.offset.initialValue != 0 ||
        !trim.end.changes) {
      return null;
    }
    final last = trim.end.keyframes.last;
    if (last.start <= 0 || last.time >= layer.outPoint - 1) return null;
    return last;
  }

  // Skia's SmallPathRenderer considers local bounds up to 73 units.
  static const _smallPathLimit = 73;

  // Changing contours invalidate the atlas entry. Check the combined bounds of
  // every pose at build time and leave curves and measured dashes alone.
  bool _usesSmallCompoundStrokeSpace(Iterable<LottiePath> paths, List<LottieShape> paints) {
    if (!paths.any((path) => path.hasAnimatedGeometry)) return false;
    if (paints.any((paint) => paint is! LottieStroke || paint.dashLengths.isNotEmpty)) return false;
    var left = double.infinity;
    var top = double.infinity;
    var right = double.negativeInfinity;
    var bottom = double.negativeInfinity;
    for (final path in paths) {
      for (final pose in [
        path,
        for (final frame in path.keyframes) ...[frame.start, frame.end],
      ]) {
        for (var i = 0; i < pose.vertices.length; i++) {
          final incoming = pose.inTangents[i];
          final outgoing = pose.outTangents[i];
          if (incoming[0] != 0 || incoming[1] != 0 || outgoing[0] != 0 || outgoing[1] != 0) return false;
          final vertex = pose.vertices[i];
          left = math.min(left, vertex[0]);
          top = math.min(top, vertex[1]);
          right = math.max(right, vertex[0]);
          bottom = math.max(bottom, vertex[1]);
          if (right - left > _smallPathLimit || bottom - top > _smallPathLimit) return false;
        }
      }
    }
    return true;
  }

  // Restrict the alternate coordinate space to small solid strokes sharing a trim.
  bool _usesSmallStrokeSpace(List<LottieShape> shapes, List<LottieShape> paints) {
    if (shapes case [final LottiePath path]) {
      if (path.hasAnimatedGeometry || path.vertices.isEmpty || paints.length < 2) return false;
      if (paints.any((paint) => paint is! LottieStroke || paint.dashLengths.isNotEmpty)) return false;
      if (!paints.whereType<LottieStroke>().any((stroke) => stroke.animatedWidth != null)) return false;
      for (var axis = 0; axis < 2; axis++) {
        final coordinates = path.vertices.map((vertex) => vertex[axis]);
        if (coordinates.reduce(math.max) - coordinates.reduce(math.min) > _smallPathLimit) return false;
      }
      return true;
    }
    return false;
  }

  void _writeDrawTrimmedGroup({
    required int layerIndex,
    required int groupIndex,
    required List<LottieShape> paints,
    required LottieTrimPath trim,
    required double groupOpacity,
    required _LottieRenderMode renderMode,
  }) {
    if (paints.isEmpty) return;

    final trimPrefix = '_keyframes${layerIndex}Trim$groupIndex';
    final start = trim.start.changes ? '${trimPrefix}Start(frame)' : _fmt(trim.start.initialValue);
    final end = trim.end.changes ? '${trimPrefix}End(frame)' : _fmt(trim.end.initialValue);
    final offset = trim.offset.changes ? '${trimPrefix}Offset(frame)' : _fmt(trim.offset.initialValue);
    final sequential = switch (trim.mode) {
      LottieTrimPathMode.parallel => 'false',
      LottieTrimPathMode.sequential => 'true',
    };
    final suffix = '${layerIndex}_$groupIndex';
    if (_trimLines[suffix] case final line?) {
      _writeLineStroke(suffix, line, start, end, paints.single as LottieStroke, groupOpacity, renderMode);
      return;
    }
    final useArc = _trimArcs.containsKey(suffix);
    final useStrip = _strips.containsKey(suffix) && renderMode == _LottieRenderMode.normal;
    final useBend = _bends.containsKey(suffix) && renderMode == _LottieRenderMode.normal;
    if (useArc) {
      _writeArcStroke(suffix, start, end, paints.single as LottieStroke, groupOpacity, renderMode);
    } else if (useStrip) {
      final color = _colorReference(paints.single as LottieStroke, 'layerOpacity * ${_fmt(groupOpacity)}');
      _line('    if (!_strokeStrip$suffix(canvas, $end, $color)) {');
    } else if (useBend) {
      _line('    if (!_bend$suffix(canvas, frame, $end, layerOpacity * ${_fmt(groupOpacity)})) {');
    }
    final totalLength = switch (trim.mode) {
      LottieTrimPathMode.parallel => '0',
      LottieTrimPathMode.sequential => '_trimTotalLength$suffix',
    };
    final pathName = 'trimmedPath$suffix';
    final heldEnd = _heldTrimEnds[suffix];
    final heldPath = heldEnd != null && heldEnd.start >= 100 ? '_trimSourcePath$suffix' : '_heldTrim$suffix';
    final held = heldEnd == null ? '' : 'frame >= ${_fmt(heldEnd.time)} ? $heldPath : ';
    final scaleStrokes = _scaledTrims.contains(suffix);
    final declaration = scaleStrokes ? 'var' : 'final';
    _source.write('    $declaration $pathName = ${held}_trimPath(');
    _line(
      '_trimSourcePath$suffix, _trimMetrics$suffix, $totalLength, $start, $end, $offset, '
      'sequential: $sequential);',
    );

    if (scaleStrokes) {
      _line('    if (_strokeUnits != 1) {');
      _line('      canvas.scale(1 / _strokeUnits);');
      _line('      if (identical($pathName, _trimSourcePath$suffix)) {');
      _line('        $pathName = _scaledSource$suffix;');
      if (heldEnd != null && heldEnd.start < 100) {
        _line('      } else if (identical($pathName, _heldTrim$suffix)) {');
        _line('        $pathName = _scaledHeld$suffix;');
      }
      _line('      } else {');
      _line('        $pathName = $pathName.transform(_strokeMatrix);');
      _line('      }');
      _line('    }');
    }
    _writePaints(
      paints,
      groupOpacity,
      renderMode: renderMode,
      path: pathName,
      suffix: suffix,
      strokeUnits: scaleStrokes ? '_strokeUnits' : null,
      prefix: 'trim',
      staticGeometry: false,
    );
    if (useArc || useStrip || useBend) _line('    }');
  }
}
