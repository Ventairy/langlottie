part of '../lottie_generator.dart';

extension _PalettePlanning on LottieGenerator {
  LottieFillPalette? _paletteOf(LottieShape shape) => switch (shape) {
    LottieFill(:final palette) || LottieStroke(:final palette) => palette,
    _ => null,
  };

  _PalettePlan _planPalettes() {
    final ids = <LottieFillPalette, int>{};
    final unique = <LottieFillPalette>[];
    final shared = <int>{};
    final solidIds = <String, int>{};
    for (final entry in _renderLayers) {
      if (_isDefinitelyEmptyLayer(entry)) continue;
      for (final shape in _layerShapes(entry.layer)) {
        final palette = _paletteOf(shape);
        if (palette == null || ids.containsKey(palette)) continue;
        if (palette.geometry == null && palette.poses.length > 1) {
          final key = _solidColorFingerprint(palette);
          final existing = solidIds[key];
          if (existing != null) {
            ids[palette] = existing;
            shared.add(existing);
            continue;
          }
          solidIds[key] = unique.length;
        }
        ids[palette] = unique.length;
        unique.add(palette);
      }
    }
    return (ids: ids, unique: unique, shared: shared);
  }

  String _solidColorFingerprint(LottieFillPalette palette) {
    final key = StringBuffer();
    for (final (index, pose) in palette.poses.indexed) {
      final frame = palette.timing.keyframes[index];
      key.write((
        pose.start.single,
        pose.end.firstOrNull,
        frame.time,
        frame.hold,
        frame.outX,
        frame.outY,
        frame.inX,
        frame.inY,
      ));
    }
    return key.toString();
  }
}

typedef _PalettePlan = ({
  Map<LottieFillPalette, int> ids,
  List<LottieFillPalette> unique,
  Set<int> shared,
});
