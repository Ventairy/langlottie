part of '../lottie_generator.dart';

extension _TextPainting on _WidgetWriter {
  void _writeTextPainterData() {
    for (final entry in plan._renderTextLayers) {
      final text = entry.layer.text;
      if (text == null) continue;
      final textParam = plan._customizations.textByLayer[entry.index]!;
      final maxLines = text.boxHeight == null ? null : (text.boxHeight! / text.lineHeight).floor().clamp(1, 1000000);
      _line('  TextPainter? _textPainter${entry.index};');
      _line('  Color? _textPainter${entry.index}Color;');
      if (text.boxHeight == null) {
        _line('  Offset _textPainter${entry.index}Offset = Offset.zero;');
      }
      _line();
      _line('  TextSpan _textSpanFor${entry.index}(Color color) {');
      _line('    return TextSpan(');
      _line('      text: overrides.${textParam.name} ?? ${_dartString(text.value)},');
      _line('      style: TextStyle(');
      _line('        color: color,');
      _line('        fontFamily: ${_dartString(text.fontFamily)},');
      _line('        fontSize: ${_fmt(text.fontSize)},');
      _line('        fontWeight: FontWeight.w${text.fontWeight},');
      if (text.italic) {
        _line('        fontStyle: FontStyle.italic,');
      }
      if (text.lineHeight != text.fontSize) {
        _line('        height: ${_fmt(text.lineHeight / text.fontSize)},');
      }
      if (text.tracking != 0) {
        _line('        letterSpacing: ${_fmt(text.tracking / 1000 * text.fontSize)},');
      }
      _line('      ),');
      _line('    );');
      _line('  }');
      _line();
      _line('  TextPainter _textPainterFor${entry.index}(Color color) {');
      _line('    final cached = _textPainter${entry.index};');
      _line('    if (cached != null) {');
      _line('      if (_textPainter${entry.index}Color != color) {');
      _line('        _textPainter${entry.index}Color = color;');
      _line('        cached.text = _textSpanFor${entry.index}(color);');
      _line('      }');
      _line('      return cached;');
      _line('    }');
      _line('    _textPainter${entry.index}Color = color;');
      _line('    final painter = TextPainter(');
      _line('      text: _textSpanFor${entry.index}(color),');
      _line('      textDirection: TextDirection.ltr,');
      _line('      textAlign: ${_textAlign(text.justification)},');
      if (maxLines != null) _line('      maxLines: $maxLines,');
      _line('    )..layout(maxWidth: ${text.boxWidth == null ? 'double.infinity' : _fmt(text.boxWidth!)});');
      if (text.boxHeight == null) {
        _line(
          '    _textPainter${entry.index}Offset = '
          'Offset(0, -painter.computeDistanceToActualBaseline(TextBaseline.alphabetic));',
        );
      }
      _line('    return _textPainter${entry.index} = painter;');
      _line('  }');
      _line();
    }
  }

  void _writeDrawText(
    _LayerEntry entry,
  ) {
    final text = entry.layer.text!;
    final color = plan._customizations.colorByTextLayer[entry.index]!;
    final defaultColor = _colorToHex((text.colorR, text.colorG, text.colorB, text.colorA));
    _line(
      '    final textColor = _dotdartApplyOpacity(overrides.${color.name} ?? const Color($defaultColor), layerOpacity);',
    );
    _line('    final textPainter = _textPainterFor${entry.index}(textColor);');
    if (text.boxWidth != null && text.boxHeight != null) {
      _line('    canvas.save();');
      _line(
        '    canvas.clipRect(const Rect.fromLTWH(0, 0, ${_fmt(text.boxWidth!)}, ${_fmt(text.boxHeight!)}));',
      );
      _line('    textPainter.paint(canvas, Offset.zero);');
      _line('    canvas.restore();');
      return;
    }
    _line('    textPainter.paint(canvas, _textPainter${entry.index}Offset);');
  }

  String _textAlign(int justification) {
    switch (justification) {
      case 0:
        return 'TextAlign.left';
      case 1:
        return 'TextAlign.right';
      case 2:
        return 'TextAlign.center';
      default:
        return 'TextAlign.left';
    }
  }
}
