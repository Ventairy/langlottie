part of 'lottie_parser.dart';

/// Masks and shape paths use the same local vertices and relative handles.
abstract final class _LottiePathParser {
  static LottiePath parse(_Json property, {int direction = 1}) {
    if (property['a'] != 1) return _geometry(property['k']! as _Json, direction: direction);

    final frames = property.objects('k');
    final poses = <LottiePath>[];
    for (final (index, frame) in frames.indexed) {
      // Older exports store the last pose on the preceding segment. A terminal
      // hold without an end pose reuses the previous geometry.
      final values = (frame['s'] ?? frames[index - 1]['e']) as List<Object?>?;
      poses.add(values == null ? poses.last : _geometry(values.single! as _Json, direction: direction));
    }
    final first = poses.first;
    return LottiePath(
      vertices: first.vertices,
      inTangents: first.inTangents,
      outTangents: first.outTangents,
      closed: first.closed,
      direction: direction,
      keyframes: List.unmodifiable([
        for (final (index, pose) in poses.indexed)
          LottiePathKeyframe(
            start: pose,
            end: index + 1 < poses.length ? poses[index + 1] : pose,
            timing: _LottieProperties.keyframe(frames, index: index, start: 0, end: 1),
          ),
      ]),
    );
  }

  static LottiePath _geometry(_Json shape, {required int direction}) {
    List<List<double>> points(String key) => List.unmodifiable(
      (shape[key]! as List<Object?>).map(_LottieProperties.numbers),
    );
    return LottiePath(
      vertices: points('v'),
      inTangents: points('i'),
      outTangents: points('o'),
      closed: shape['c'] as bool? ?? false,
      direction: direction,
    );
  }
}
