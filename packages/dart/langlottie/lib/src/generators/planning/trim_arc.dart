part of '../lottie_generator.dart';

typedef _TrimArc = ({_Point center, double radius, List<double> stops});

extension _TrimArcPlanning on _WidgetWriter {
  // A gently curving, round-ended stroke can often be drawn natively with
  // drawArc. Only accept a fit with a bounded *continuous* centerline error.
  _TrimArc? _fitTrimArc(_GroupParts parts) {
    final trim = parts.trim!;
    final stroke = parts.stroke;
    final path = parts.shapes.singleOrNull;
    if (path is! LottiePath ||
        path.hasAnimatedGeometry ||
        path.closed ||
        path.vertices.length != 2 ||
        parts.paints.length != 1 ||
        stroke == null ||
        stroke.animatedWidth != null ||
        stroke.animatedOpacity != null ||
        stroke.dashLengths.isNotEmpty ||
        stroke.lineCap != 2 ||
        trim.offset.changes ||
        trim.offset.initialValue != 0 ||
        (!trim.start.changes && !trim.end.changes)) {
      return null;
    }

    final contour = _measureContour(path);
    if (contour == null) return null;
    final cubic = (points: contour.points, base: 0);
    final at = cubic.at;
    final handle = cubic.handle;
    final start = at(0);
    final mid = at(.5) - start;
    final end = at(1) - start;
    final determinant = 2 * (mid.x * end.y - mid.y * end.x);
    if (determinant.abs() < .001) return null;
    final center = (
      x: start.x + (mid.squared * end.y - end.squared * mid.y) / determinant,
      y: start.y + (end.squared * mid.x - mid.squared * end.x) / determinant,
    );
    final radius = (start - center).length;
    if (!radius.isFinite || radius < stroke.width || radius > 4096) return null;

    final initial = (start - center).angle;
    final stops = <double>[0, initial];
    final total = contour.knots[contour.knots.length - 2];
    bool fit(double u, double v, double from, double to, int depth) {
      if (depth > 8 || stops.length > 256) return false;
      final p = at(u);
      final q = at(v);
      final next = (q - center).angle;
      final sweep = (next - stops.last + math.pi) % (2 * math.pi) - math.pi;
      // The cubic stays inside its control hull. Subtract the linear chord
      // in Bernstein form to bound the parameterized distance to the chord.
      final step = v - u;
      final chord = (q - p) * (1 / 3);
      final curveError = math.max((handle(u) * step - chord).length, (chord - handle(v) * step).length);
      final endpointError = math.max(((p - center).length - radius).abs(), ((q - center).length - radius).abs());
      // Linear interpolation error on the circle is at most max(|f''|)/8.
      final error = curveError + endpointError + radius * sweep * sweep / 8;
      if (error > .05) {
        if (endpointError > .05) return false;
        final middle = (u + v) / 2;
        final distance = (from + to) / 2;
        return fit(u, middle, from, distance, depth + 1) && fit(middle, v, distance, to, depth + 1);
      }
      if (sweep * determinant <= 0) return false;
      stops.addAll([100 * (to / total), stops.last + sweep]);
      return true;
    }

    final k = contour.knots;
    for (var i = 2; i < k.length; i += 2) {
      if (!fit(k[i - 1], k[i + 1], k[i - 2], k[i], 0)) return null;
    }
    if ((stops.last - initial).abs() > math.pi) return null;
    return (center: center, radius: radius, stops: stops);
  }
}
