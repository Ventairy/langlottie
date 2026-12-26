part of '../lottie_generator.dart';

extension _DashPaths on _WidgetWriter {
  void _writeDashedStroke(
    LottieStroke stroke, {
    required String path,
    required String paint,
    required bool staticGeometry,
  }) {
    final key = (stroke: stroke, path: path, staticGeometry: staticGeometry);
    final name = _dashedPaths.putIfAbsent(key, () => '_dash${_dashedPaths.length}');
    final reference = staticGeometry
        ? ((stroke.dashOffset?.changes ?? false) ? '$name(frame)' : name)
        : '$name($path.computeMetrics(), frame)';
    _line('    canvas.drawPath($reference, $paint);');
  }

  void _writeDashHelpers() {
    for (final MapEntry(key: geometry, value: name) in _dashedPaths.entries) {
      final stroke = geometry.stroke;
      final lengths = stroke.dashLengths;
      final ranges = <double>[];
      var cycle = 0.0;
      for (var index = 0; index < lengths.length; index += 2) {
        final end = cycle + lengths[index];
        ranges.addAll([cycle, end]);
        cycle = end + lengths[index + 1];
      }
      final offset = stroke.dashOffset;
      final animatedOffset = offset?.changes ?? false;
      final pattern = 'const <double>[${ranges.map(_dashLiteral).join(', ')}]';
      final period = _dashLiteral(cycle);

      if (animatedOffset) _writeScalarKeyframes('${name}Offset', offset);
      if (geometry.staticGeometry && !animatedOffset) {
        final phase = _dashLiteral((offset?.initialValue ?? 0) % cycle);
        _line(
          '  static final Path $name = _buildDashes( '
          'Path(), ${geometry.path}.computeMetrics(), $pattern, $period, $phase);',
        );
        continue;
      }

      _line('  final Path ${name}Buffer = Path();');
      if (geometry.staticGeometry) {
        _line(
          '  static final List<PathMetric> ${name}Metrics = '
          '${geometry.path}.computeMetrics().toList(growable: false);',
        );
        _line('  double ${name}Phase = double.nan;');
        _line('  Path $name(double frame) {');
        _line('    final phase = ${name}Offset(frame) % $period;');
        _line('    if (phase == ${name}Phase) return ${name}Buffer;');
        _line('    ${name}Phase = phase;');
      } else {
        _line('  Path $name(Iterable<PathMetric> metrics, double frame) {');
        final phase = animatedOffset
            ? '${name}Offset(frame) % $period'
            : _dashLiteral((offset?.initialValue ?? 0) % cycle);
        _line('    final phase = $phase;');
      }
      final metrics = geometry.staticGeometry ? '${name}Metrics' : 'metrics';
      _line('    return _buildDashes(${name}Buffer..reset(), $metrics, $pattern, $period, phase);');
      _line('  }');
      _line();
    }

    _line('''
  static Path _buildDashes(
    Path result,
    Iterable<PathMetric> metrics,
    List<double> ranges,
    double period,
    double phase,
  ) {
    for (final metric in metrics) {
      final length = metric.length;
      var base = -phase;
      while (base < length) {
        for (var index = 0; index < ranges.length; index += 2) {
          final start = math.max<double>(0, base + ranges[index]);
          if (start >= length) break;
          final end = math.min(length, base + ranges[index + 1]);
          if (end > start) {
            result.addPath(metric.extractPath(start, end), Offset.zero);
          }
        }
        final next = base + period;
        if (next <= base) break;
        base = next;
      }
    }
    return result;
  }
''');
  }

  // Keep full precision so small positive intervals never round to zero.
  String _dashLiteral(double value) => value.toString().replaceFirst(RegExp(r'\.0$'), '');
}
