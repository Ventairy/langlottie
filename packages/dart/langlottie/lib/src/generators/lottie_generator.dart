import 'dart:math' as math;

import '../models/lottie_animation.dart';
import '../models/lottie_fill_palette.dart';
import '../models/lottie_keyframe.dart';
import '../models/lottie_layer.dart';
import '../models/lottie_shape.dart';
import 'lottie_path_generator.dart';
import 'widget_parameter.dart';

part 'emission/compound_paths.dart';
part 'emission/cutouts.dart';
part 'emission/cutout_texture.dart';
part 'emission/dash_atlas.dart';
part 'emission/dashes.dart';
part 'emission/dash_segments.dart';
part 'emission/fixed_layers.dart';
part 'emission/gradient_matte.dart';
part 'emission/groups.dart';
part 'emission/hierarchy.dart';
part 'emission/hierarchy_paths.dart';
part 'emission/holds.dart';
part 'emission/keyframes.dart';
part 'emission/layers.dart';
part 'emission/literals.dart';
part 'emission/mattes.dart';
part 'emission/morph.dart';
part 'emission/painter.dart';
part 'emission/paints.dart';
part 'emission/palettes.dart';
part 'emission/paths.dart';
part 'emission/path_texture.dart';
part 'emission/primitives.dart';
part 'emission/rotation_mask.dart';
part 'emission/stroke_bend.dart';
part 'emission/stroke_strip.dart';
part 'emission/text.dart';
part 'emission/textures.dart';
part 'emission/trim.dart';
part 'emission/trim_arc.dart';
part 'emission/trim_line.dart';
part 'emission/widget.dart';
part 'emission/widget_writer.dart';
part 'lottie_generator_enums.dart';
part 'planning/curves.dart';
part 'planning/cutouts.dart';
part 'planning/dash_atlas.dart';
part 'planning/fixed_layers.dart';
part 'planning/gradient_matte.dart';
part 'planning/contour.dart';
part 'planning/hierarchy.dart';
part 'planning/holds.dart';
part 'planning/layers.dart';
part 'planning/mattes.dart';
part 'planning/morph.dart';
part 'planning/palettes.dart';
part 'planning/parameters.dart';
part 'planning/path_texture.dart';
part 'planning/resources.dart';
part 'planning/shapes.dart';
part 'planning/stroke_bend.dart';
part 'planning/stroke_strip.dart';
part 'planning/trim_arc.dart';

/// Plans reusable drawing operations for one widget, then emits Flutter source.
///
/// Planning works on the validated animation without generating any Dart code.
/// Emission happens once, even if a caller asks about imports before the source.
final class LottieGenerator {
  LottieGenerator(this.animation, this.sourcePath, {required this.widgetClassName});

  /// The parsed animation.
  final LottieAnimation animation;

  /// Original asset path used for documentation.
  final String sourcePath;

  /// Dart class name provided by the caller.
  final String widgetClassName;

  /// Shared constructor and accessor parameter metadata.
  late final List<WidgetParameter> params = List.unmodifiable(_parameters());

  /// Whether the painter uses shared, bounded raster storage.
  bool get requiresLottieBackdrop => _output.backdrop;

  /// Whether the painter uses a gradient.
  late final bool requiresGradient = _palettes.unique.any((palette) => palette.geometry != null);

  /// Whether the painter checks for Impeller before scaling small strokes.
  bool get requiresImageFilter => _output.imageFilter;

  /// Whether the painter uses path metrics to trim or dash strokes.
  bool get requiresPathMetrics => _output.pathMetrics;

  /// Whether the painter uses typed buffers for geometry.
  bool get requiresTypedData => _output.typedData;

  /// Source for the widget, state and painter without library imports.
  String generateWidgetClass() => _output.source;

  late final _WidgetSource _output = _WidgetWriter(this).generate();

  // Keep numbering stable across precompositions, even if a layer never draws.
  late final List<_LayerEntry> _layers = _collectLayers();
  late final Map<String?, List<_LayerEntry>> _allStacks = _indexLayers();
  late final List<_LayerEntry> _renderLayers = _reachableLayers();
  late final Map<String?, List<_LayerEntry>> _renderStacks = {
    for (final entry in _renderLayers) entry.compositionId: _allStacks[entry.compositionId]!,
  };
  late final Map<(String?, int), _LayerEntry> _layerBySource = {
    for (final entry in _renderLayers)
      if (entry.layer.layerIndex case final index?) (entry.compositionId, index): entry,
  };

  // Shape selection and paint ownership are shared by every generation pass.
  final _parts = <LottieGroup, _GroupParts>{};
  final _trees = <LottieLayer, LottieGroup?>{};
  final _shapes = <LottieLayer, List<LottieShape>>{};

  late final _CustomizationPlan _customizations = _collectCustomizations();
  late final _PalettePlan _palettes = _planPalettes();
  late final Map<_Curve, int> _curves = _extractCurves();
  late final _GroupRun? _backdropGroups = _fixedGroupRun();
  late final List<_LayerEntry> _backdropLayers = _fixedBackground();
  bool get _hasBackdrop => _backdropGroups != null || _backdropLayers.isNotEmpty;
  late final List<_Interval> _holds = _findHolds();

  bool get _still => _holds.length == 1 && _holds.single.start == 0 && _holds.single.end == 1;
  bool get _canSkipRepaints => _holds.isNotEmpty && !_still;

  bool get _hasOverrides => _customizations.textParams.isNotEmpty || _customizations.colorParams.isNotEmpty;
  late final List<_LayerEntry> _renderTextLayers = [
    for (final entry in _renderLayers)
      if (entry.layer.text != null && !_isDefinitelyEmptyLayer(entry)) entry,
  ];

  /// The PascalCase name without the private `_` prefix — used for inner classes.
  String get _baseName => widgetClassName.startsWith('_') ? widgetClassName.substring(1) : widgetClassName;

  String get _overridesClassName => '${_baseName}Overrides';
}
