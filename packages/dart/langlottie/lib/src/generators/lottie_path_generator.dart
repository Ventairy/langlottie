import '../models/lottie_keyframe.dart';
import '../models/lottie_shape.dart';

/// Emits specialized arithmetic and reusable storage for one animated path.
class LottiePathGenerator {
  const LottiePathGenerator();

  /// Writes a path evaluator named [name] that accepts composition-local frames.
  ///
  /// Set [straightStroke] only for strokes with zero handles in every pose.
  /// Keep the original verbs for fills so their edge coverage stays unchanged.
  /// Set [trackRevision] when another cached path depends on this geometry.
  void write(
    StringBuffer output, {
    required String name,
    required LottiePath path,
    required String Function(LottieScalarKeyframe) easing,
    bool trackRevision = false,
    bool straightStroke = false,
  }) {
    output
      ..writeln('  final Path ${name}Value = Path();')
      ..writeln('  double ${name}Frame = double.nan;')
      ..writeln('  double ${name}T = double.nan;')
      ..writeln('  int ${name}Segment = -1;');
    if (trackRevision) output.writeln('  int ${name}Revision = 0;');
    output
      ..writeln()
      ..writeln('  Path $name(double frame) {')
      ..writeln('    if (frame == ${name}Frame) return ${name}Value;')
      ..writeln('    ${name}Frame = frame;');

    final frames = path.keyframes;
    for (final (index, current) in frames.indexed) {
      final nextTime = index + 1 < frames.length ? frames[index + 1].timing.time : null;
      if (nextTime != null) output.writeln('    if (frame < ${_number(nextTime)}) {');

      final constant = nextTime == null || current.timing.hold || current.start.hasSameGeometry(current.end);
      if (constant) {
        output.writeln('      const t = 0.0;');
      } else {
        _writeProgress(output, start: current.timing.time, end: nextTime, first: index == 0);
        output.writeln('      final t = ${easing(current.timing)};');
      }

      // Frames within a hold can share a path even when their timestamps differ.
      output
        ..writeln('      if (${name}Segment == $index && ${name}T == t) {')
        ..writeln('        return ${name}Value;')
        ..writeln('      }')
        ..writeln('      ${name}Segment = $index;')
        ..writeln('      ${name}T = t;');
      if (trackRevision) output.writeln('      ${name}Revision++;');
      output
        ..writeln('      ${name}Value')
        ..writeln('        ..reset()');
      _writeGeometry(output, current.start, constant ? current.start : current.end, straightStroke: straightStroke);
      if (path.closed) output.writeln('        ..close()');
      output
        ..writeln('      ;')
        ..writeln('      return ${name}Value;');
      if (nextTime != null) output.writeln('    }');
    }
    output
      ..writeln('  }')
      ..writeln();
  }

  void _writeProgress(StringBuffer output, {required double start, required double end, required bool first}) {
    final offset = start == 0 ? 'frame' : '(frame - ${_number(start)})';
    final expression = '$offset / ${_number(end - start)}';
    if (!first) {
      output.writeln('      final progress = $expression;');
      return;
    }
    // The first pose also covers the time before the first keyframe.
    output
      ..writeln('      var progress = 0.0;')
      ..writeln('      if (frame > ${_number(start)}) progress = $expression;');
  }

  void _writeGeometry(StringBuffer output, LottiePath start, LottiePath end, {required bool straightStroke}) {
    // Lottie stores handles relative to their vertices. Flutter needs absolute control points.
    String point(int index, {List<double>? startHandle, List<double>? endHandle}) {
      String axis(int i) => _coordinate(
        start: start.vertices[index][i] + (startHandle?[i] ?? 0),
        end: end.vertices[index][i] + (endHandle?[i] ?? 0),
      );
      return '${axis(0)}, ${axis(1)}';
    }

    output.writeln('        ..moveTo(${point(0)})');
    final count = start.vertices.length;
    final segments = start.closed ? count : count - 1;
    for (var index = 0; index < segments; index++) {
      final next = (index + 1) % count;
      final destination = point(next);
      if (straightStroke) {
        output.writeln('        ..lineTo($destination)');
        continue;
      }
      final outgoing = point(index, startHandle: start.outTangents[index], endHandle: end.outTangents[index]);
      final incoming = point(next, startHandle: start.inTangents[next], endHandle: end.inTangents[next]);
      output.writeln('        ..cubicTo($outgoing, $incoming, $destination)');
    }
  }

  String _coordinate({required double start, required double end}) {
    if (start == end) return _number(start);
    final delta = end - start;
    final product = delta.abs() == 1 ? 't' : '${_number(delta.abs())} * t';
    if (start == 0) return delta < 0 ? '-$product' : product;
    return '${_number(start)} ${delta < 0 ? '-' : '+'} $product';
  }

  String _number(double number) {
    if (number == number.roundToDouble() && number.abs() < 1e10) return number.toInt().toString();
    return number.toString();
  }
}
