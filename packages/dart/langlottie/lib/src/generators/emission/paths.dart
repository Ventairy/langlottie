part of '../lottie_generator.dart';

extension _PathDeclarations on _WidgetWriter {
  void _writePathData() {
    final pathsByCommands = <String, String>{};
    for (final entry in plan._renderLayers) {
      final layerIdx = entry.index;
      final layer = entry.layer;
      if (plan._isDefinitelyEmptyLayer(entry) || !plan._isRenderableLayer(layer)) continue;
      final shapeTree = plan._shapeTreeFor(layer);
      if (shapeTree != null) {
        final groupIds = plan._hierarchyGroupIds(shapeTree);
        final transparentGroups = plan._transparentHierarchyGroups(shapeTree);
        final paintedPaths = <(int, int)>{};
        for (final group in groupIds.keys) {
          if (transparentGroups.contains(group)) continue;
          for (final paint in plan._hierarchyPaints(group, groupIds)) {
            for (final geometry in paint.geometries) {
              if (geometry.shape is LottiePath) {
                paintedPaths.add((geometry.groupId, geometry.itemIndex));
              }
            }
          }
        }
        for (final entry in groupIds.entries) {
          if (transparentGroups.contains(entry.key)) continue;
          for (var itemIndex = 0; itemIndex < entry.key.items.length; itemIndex++) {
            final item = entry.key.items[itemIndex];
            if (item is LottiePath && paintedPaths.contains((entry.value, itemIndex))) {
              _writePathDeclaration(
                '_treePath${layerIdx}_${entry.value}_$itemIndex',
                item,
                pathsByCommands,
                trackRevision: true,
              );
            }
          }
        }
      } else {
        for (var groupIdx = 0; groupIdx < layer.shapeGroups.length; groupIdx++) {
          final group = layer.shapeGroups[groupIdx];
          if (plan._isDefinitelyEmptyGroup(group)) continue;
          final parts = plan._groupParts(group);
          final hasRenderablePaint = parts.fill != null || parts.stroke != null;
          if (_measureRoundLine(parts) case final line?) {
            final id = '${layerIdx}_$groupIdx';
            if (parts.trim != null) {
              _trimLines[id] = line;
              continue;
            }
            if (_writeCapsuleData(id, line, parts.stroke!)) continue;
          }
          final compoundStroke = parts._compoundStroke;
          final smallStroke =
              compoundStroke &&
              parts.trim == null &&
              _usesSmallCompoundStrokeSpace(parts.shapes.whereType<LottiePath>(), parts.paints);
          if (smallStroke) _scaledCompoundStrokes.add('${layerIdx}_$groupIdx');
          final compound = compoundStroke || parts._compoundFill;
          var shapeIndex = 0;
          for (final item in group.items) {
            if (item is LottiePath && hasRenderablePaint) {
              final name = '_path${layerIdx}_${groupIdx}_$shapeIndex';
              final contour = _dashContour(parts, item);
              if (contour != null) {
                _contours['_$name'] = contour;
              } else {
                _writePathDeclaration(
                  name,
                  item,
                  pathsByCommands,
                  trackRevision: compound,
                  straightStroke: smallStroke,
                );
              }
            }
            if (item is! LottieFill &&
                item is! LottieStroke &&
                item is! LottieTrimPath &&
                item is! LottieGroupTransform) {
              shapeIndex++;
            }
          }
        }
      }
      for (var maskIndex = 0; maskIndex < layer.masks.length; maskIndex++) {
        _writePathDeclaration(
          '_maskPath${layerIdx}_$maskIndex',
          layer.masks[maskIndex],
          pathsByCommands,
        );
      }
      if (layer.masks.length > 1) {
        var combinedPath = '__maskPath${layerIdx}_0';
        for (var maskIndex = 1; maskIndex < layer.masks.length; maskIndex++) {
          combinedPath = 'Path.combine(PathOperation.union, $combinedPath, __maskPath${layerIdx}_$maskIndex)';
        }
        _line('  static final Path __maskPath$layerIdx = $combinedPath;');
        _line();
      }
    }

    _writeCompoundPathData();
  }

  void _writePathDeclaration(
    String name,
    LottiePath path,
    Map<String, String> pathsByCommands, {
    bool trackRevision = false,
    bool straightStroke = false,
  }) {
    final declarationName = '_$name';
    if (path.hasAnimatedGeometry) {
      const LottiePathGenerator().write(
        _source,
        name: declarationName,
        path: path,
        trackRevision: trackRevision,
        straightStroke: straightStroke,
        easing: (key) => _eased(key, 'progress'),
      );
      return;
    }
    // Deduplicate what Flutter will draw, including rounded control points.
    final commands = _pathCommands(path);
    final existing = pathsByCommands[commands];
    if (existing == null) {
      pathsByCommands[commands] = declarationName;
      _line('  static final Path $declarationName = $commands');
    } else {
      _line('  static final Path $declarationName = $existing;');
    }
    _line();
  }

  String _pathReference(String name, LottiePath path) => path.hasAnimatedGeometry ? '$name(frame)' : name;

  String _pathCommands(LottiePath path) {
    final vertices = path.vertices;
    final first = vertices.first;
    final commands = StringBuffer('Path()\n    ..moveTo(${_fmt(first[0])}, ${_fmt(first[1])})');
    final segments = path.closed ? vertices.length : vertices.length - 1;
    for (var from = 0; from < segments; from++) {
      final to = (from + 1) % vertices.length;
      final outControl = _controlPoint(vertices[from], path.outTangents[from]);
      final inControl = _controlPoint(vertices[to], path.inTangents[to]);
      commands.write('\n    ..cubicTo($outControl, $inControl, ${_fmt(vertices[to][0])}, ${_fmt(vertices[to][1])})');
    }
    commands.write(path.closed ? '\n    ..close();' : '\n  ;');
    return commands.toString();
  }

  // Round each exported component before adding it, as for static vertices.
  String _controlAxis(double vertex, double tangent) => _fmt(double.parse(_fmt(vertex)) + double.parse(_fmt(tangent)));

  String _controlPoint(List<double> vertex, List<double> tangent) =>
      '${_controlAxis(vertex[0], tangent[0])}, ${_controlAxis(vertex[1], tangent[1])}';
}
