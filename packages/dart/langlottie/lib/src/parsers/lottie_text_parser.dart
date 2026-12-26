part of 'lottie_parser.dart';

/// Resolves the document's font names once across all precompositions.
final class _LottieTextParser {
  _LottieTextParser(_Json? fonts) {
    if (fonts == null) return;
    for (final font in fonts.objects('list')) {
      final style = (font['fStyle'] as String? ?? '').toLowerCase();
      _fonts[font['fName']! as String] = (
        family: font['fFamily']! as String,
        weight: _fontWeight(style),
        italic: style.contains('italic'),
      );
    }
  }

  final _fonts = <String, ({String family, int weight, bool italic})>{};

  LottieText parse(_Json text) {
    final frame = text.object('d')!.objects('k').single;
    final style = frame['s']! as _Json;
    final name = style['f']! as String;
    final font = _fonts[name];
    final size = style.number('s').toDouble();
    final color = _LottieProperties.numbers(style['fc']);
    final box = style['sz'] == null ? null : _LottieProperties.numbers(style['sz']);
    return LottieText(
      value: style['t']! as String,
      fontFamily: font?.family ?? name,
      fontWeight: font?.weight ?? 400,
      italic: font?.italic ?? false,
      fontSize: size,
      lineHeight: (style['lh'] as num?)?.toDouble() ?? size,
      tracking: (style['tr'] as num?)?.toDouble() ?? 0,
      justification: (style['j'] as num?)?.toInt() ?? 0,
      colorR: color[0],
      colorG: color[1],
      colorB: color[2],
      colorA: color.length > 3 ? color[3] : 1,
      boxWidth: box?[0],
      boxHeight: box?[1],
    );
  }

  static int _fontWeight(String style) {
    if (style.contains('thin')) return 100;
    if (style.contains('extralight') || style.contains('ultralight')) return 200;
    if (style.contains('light')) return 300;
    if (style.contains('medium')) return 500;
    if (style.contains('semibold') || style.contains('demibold')) return 600;
    if (style.contains('extrabold') || style.contains('ultrabold')) return 800;
    if (style.contains('bold')) return 700;
    if (style.contains('black') || style.contains('heavy')) return 900;
    return 400;
  }
}
