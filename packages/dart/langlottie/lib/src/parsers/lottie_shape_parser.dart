part of 'lottie_parser.dart';

/// Builds the shape hierarchy in source order. The core has already checked
/// paint ownership and which modifiers can be represented together.
abstract final class _LottieShapeParser {
  static LottieGroup group(List<_Json> source, {String name = ''}) {
    final items = <LottieShape>[];
    LottieRepeater? repeater;
    for (final item in source) {
      if (item['ty'] == 'rp') {
        repeater = _repeater(item);
      } else {
        items.add(_shape(item));
      }
    }
    return LottieGroup(name: name, items: List.unmodifiable(items), repeater: repeater);
  }

  static LottieShape _shape(_Json shape) {
    return switch (shape['ty']) {
      'gr' => group(shape.objects('it'), name: shape['nm'] as String? ?? ''),
      'sh' => _LottiePathParser.parse(shape['ks']! as _Json, direction: shape['d'] as int? ?? 1),
      'rc' || 'el' => _primitive(shape),
      'fl' || 'gf' => _LottiePaintParser.fill(shape),
      'st' => _LottiePaintParser.stroke(shape),
      'tm' => LottieTrimPath(
        start: _LottieProperties.scalar(shape.object('s')),
        end: _LottieProperties.scalar(shape.object('e')),
        offset: _LottieProperties.scalar(shape.object('o')),
        mode: LottieTrimPathMode.fromValue(shape['m'] as int? ?? 1)!,
      ),
      'tr' => _transform(shape),
      final type => throw StateError('Unexpected shape type in the compiler output: $type'),
    };
  }

  static LottieRepeater _repeater(_Json raw) {
    final transform = raw['tr']! as _Json;
    final position = transform.object('p');
    return (
      copies: _LottieProperties.constant(raw.object('c'), fallback: 1).toInt(),
      dx: _LottieProperties.constant(position),
      dy: _LottieProperties.constant(position, axis: 1),
      startOpacity: _LottieProperties.constant(transform.object('so'), fallback: 100) / 100,
      endOpacity: _LottieProperties.constant(transform.object('eo'), fallback: 100) / 100,
    );
  }

  static LottieShape _primitive(_Json shape) {
    final direction = shape['d'] as int? ?? 1;
    final position = shape.object('p');
    final size = shape.object('s');
    final x = _LottieProperties.position(position, axis: 0);
    final y = _LottieProperties.position(position, axis: 1);
    final width = _LottieProperties.scalar(size);
    final height = _LottieProperties.scalar(size, axis: 1);
    if (shape['ty'] == 'el') {
      return LottieEllipse(
        positionX: x.initialValue,
        positionY: y.initialValue,
        width: width.initialValue,
        height: height.initialValue,
        animatedWidth: width.changes ? width : null,
        animatedHeight: height.changes ? height : null,
        direction: direction,
      );
    }
    return LottieRect(
      positionX: x.initialValue,
      positionY: y.initialValue,
      animatedPositionX: x.changes ? x : null,
      animatedPositionY: y.changes ? y : null,
      width: width.initialValue,
      height: height.initialValue,
      animatedWidth: width.changes ? width : null,
      animatedHeight: height.changes ? height : null,
      cornerRadius: _LottieProperties.constant(shape.object('r')),
      direction: direction,
    );
  }

  static LottieGroupTransform _transform(_Json raw) {
    final position = raw.object('p');
    final anchor = raw.object('a');
    final scale = raw.object('s');
    final x = _LottieProperties.position(position, axis: 0);
    final y = _LottieProperties.position(position, axis: 1);
    final scaleX = _LottieProperties.scalar(scale, fallback: 100);
    final scaleY = _LottieProperties.scalar(scale, axis: 1, fallback: 100);
    final rotation = _LottieProperties.scalar(raw.object('r'));
    return LottieGroupTransform(
      positionX: x.staticValue,
      positionY: y.staticValue,
      animatedPositionX: x.animated ? x : null,
      animatedPositionY: y.animated ? y : null,
      anchorX: _LottieProperties.constant(anchor),
      anchorY: _LottieProperties.constant(anchor, axis: 1),
      scaleX: scaleX.initialValue,
      scaleY: scaleY.initialValue,
      rotation: rotation.initialValue,
      animatedScaleX: scaleX.changes ? scaleX : null,
      animatedScaleY: scaleY.changes ? scaleY : null,
      animatedRotation: rotation.changes ? rotation : null,
      opacity: _LottieProperties.constant(raw.object('o'), fallback: 100),
    );
  }
}
