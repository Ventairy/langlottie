part of '../lottie_generator.dart';

extension _LayerDrawing on _WidgetWriter {
  void _writeDrawMethod(
    _LayerEntry entry, {
    _LottieRenderMode renderMode = _LottieRenderMode.normal,
  }) {
    final layer = entry.layer;
    final index = entry.index;
    final parents = plan._parentEntries(entry);
    final methodName = _drawMethodName(entry, renderMode: renderMode);
    _line('  void _$methodName(Canvas canvas, double frame, double inheritedOpacity) {');
    if (layer.outPoint > layer.inPoint && !plan._hasCoveringParentVisibilityGuard(entry)) {
      _line('    if (frame < ${layer.inPoint} || frame >= ${layer.outPoint}) return;');
    }

    // Evaluate animated properties
    final hasOpacity = layer.opacity?.changes ?? false;
    final hasRotation = layer.rotation?.changes ?? false;
    final hasPosX = layer.positionX?.changes ?? false;
    final hasPosY = layer.positionY?.changes ?? false;
    final hasScaleX = layer.scaleX?.changes ?? false;
    final hasScaleY = layer.scaleY?.changes ?? false;
    final uniformScale = _hasUniformLayerScale(layer);

    final staticOpacity = _fmt((layer.opacity?.initialValue ?? 100) / 100);
    if (hasOpacity) {
      _line('    final layerOpacity = inheritedOpacity * _keyframes${index}Opacity(frame) / 100;');
    } else {
      _line('    final layerOpacity = inheritedOpacity * $staticOpacity;');
    }
    _line('    if (layerOpacity <= 0) return;');

    if (hasRotation) {
      _line('    final rotation = _keyframes${index}Rotation(frame);');
    }
    if (hasPosX) {
      _line('    final posX = _keyframes${index}PositionX(frame);');
    }
    if (hasPosY) {
      _line('    final posY = _keyframes${index}PositionY(frame);');
    }
    if (hasScaleX) {
      _line('    final scaleX = _keyframes${index}ScaleX(frame) / 100;');
      if (uniformScale) _line('    if (scaleX == 0) return;');
    }
    if (hasScaleY && !uniformScale) {
      _line('    final scaleY = _keyframes${index}ScaleY(frame) / 100;');
    }

    // Apply transform
    final posX = hasPosX ? 'posX' : _staticOrZero(layer.positionX);
    final posY = hasPosY ? 'posY' : _staticOrZero(layer.positionY);
    final hasTranslation =
        hasPosX || hasPosY || (layer.positionX?.initialValue ?? 0) != 0 || (layer.positionY?.initialValue ?? 0) != 0;
    final hasStaticRotation = (layer.rotation?.initialValue ?? 0) != 0;
    final hasScale =
        hasScaleX ||
        hasScaleY ||
        (layer.scaleX?.initialValue ?? 100) != 100 ||
        (layer.scaleY?.initialValue ?? 100) != 100;
    final hasAnchor = (layer.anchorX ?? 0) != 0 || (layer.anchorY ?? 0) != 0;
    final hasTransform = hasTranslation || hasRotation || hasStaticRotation || hasScale || hasAnchor;
    final needsRestore = parents.isNotEmpty || hasTransform || layer.masks.isNotEmpty || layer.referenceId != null;
    if (needsRestore) {
      _line('    canvas.save();');
    }
    parents.forEach(_writeParentTransform);
    if (hasTranslation) {
      _line('    canvas.translate($posX, $posY);');
    }

    if (hasRotation) {
      _line('    canvas.rotate(rotation * math.pi / 180);');
    } else if (hasStaticRotation) {
      _line('    canvas.rotate(${_fmt(layer.rotation?.initialValue ?? 0)} * math.pi / 180);');
    }

    final scaleX = hasScaleX ? 'scaleX' : _staticScaleOrOne(layer.scaleX);
    final scaleY = hasScaleY ? 'scaleY' : _staticScaleOrOne(layer.scaleY);
    if (hasScale) {
      _line(uniformScale ? '    canvas.scale($scaleX);' : '    canvas.scale($scaleX, $scaleY);');
    }

    if (hasAnchor) {
      _line('    canvas.translate(${_fmt(-(layer.anchorX ?? 0))}, ${_fmt(-(layer.anchorY ?? 0))});');
    }

    if (layer.masks.isNotEmpty) {
      final maskPath = layer.masks.length == 1 ? '__maskPath${index}_0' : '__maskPath$index';
      _line('    canvas.clipPath($maskPath);');
    }

    final referenceId = layer.referenceId;
    if (referenceId != null) {
      final composition = animation.compositions[referenceId]!;
      _line(
        '    canvas.clipRect(const Rect.fromLTWH(0, 0, ${layer.width ?? composition.width}, ${layer.height ?? composition.height}));',
      );
      final childFrame = layer.startTime == 0 && layer.stretch == 1
          ? 'frame'
          : '(frame - ${_fmt(layer.startTime)}) / ${_fmt(layer.stretch)}';
      _writeLayerStack(
        compositionId: referenceId,
        frame: childFrame,
        opacity: 'layerOpacity',
        renderMode: renderMode,
      );
    } else if (layer.text != null) {
      if (renderMode == _LottieRenderMode.erase) {
        throw StateError('Text layers cannot use direct inverted-matte rendering.');
      }
      _writeDrawText(entry);
    }

    _writeShapeGroups(
      layer,
      index,
      renderMode: renderMode,
    );

    if (needsRestore) {
      _line('    canvas.restore();');
    }
    _line('  }');
    _line();
  }

  String _drawMethodName(
    _LayerEntry entry, {
    required _LottieRenderMode renderMode,
  }) {
    return plan._identifier('${renderMode.methodPrefix}_${entry.layer.name}_${entry.index}');
  }

  void _writeParentTransform(_LayerEntry entry) {
    final layer = entry.layer;
    final index = entry.index;
    final positionX = (layer.positionX?.changes ?? false)
        ? '_keyframes${index}PositionX(frame)'
        : _staticOrZero(layer.positionX);
    final positionY = (layer.positionY?.changes ?? false)
        ? '_keyframes${index}PositionY(frame)'
        : _staticOrZero(layer.positionY);
    final rotation = (layer.rotation?.changes ?? false)
        ? '_keyframes${index}Rotation(frame)'
        : _fmt(layer.rotation?.initialValue ?? 0);
    final scaleX = (layer.scaleX?.changes ?? false)
        ? '_keyframes${index}ScaleX(frame) / 100'
        : _staticScaleOrOne(layer.scaleX);
    final scaleY = (layer.scaleY?.changes ?? false)
        ? '_keyframes${index}ScaleY(frame) / 100'
        : _staticScaleOrOne(layer.scaleY);
    final hasTranslation = positionX != '0' || positionY != '0';
    final hasRotation = rotation != '0';
    final hasScale = scaleX != '1' || scaleY != '1';
    final hasAnchor = (layer.anchorX ?? 0) != 0 || (layer.anchorY ?? 0) != 0;

    _line('    // Parent transform: ${_dartDocText(layer.name)}');
    if (hasTranslation) _line('    canvas.translate($positionX, $positionY);');
    if (hasRotation) _line('    canvas.rotate($rotation * math.pi / 180);');
    if (hasScale) {
      _line(_hasUniformLayerScale(layer) ? '    canvas.scale($scaleX);' : '    canvas.scale($scaleX, $scaleY);');
    }
    if (hasAnchor) {
      _line('    canvas.translate(${_fmt(-(layer.anchorX ?? 0))}, ${_fmt(-(layer.anchorY ?? 0))});');
    }
  }
}
