part of 'lottie_parser.dart';

/// Converts Lottie properties into the independent scalar tracks drawn in Dart.
abstract final class _LottieProperties {
  static double constant(_Json? property, {int axis = 0, double fallback = 0}) {
    if (property == null) return fallback;
    final value = property['k']!;
    return (value is List<Object?> ? value[axis]! as num : value as num).toDouble();
  }

  static LottieAnimatedScalar position(_Json? property, {required int axis}) {
    if (property?['s'] == true || property?['s'] == 1) {
      return scalar(property!.object(axis == 0 ? 'x' : 'y'));
    }
    return scalar(property, axis: axis);
  }

  static LottieAnimatedScalar scalar(_Json? property, {int axis = 0, double fallback = 0}) {
    if (property == null || property['a'] != 1) {
      return LottieAnimatedScalar(
        animated: false,
        staticValue: constant(property, axis: axis, fallback: fallback),
      );
    }

    final frames = property.objects('k');
    final keys = <LottieScalarKeyframe>[];
    for (final (index, frame) in frames.indexed) {
      final start = frame['s']! as List<Object?>;
      final end = frame['e'] as List<Object?>?;
      keys.add(
        keyframe(
          frames,
          index: index,
          axis: axis,
          start: (start[axis]! as num).toDouble(),
          end: (end?[axis] as num?)?.toDouble(),
        ),
      );
    }
    return LottieAnimatedScalar(animated: true, keyframes: List.unmodifiable(keys));
  }

  /// Scalar, color and path tracks share the same timing and hold semantics.
  static LottieScalarKeyframe keyframe(
    List<_Json> frames, {
    required int index,
    required double start,
    double? end,
    int axis = 0,
  }) {
    final frame = frames[index];
    final next = index + 1 < frames.length ? frames[index + 1] : null;
    final outgoing = frame.object('o');
    final incoming = frame.object('i') ?? next?.object('i');
    // Spatial paths ease distance, so both axes use one timing curve.
    final motion = frame['llMotion'] as List<Object?>?;
    final channel = motion == null ? axis : 0;
    return LottieScalarKeyframe(
      time: frame.number('t').toDouble(),
      start: start,
      end: end,
      outX: _handle(outgoing?['x'], channel),
      outY: _handle(outgoing?['y'], channel),
      inX: _handle(incoming?['x'], channel),
      inY: _handle(incoming?['y'], channel),
      hold: frame['h'] == 1,
      motionSamples: motion == null ? const [] : numbers(motion[axis]),
    );
  }

  static double? _handle(Object? raw, int axis) {
    if (raw is! List<Object?>) return (raw as num?)?.toDouble();
    return (raw[raw.length == 1 ? 0 : axis]! as num).toDouble();
  }

  static List<double> numbers(Object? raw) {
    return List.unmodifiable([for (final value in raw! as List<Object?>) (value! as num).toDouble()]);
  }
}
