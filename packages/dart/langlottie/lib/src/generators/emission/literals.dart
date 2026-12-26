part of '../lottie_generator.dart';

extension _DartLiterals on _WidgetWriter {
  String _dartString(String value) {
    final hasSourceLineBreak = value.runes.any(
      (rune) => rune == 0x0a || rune == 0x0d || rune == 0x2028 || rune == 0x2029,
    );
    if (value.contains(r'$') && !value.contains("'") && !hasSourceLineBreak) {
      return "r'$value'";
    }
    if (value.contains(r'$') && !value.contains('"') && !hasSourceLineBreak) {
      return 'r"$value"';
    }
    final escaped = StringBuffer("'");
    for (final rune in value.runes) {
      if (rune == 0x5c) {
        escaped.write(r'\\');
      } else if (rune == 0x27) {
        escaped.write(r"\'");
      } else if (rune == 0x24) {
        escaped.write(r'\$');
      } else if (rune < 0x20 || rune == 0x7f || rune == 0x2028 || rune == 0x2029) {
        if (rune <= 0xffff) {
          escaped.write('\\u${rune.toRadixString(16).padLeft(4, '0')}');
        } else {
          escaped.write('\\u{${rune.toRadixString(16)}}');
        }
      } else {
        escaped.writeCharCode(rune);
      }
    }
    escaped.write("'");
    return escaped.toString();
  }

  String _dartDocText(String value) {
    return value.replaceAll(RegExp(r'\s+'), ' ').replaceAll('`', r'\`').trim();
  }

  String _offset({required double x, required double y}) {
    if (x == 0 && y == 0) return 'Offset.zero';
    return 'const Offset(${_fmt(x)}, ${_fmt(y)})';
  }

  String _fmt(double v) {
    if (v == v.roundToDouble() && v.abs() < 1e10) {
      return v.toInt().toString();
    }
    return v.toStringAsFixed(4).replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '');
  }

  String _staticOrZero(LottieAnimatedScalar? anim) {
    if (anim?.changes ?? false) return '0';
    return _fmt(anim?.initialValue ?? 0);
  }

  String _staticScaleOrOne(LottieAnimatedScalar? anim) {
    if (anim?.changes ?? false) return '1';
    return _fmt((anim?.initialValue ?? 100) / 100);
  }
}
