part of '../lottie_generator.dart';

extension _HoldFilter on _WidgetWriter {
  void _writeHoldFilter() {
    _line('''
  @override
  void addListener(VoidCallback listener) {
    if (!hasListeners) _animationProgress.addListener(_advance);
    super.addListener(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (!hasListeners) _animationProgress.removeListener(_advance);
  }

  void _advance() {
    final next = _animationProgress.value.clamp(0.0, 1.0);
    if (next == _lastPaintedProgress) return;
    final end = _stillUntil(math.min(_lastPaintedProgress, next));
    if (end == 1 || math.max(_lastPaintedProgress, next) < end) {
      // Preserve time when an external driver hands playback back to us.
      _lastPaintedProgress = next;
      return;
    }
    notifyListeners();
  }
''');
    final holds = plan._holds;
    if (holds.length <= 4) {
      _line('  static double _stillUntil(double progress) {');
      for (final span in holds) {
        final condition = [
          if (span.start > 0) 'progress >= ${span.start}',
          if (span.end < 1) 'progress < ${span.end}',
        ].join(' && ');
        _line('    if ($condition) { return ${span.end}; }');
      }
      _line('    return 0;');
      _line('  }');
    } else {
      _line('  static const _holds = <double>[');
      for (final span in holds) {
        _line('    ${span.start}, ${span.end},');
      }
      _line('  ];');
      _line('''
  static double _stillUntil(double progress) {
    var low = 0;
    var high = _holds.length ~/ 2;
    while (low < high) {
      final mid = (low + high) >>> 1;
      if (_holds[mid * 2] <= progress) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    if (low == 0) return 0;
    final end = _holds[low * 2 - 1];
    return progress < end || end == 1 ? end : 0;
  }''');
    }
    _line();
  }
}
