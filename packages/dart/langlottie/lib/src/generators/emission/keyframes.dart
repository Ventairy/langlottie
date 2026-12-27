part of '../lottie_generator.dart';

extension _KeyframeEvaluation on _WidgetWriter {
  void _writeKeyframeData() {
    for (final entry in plan._renderLayers) {
      if (!plan._needsTransformEvaluation(entry)) continue;
      final i = entry.index;
      final layer = entry.layer;
      final prefix = '_keyframes$i';

      _writeScalarKeyframes('${prefix}Opacity', layer.opacity);
      _writeScalarKeyframes('${prefix}Rotation', layer.rotation);
      _writeScalarKeyframes('${prefix}PositionX', layer.positionX);
      _writeScalarKeyframes('${prefix}PositionY', layer.positionY);
      _writeScalarKeyframes('${prefix}ScaleX', layer.scaleX);
      if (!_hasUniformLayerScale(layer)) {
        _writeScalarKeyframes('${prefix}ScaleY', layer.scaleY);
      }
      final shapeTree = plan._shapeTreeFor(layer);
      if (shapeTree != null) {
        final groupIds = plan._hierarchyGroupIds(shapeTree);
        for (final entry in groupIds.entries) {
          final transforms = entry.key.items.whereType<LottieGroupTransform>().toList();
          for (var transformIndex = 0; transformIndex < transforms.length; transformIndex++) {
            final groupPrefix = '_treeGroup${i}_${entry.value}_$transformIndex';
            _writeGroupKeyframes(groupPrefix, transforms[transformIndex]);
          }
        }
        continue;
      }
      final prefixes = _flatGroupTransformPrefixes(layer, i);
      final emitted = <LottieGroupTransform>{};
      for (var groupIndex = 0; groupIndex < layer.shapeGroups.length; groupIndex++) {
        final group = layer.shapeGroups[groupIndex];
        if (plan._isDefinitelyEmptyGroup(group)) continue;
        final transforms = plan._groupTransforms(group);
        for (var transformIndex = 0; transformIndex < transforms.length; transformIndex++) {
          final transform = transforms[transformIndex];
          if (emitted.add(transform)) _writeGroupKeyframes(prefixes[transform]!, transform);
        }
        final trim = plan._groupParts(group).trim;
        if (trim == null) continue;
        final trimPrefix = '_keyframes${i}Trim$groupIndex';
        _writeScalarKeyframes('${trimPrefix}Start', trim.start);
        _writeScalarKeyframes('${trimPrefix}End', trim.end);
        _writeScalarKeyframes('${trimPrefix}Offset', trim.offset);
      }
    }
  }

  void _writeGroupKeyframes(String prefix, LottieGroupTransform transform) {
    _writeScalarKeyframes('${prefix}X', transform.animatedPositionX);
    _writeScalarKeyframes('${prefix}Y', transform.animatedPositionY);
    _writeScalarKeyframes('${prefix}Rotation', transform.animatedRotation);
    _writeScalarKeyframes('${prefix}ScaleX', transform.animatedScaleX);
    if (!_hasUniformAnimatedScale(transform)) {
      _writeScalarKeyframes('${prefix}ScaleY', transform.animatedScaleY);
    }
  }

  bool _hasUniformAnimatedScale(LottieGroupTransform transform) =>
      _hasMatchingKeyframes(transform.animatedScaleX, transform.animatedScaleY);

  bool _hasUniformLayerScale(LottieLayer layer) =>
      (layer.scaleX?.changes ?? false) && _hasMatchingKeyframes(layer.scaleX, layer.scaleY);

  bool _hasMatchingKeyframes(LottieAnimatedScalar? horizontal, LottieAnimatedScalar? vertical) {
    final x = horizontal?.keyframes;
    final y = vertical?.keyframes;
    if (x == null || y == null || x.length != y.length) return false;
    for (var i = 0; i < x.length; i++) {
      final a = x[i];
      final b = y[i];
      if (a.start != b.start || a.end != b.end || !_sameTiming(a, b)) return false;
      if (a.motionSamples.length != b.motionSamples.length) return false;
      for (var j = 0; j < a.motionSamples.length; j++) {
        if (a.motionSamples[j] != b.motionSamples[j]) return false;
      }
    }
    return true;
  }

  bool _sameTiming(LottieScalarKeyframe a, LottieScalarKeyframe b) =>
      a.time == b.time && a.hold == b.hold && a.inX == b.inX && a.inY == b.inY && a.outX == b.outX && a.outY == b.outY;

  void _writeScalarKeyframes(String name, LottieAnimatedScalar? anim) {
    if (anim == null || !anim.changes) return;

    final keyframes = _compactScalarKeyframes(anim.keyframes);
    _line('  double $name(double frame) {');
    if (keyframes.length == 1) {
      _line('    return ${_fmt(keyframes.single.start)};');
      _line('  }');
      _line();
      return;
    }

    final first = keyframes.first;
    final last = keyframes.last;
    _line('    if (frame <= ${_fmt(first.time)}) return ${_fmt(first.start)};');
    _line('    if (frame >= ${_fmt(last.time)}) return ${_fmt(last.start)};');

    for (var index = 0; index < keyframes.length - 1; index++) {
      final current = keyframes[index];
      final next = keyframes[index + 1];
      _line('    if (frame < ${_fmt(next.time)}) {');
      final end = current.end ?? next.start;
      if (current._constantUntil(next)) {
        _line('      return ${_fmt(current.start)};');
        _line('    }');
        continue;
      }

      final duration = next.time - current.time;
      final frameOffset = current.time == 0 ? 'frame' : '(frame - ${_fmt(current.time)})';
      _line('      final t = $frameOffset / ${_fmt(duration)};');
      _line('      final eased = ${_eased(current, 't')};');
      if (current.motionSamples.isEmpty) {
        _line('      return ${_fmt(current.start)} + ${_fmt(end - current.start)} * eased;');
      } else {
        final lastIndex = current.motionSamples.length - 1;
        _line('      const samples = <double>[${current.motionSamples.map(_fmt).join(', ')}];');
        _line('      final distance = eased.clamp(0.0, 1.0) * $lastIndex;');
        _line('      final index = math.min(distance.floor(), ${lastIndex - 1});');
        _line('      return samples[index] + (samples[index + 1] - samples[index]) * (distance - index);');
      }
      _line('    }');
    }
    _line('    return ${_fmt(last.start)};');
    _line('  }');
    _line();
  }

  List<LottieScalarKeyframe> _compactScalarKeyframes(List<LottieScalarKeyframe> keyframes) {
    if (keyframes.length < 3) return keyframes;

    final compacted = <LottieScalarKeyframe>[keyframes.first];
    for (var index = 1; index < keyframes.length - 1; index++) {
      final previous = compacted.last;
      final current = keyframes[index];
      final next = keyframes[index + 1];
      if (previous.start == current.start && previous._constantUntil(current) && current._constantUntil(next)) continue;
      compacted.add(current);
    }
    compacted.add(keyframes.last);
    return compacted;
  }

  void _writeEvalHelpers() {
    for (final MapEntry(key: curve, value: index) in plan._curves.entries) {
      _line('  double _curve${index}T = double.nan;');
      _line('  double _curve${index}Value = 0;');
      _line();
      _line('  double _transformCurve$index(double t) {');
      _line('    if (t == _curve${index}T) return _curve${index}Value;');
      _line('    _curve${index}T = t;');
      _line(
        '    return _curve${index}Value = const Cubic(${_fmt(curve.outX)}, ${_fmt(curve.outY)}, '
        '${_fmt(curve.inX)}, ${_fmt(curve.inY)}).transform(t);',
      );
      _line('  }');
      _line();
    }
  }

  String _eased(LottieScalarKeyframe key, String progress) {
    final curve = key._curve;
    if (curve == null) return progress;
    final index = plan._curves[curve];
    if (index == null) throw StateError('Missing extracted Lottie easing curve.');
    return '_transformCurve$index($progress)';
  }
}
