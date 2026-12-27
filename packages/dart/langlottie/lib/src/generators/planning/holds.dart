part of '../lottie_generator.dart';

typedef _Interval = ({double start, double end});

extension _HoldPlanning on LottieGenerator {
  // Motion is continuous in Flutter. Only skip a repaint when *every*
  // property is constant over the whole interval. Sampling at whole frames
  // would miss subframe motion, direction changes and external seeks.
  List<_Interval> _findHolds() {
    final changes = <_Interval>[];
    final first = animation.inPoint.toDouble();
    final last = animation.outPoint.toDouble();

    // Each reference may play the same child on a different clock. Stop
    // planning rather than expanding an unbounded tree of shared precomps.
    var remaining = 16384;
    bool visit(String? id, double origin, double scale) {
      for (final entry in _stack(id)) {
        if (--remaining < 0) return false;
        final layer = entry.layer;
        if (layer.outPoint > layer.inPoint) {
          // Visibility switches even if the artwork is otherwise constant.
          for (final time in [layer.inPoint, layer.outPoint]) {
            final boundary = origin + time * scale;
            changes.add((start: boundary, end: boundary));
          }
        }
        for (final property in _properties(layer)) {
          if (property == null || !property.animated) continue;
          final keys = property.keyframes;
          for (var i = 1; i < keys.length; i++) {
            if (--remaining < 0) return false;
            final from = keys[i - 1];
            final to = keys[i];
            final end = origin + math.max(to.time, _emitted(to.time)) * scale;
            // A held value can jump at its next key, even for a path whose
            // numeric timing values happen to be identical.
            final time = from._constantUntil(to) ? to.time : from.time;
            final start = origin + math.min(time, _emitted(time)) * scale;
            if (end < first || start >= last) continue;
            if (start <= first && end >= last) return false;
            changes.add((start: start, end: end));
          }
        }
        if (layer.referenceId case final child?) {
          if (layer.stretch <= 0 ||
              layer.startTime != _emitted(layer.startTime) ||
              layer.stretch != _emitted(layer.stretch)) {
            return false;
          }
          if (!visit(child, origin + layer.startTime * scale, scale * layer.stretch)) return false;
        }
      }
      return true;
    }

    if (!visit(null, 0, 1)) return const [];
    changes.sort((a, b) => a.start.compareTo(b.start));
    final holds = <_Interval>[];
    var cursor = first;
    void gap(double until) {
      if (until <= cursor) return;
      // Avoid additional branches for gaps shorter than two source frames.
      if (until - cursor < 2 && (cursor > first || until < last)) return;
      final start = (cursor - first) / animation.totalFrames;
      final end = (until - first) / animation.totalFrames;
      holds.add((start: start, end: end));
    }

    for (final change in changes) {
      if (change.start >= last) break;
      gap(change.start);
      cursor = math.max(cursor, change.end);
      if (cursor >= last) break;
    }
    gap(last);
    return holds;
  }

  // Scalar key times use four decimals, paths and colors can use more.
  double _emitted(double value) => double.parse(value.toStringAsFixed(4));
}
