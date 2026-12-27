part of '../lottie_generator.dart';

typedef _StrokeBend = ({
  _Point corner,
  double rotation,
  bool reflected,
  double radius,
  double head,
  double tail,
  List<double> stops,
  List<LottieStroke> strokes,
});

extension _StrokeBendPlanning on _WidgetWriter {
  // Drawing a stack of variable-width strokes can rasterize a fresh mask
  // per width. Recognize a tangent quarter-circle between two straight legs
  // before sharing their outline. Other curves keep the measured path.
  _StrokeBend? _planStrokeBend(_GroupParts group) {
    if (_bends.length >= 4) return null;
    final path = group.shapes.singleOrNull;
    final trim = group.trim!;
    if (path is! LottiePath ||
        path.closed ||
        path.vertices.length != 4 ||
        path.hasAnimatedGeometry ||
        group.paints.any((s) => s is! LottieStroke || s.lineCap != 2 || s.dashLengths.isNotEmpty) ||
        trim.start.changes ||
        trim.start.initialValue != 0 ||
        trim.offset.changes ||
        trim.offset.initialValue != 0 ||
        !trim.end.changes) {
      return null;
    }
    final contour = _measureContour(path);
    if (contour == null) return null;
    _Point point(int i) => (x: contour.points[i * 2], y: contour.points[i * 2 + 1]);
    if (point(0) != point(1) || point(2) != point(3) || point(6) != point(7) || point(8) != point(9)) {
      return null;
    }

    final origin = point(3);
    final head = origin - point(0);
    final bend = point(6) - origin;
    final tail = point(9) - point(6);
    final radius = bend.length / math.sqrt2;
    if (radius < .5 || radius > 12 || head.length < .5 || tail.length < .5) return null;
    final axis = head * (1 / head.length);
    final reflected = axis.x * bend.y < axis.y * bend.x;
    final normal = reflected ? (x: axis.y, y: -axis.x) : (x: -axis.y, y: axis.x);
    bool matches(int i, double x, double y) => (point(i) - origin - axis * x - normal * y).length <= .004;

    // Standard cubic approximation of a quarter-circle. The control
    // tolerance includes rounding by the exporter.
    final handle = radius * 4 * (math.sqrt2 - 1) / 3;
    if (!matches(4, handle, 0) ||
        !matches(5, radius, radius - handle) ||
        !matches(6, radius, radius) ||
        !matches(9, radius, radius + tail.length)) {
      return null;
    }

    final k = contour.knots;
    final length = k[k.length - 2];
    final stops = <double>[
      for (var i = 0; i < k.length; i += 2)
        if (k[i + 1] >= 2) ...[100 * (k[i] / length), k[i + 1] - 2],
    ];
    return (
      corner: origin,
      rotation: head.angle,
      reflected: reflected,
      radius: radius,
      head: head.length,
      tail: tail.length,
      stops: stops,
      strokes: group.paints.cast<LottieStroke>(),
    );
  }
}
