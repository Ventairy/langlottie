part of 'lottie_shape.dart';

/// A Bézier path shape (`ty: "sh"`).
final class LottiePath extends LottieShape {
  const LottiePath({
    required this.vertices,
    required this.inTangents,
    required this.outTangents,
    required this.closed,
    this.direction = 1,
    this.keyframes = const [],
  });

  /// Vertex positions, each as `[x, y]`.
  final List<List<double>> vertices;

  /// Incoming tangent handles, each as `[x, y]`.
  final List<List<double>> inTangents;

  /// Outgoing tangent handles, each as `[x, y]`.
  final List<List<double>> outTangents;

  /// Whether the path is closed (`c: true`).
  final bool closed;

  /// Drawing direction: 1 = normal, 3 = reversed.
  final int direction;

  /// Normalized geometry keyframes, or an empty list for a static path.
  final List<LottiePathKeyframe> keyframes;

  /// Whether the timeline can change the visible geometry.
  bool get hasAnimatedGeometry =>
      keyframes.length > 1 &&
      keyframes.any(
        (frame) => !hasSameGeometry(frame.start) || (!frame.timing.hold && !hasSameGeometry(frame.end)),
      );

  /// Whether another pose has exactly the same vertices and relative handles.
  bool hasSameGeometry(LottiePath other) {
    if (closed != other.closed || vertices.length != other.vertices.length) return false;
    for (var index = 0; index < vertices.length; index++) {
      for (var axis = 0; axis < 2; axis++) {
        if (vertices[index][axis] != other.vertices[index][axis] ||
            inTangents[index][axis] != other.inTangents[index][axis] ||
            outTangents[index][axis] != other.outTangents[index][axis]) {
          return false;
        }
      }
    }
    return true;
  }
}
