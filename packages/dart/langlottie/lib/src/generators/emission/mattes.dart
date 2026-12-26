part of '../lottie_generator.dart';

extension _MatteCompositing on _WidgetWriter {
  void _writeLayerStack({
    required String? compositionId,
    required String frame,
    required String opacity,
    _LottieRenderMode renderMode = _LottieRenderMode.normal,
  }) {
    final entries = plan._stack(compositionId);
    for (var index = entries.length - 1; index >= 0; index--) {
      final target = entries[index];
      final matte = target.layer.matte;
      if (matte == LottieMatte.none) {
        _writeLayerCall(
          target,
          frame: frame,
          opacity: opacity,
          renderMode: renderMode,
        );
        continue;
      }
      final source = entries[--index];
      if (plan._isDefinitelyEmptyLayer(target)) continue;
      if (plan._isDefinitelyEmptyLayer(source) || plan._matteVisibilityNeverOverlaps(target, source)) {
        if (matte == LottieMatte.invertedAlpha) {
          _writeLayerResult(
            target,
            frame: frame,
            opacity: opacity,
            renderMode: renderMode,
            indent: '    ',
          );
        }
        continue;
      }
      _writeMattePair(
        target: target,
        source: source,
        matte: matte,
        frame: frame,
        opacity: opacity,
        renderMode: renderMode,
      );
    }
  }

  void _writeMattePair({
    required _LayerEntry target,
    required _LayerEntry source,
    required LottieMatte matte,
    required String frame,
    required String opacity,
    required _LottieRenderMode renderMode,
  }) {
    final targetVisible = plan._visibilityCondition(target, frame);
    final sourceVisible = targetVisible != null && plan._visibilityRangeContains(source, target)
        ? null
        : plan._visibilityCondition(source, frame);
    final indent = targetVisible == null ? '    ' : '      ';
    if (targetVisible != null) _line('    if ($targetVisible) {');
    if (sourceVisible != null) _line('${indent}if ($sourceVisible) {');
    _writeActiveMattePair(
      target: target,
      source: source,
      matte: matte,
      frame: frame,
      opacity: opacity,
      renderMode: renderMode,
      indent: sourceVisible == null ? indent : '$indent  ',
    );
    if (sourceVisible != null) {
      if (matte == LottieMatte.invertedAlpha) {
        _line('$indent} else {');
        _writeLayerResult(
          target,
          frame: frame,
          opacity: opacity,
          renderMode: renderMode,
          indent: '$indent  ',
        );
      }
      _line('$indent}');
    }
    if (targetVisible != null) _line('    }');
  }

  void _writeActiveMattePair({
    required _LayerEntry target,
    required _LayerEntry source,
    required LottieMatte matte,
    required String frame,
    required String opacity,
    required _LottieRenderMode renderMode,
    required String indent,
  }) {
    final bounds = 'matteBounds${target.index}';
    final paint = renderMode == _LottieRenderMode.erase ? '_invertedAlphaPaint' : '_matteContentPaint';
    _line('${indent}final $bounds = canvas.getLocalClipBounds();');
    _line('${indent}canvas.saveLayer($bounds, $paint);');
    _writeLayerCall(target, frame: frame, opacity: opacity, indent: indent);

    // An isolated source needs its own layer so all its shapes are blended as one.
    final eraseDirectly = matte == LottieMatte.invertedAlpha && _mattes.eraseEntries.contains(source);
    if (!eraseDirectly) _line('${indent}canvas.saveLayer($bounds, _${matte.name}Paint);');
    _writeLayerCall(
      source,
      frame: frame,
      opacity: '1',
      renderMode: eraseDirectly ? _LottieRenderMode.erase : _LottieRenderMode.normal,
      indent: indent,
    );
    if (!eraseDirectly) _line('${indent}canvas.restore();');
    _line('${indent}canvas.restore();');
  }

  void _writeLayerResult(
    _LayerEntry entry, {
    required String frame,
    required String opacity,
    required _LottieRenderMode renderMode,
    required String indent,
  }) {
    final isolate = renderMode == _LottieRenderMode.erase && !_mattes.eraseEntries.contains(entry);
    if (isolate) {
      final bounds = 'matteBounds${entry.index}';
      _line('${indent}final $bounds = canvas.getLocalClipBounds();');
      _line('${indent}canvas.saveLayer($bounds, _invertedAlphaPaint);');
    }
    _writeLayerCall(
      entry,
      frame: frame,
      opacity: opacity,
      renderMode: isolate ? _LottieRenderMode.normal : renderMode,
      indent: indent,
    );
    if (isolate) _line('${indent}canvas.restore();');
  }

  void _writeLayerCall(
    _LayerEntry entry, {
    required String frame,
    required String opacity,
    _LottieRenderMode renderMode = _LottieRenderMode.normal,
    String indent = '    ',
  }) {
    if (plan._isDefinitelyEmptyLayer(entry)) return;
    if (renderMode == _LottieRenderMode.erase && !_mattes.eraseEntries.contains(entry)) {
      throw StateError('Layer ${entry.index} cannot use direct inverted-matte rendering.');
    }
    final method = _drawMethodName(entry, renderMode: renderMode);
    _line('${indent}_$method(canvas, $frame, $opacity);');
  }
}
