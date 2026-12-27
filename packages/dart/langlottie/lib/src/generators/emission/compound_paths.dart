part of '../lottie_generator.dart';

extension _CompoundPaths on _WidgetWriter {
  void _writeCompoundPathData() {
    for (final entry in plan._renderLayers) {
      if (plan._isDefinitelyEmptyLayer(entry)) continue;
      final layerIndex = entry.index;
      final layer = entry.layer;
      final shapeTree = plan._shapeTreeFor(layer);
      if (shapeTree != null) {
        _writeHierarchyCompoundPathData(layerIndex, shapeTree);
        continue;
      }
      for (var groupIndex = 0; groupIndex < layer.shapeGroups.length; groupIndex++) {
        final group = layer.shapeGroups[groupIndex];
        if (plan._isDefinitelyEmptyGroup(group)) continue;
        final parts = plan._groupParts(group);
        if (parts.fill == null && parts.stroke == null) continue;
        final compoundFill = parts._compoundFill;
        final compoundStroke = parts._compoundStroke;
        if (parts.trim != null) {
          final id = '${layerIndex}_$groupIndex';
          if (_trimLines[id] case final line?) {
            _writeTrimLineData(id, line);
            continue;
          }
          _usesTrimMetrics = true;
          if (_fitTrimArc(parts) case final arc?) {
            _trimArcs[id] = arc;
            _writeArcData(id, arc);
          } else if (_planStrokeStrip(parts) case final strip? when !_mattes.matteSources.contains(entry)) {
            _strips[id] = strip;
          }
          if (_usesSmallStrokeSpace(parts.shapes, parts.paints)) {
            _scaledTrims.add(id);
            if (!_mattes.matteSources.contains(entry)) {
              final bend = _planStrokeBend(parts);
              if (bend != null) _bends[id] = bend;
            }
          }
          _writeCompoundPathDeclaration(
            name: '_trimSourcePath${layerIndex}_$groupIndex',
            shapes: parts.shapes,
            layerIndex: layerIndex,
            groupIndex: groupIndex,
            evenOdd: parts.fill?.fillRule == 2,
          );
          _line(
            '  static final List<PathMetric> _trimMetrics${layerIndex}_$groupIndex = '
            '_trimSourcePath${layerIndex}_$groupIndex.computeMetrics().toList(growable: false);',
          );
          final heldEnd = _heldTrimEnd(parts.trim!, layer);
          if (heldEnd != null) {
            final suffix = '${layerIndex}_$groupIndex';
            _heldTrimEnds[suffix] = heldEnd;
            if (heldEnd.start < 100) {
              _line(
                '  static final Path _heldTrim$suffix = _trimPath( '
                '_trimSourcePath$suffix, _trimMetrics$suffix, 0, 0, ${_fmt(heldEnd.start)}, 0, sequential: false);',
              );
            }
          }
          if (parts.trim!.mode == LottieTrimPathMode.sequential) {
            _line(
              '  static final double _trimTotalLength${layerIndex}_$groupIndex = '
              '_trimMetrics${layerIndex}_$groupIndex.fold<double>(0, (total, metric) => total + metric.length);',
            );
          }
          _line();
          continue;
        }
        if (compoundFill) {
          _writeCompoundPathDeclaration(
            name: '_compoundFillPath${layerIndex}_$groupIndex',
            shapes: parts.shapes,
            layerIndex: layerIndex,
            groupIndex: groupIndex,
            evenOdd: parts.fill!.fillRule == 2,
          );
        }
        if (compoundStroke) {
          _writeCompoundPathDeclaration(
            name: '_compoundStrokePath${layerIndex}_$groupIndex',
            shapes: parts.shapes,
            layerIndex: layerIndex,
            groupIndex: groupIndex,
            evenOdd: false,
          );
        }
      }
    }
  }

  void _writeCompoundPathDeclaration({
    required String name,
    required List<LottieShape> shapes,
    required int layerIndex,
    required int groupIndex,
    required bool evenOdd,
  }) {
    final dependencies = <String>[
      for (var index = 0; index < shapes.length; index++)
        if (shapes[index] case LottiePath(hasAnimatedGeometry: true))
          '__path${layerIndex}_${groupIndex}_$index'
        else if (shapes[index] case LottieRect(hasAnimatedGeometry: true))
          '_rrect${layerIndex}_${groupIndex}_$index',
    ];
    if (dependencies.isNotEmpty) {
      for (var index = 0; index < shapes.length; index++) {
        final shape = shapes[index];
        if (shape is LottieRect && !shape.hasAnimatedGeometry) {
          _line('  static final RRect ${name}RRect$index = ${_rrectExpression(shape)};');
        }
        if (shape is LottieEllipse) {
          _line('  static final Rect ${name}Rect$index = ${_ellipseRectExpression(shape)};');
        }
      }
      _writeCompoundCacheStart(name: name, dependencies: dependencies);
    } else {
      _line('  static final Path $name = Path()');
    }
    if (evenOdd) {
      _line('    ..fillType = PathFillType.evenOdd');
    }
    final matrix = _scaledCompoundStrokes.contains('${layerIndex}_$groupIndex')
        ? ', matrix4: _compoundStrokeMatrix'
        : '';
    for (var shapeIndex = 0; shapeIndex < shapes.length; shapeIndex++) {
      final shape = shapes[shapeIndex];
      if (shape is LottieRect && shape.hasAnimatedGeometry) {
        _line('    ..addRRect(_rrect${layerIndex}_${groupIndex}_${shapeIndex}Value)');
      } else if (shape is LottieRect) {
        _line('    ..addRRect(${dependencies.isEmpty ? _rrectExpression(shape) : '${name}RRect$shapeIndex'})');
      } else if (shape is LottieEllipse) {
        _line('    ..addOval(${dependencies.isEmpty ? _ellipseRectExpression(shape) : '${name}Rect$shapeIndex'})');
      } else if (shape is LottiePath) {
        final source = '__path${layerIndex}_${groupIndex}_$shapeIndex';
        _line('    ..addPath(${shape.hasAnimatedGeometry ? '${source}Value' : source}, Offset.zero$matrix)');
      }
    }
    _line('  ;');
    if (dependencies.isNotEmpty) _writeCompoundCacheEnd(name: name);
    _line();
  }

  void _writeCompoundCacheStart({required String name, required List<String> dependencies}) {
    _line('  final Path ${name}Value = Path();');
    for (var index = 0; index < dependencies.length; index++) {
      _line('  int ${name}Revision$index = -1;');
    }
    _line('  Path $name(double frame) {');
    for (final dependency in dependencies) {
      _line('    $dependency(frame);');
    }
    final unchanged = <String>[
      for (var index = 0; index < dependencies.length; index++)
        '${name}Revision$index == ${dependencies[index]}Revision',
    ].join(' && ');
    _line('    if ($unchanged) { return ${name}Value; }');
    for (var index = 0; index < dependencies.length; index++) {
      _line('    ${name}Revision$index = ${dependencies[index]}Revision;');
    }
    _line('    ${name}Value..reset()');
  }

  void _writeCompoundCacheEnd({required String name}) {
    _line('    return ${name}Value;');
    _line('  }');
  }

  void _writeDrawCompoundFillPath(
    _GroupParts parts, {
    required int layerIndex,
    required int groupIndex,
    required double groupOpacity,
    required _LottieRenderMode renderMode,
  }) {
    final fill = parts.fill!;
    final name = '_compoundFillPath${layerIndex}_$groupIndex';
    final pathName = parts._animatedContours ? '$name(frame)' : name;
    final paintName = 'compoundFillPaint$groupIndex';
    final opacity = _fmt(fill.opacity / 100 * groupOpacity);
    final setup = _fillSetup(fill, 'layerOpacity * $opacity');

    _line('    final $paintName = ${renderMode.fillPaint}$setup;');

    final scale = _textureScale(layerIndex, groupIndex, parts.shapes);
    if (scale != null &&
        !parts._animatedContours &&
        renderMode == _LottieRenderMode.normal &&
        fill.palette?.geometry == null) {
      _writePathTexture(pathName, fill, paintName, scale);
    } else {
      _line('    canvas.drawPath($pathName, $paintName);');
    }
  }

  void _writeDrawCompoundStrokePath(
    _GroupParts parts, {
    required int layerIndex,
    required int groupIndex,
    required double groupOpacity,
    required _LottieRenderMode renderMode,
  }) {
    final paints = parts.paints;
    final suffix = '${layerIndex}_$groupIndex';
    final name = '_compoundStrokePath$suffix';
    final scaled = _scaledCompoundStrokes.contains(suffix);
    if (scaled) {
      _line('    if (_compoundStrokeUnits != 1) {');
      _line('      canvas.save();');
      _line('      canvas.scale(1 / _compoundStrokeUnits);');
      _line('    }');
    }
    final animated = parts._animatedContours;
    var pathName = animated ? '$name(frame)' : name;
    if (animated && paints.length > 1) {
      _line('    final sharedCompoundPath$groupIndex = $pathName;');
      pathName = 'sharedCompoundPath$groupIndex';
    }
    _writePaints(
      paints,
      groupOpacity,
      renderMode: renderMode,
      path: pathName,
      suffix: '$groupIndex',
      prefix: 'compound',
      staticGeometry: !animated,
      strokeUnits: scaled ? '_compoundStrokeUnits' : null,
    );
    if (scaled) _line('    if (_compoundStrokeUnits != 1) canvas.restore();');
  }
}
