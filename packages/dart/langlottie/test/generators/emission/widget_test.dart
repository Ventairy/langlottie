import 'package:langlottie/src/models/lottie_animation.dart';
import 'package:test/test.dart';

import '../generator_fixture.dart';

void main() {
  test('when generating a widget, it should include state and painter declarations', () {
    final code = GeneratorFixture.sample().generateWidgetClass();

    expect(
      code,
      allOf(
        isNotEmpty,
        contains('class _Test extends StatefulWidget'),
        contains('class _TestState extends State<_Test>'),
        contains('class _TestPainter extends CustomPainter'),
        isNot(contains('class _DotdartScalarKeyframe')),
      ),
    );
  });

  test('when generating code, it should include the correct widget class name', () {
    final generator = GeneratorFixture.build(GeneratorFixture.animation, 'assets/lottie/my_animation.json');
    final code = generator.generateWidgetClass();

    expect(code, contains('class _MyAnimation extends StatefulWidget'));
  });

  test('when generating code, it should include color properties', () {
    final code = GeneratorFixture.sample().generateWidgetClass();

    expect(code, contains('layer1Color1'));
  });

  test('when generating code, it should include the lottie dimensions', () {
    final code = GeneratorFixture.sample().generateWidgetClass();

    expect(
      code,
      allOf(contains('_lottieWidth = 200'), contains('_lottieHeight = 200'), contains('_totalFrames = 60')),
    );
  });

  test('when progress reaches one, it should clamp to the final visible frame', () {
    final code = GeneratorFixture.sample().generateWidgetClass();
    final drawMethod = code.substring(code.indexOf('void _drawLayer10'));

    expect(
      (
        code.contains('final frame = math.min(59.999999, progress * _Test._totalFrames);'),
        code.contains('if (frame >= 60) return;'),
        drawMethod.contains('if (frame < 0 || frame >= 60) return;'),
      ),
      (true, false, false),
    );
  });

  test('when an animation starts after frame zero, it should offset progress by the in-point', () {
    const offsetAnimation = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 30,
      inPoint: 10,
      outPoint: 40,
      name: 'Offset',
      layers: [],
    );

    final code = GeneratorFixture.build(offsetAnimation, 'assets/lottie/offset.json').generateWidgetClass();

    expect(code, contains('final frame = math.min(39.999999, 10 + progress * _Offset._totalFrames);'));
  });

  test('when generating code, it should use the shared Lottie animation state mixin', () {
    final code = GeneratorFixture.sample().generateWidgetClass();

    expect(
      code,
      allOf(
        contains('_DotdartLottieAnimationState<_Test>'),
        contains('double? get lottieWidgetWidth => widget.width;'),
        contains('double get lottieCanvasWidth => _Test._lottieWidth;'),
        contains('Duration get lottieNativeDuration => _Test._nativeDuration;'),
      ),
    );
  });

  test('when generating code, it should delegate sizing and build to the mixin', () {
    final code = GeneratorFixture.sample().generateWidgetClass();

    expect(
      code,
      allOf(
        isNot(contains('Size _defaultSizeFor')),
        isNot(contains('Widget build(BuildContext context)')),
        isNot(contains('void initState()')),
        isNot(contains('void dispose()')),
      ),
    );
  });

  test('when generating code, it should include the native playback duration', () {
    final code = GeneratorFixture.sample().generateWidgetClass();

    expect(code, contains('Duration(milliseconds: 1000)'));
  });

  test('when generating code, it should include manual progress playback control', () {
    final code = GeneratorFixture.sample().generateWidgetClass();

    expect(
      code,
      allOf(contains('final Animation<double>? progress;'), contains('final bool respectDisableAnimations;')),
    );
  });

  test('when generating timing controls, it should expose delay and duration to the lifecycle mixin', () {
    final code = GeneratorFixture.sample().generateWidgetClass();

    expect(
      code,
      allOf([
        contains('final Duration delay;'),
        contains('final Duration? duration;'),
        contains('this.delay = Duration.zero'),
        contains('this.duration'),
        contains('Duration get lottieDelay => widget.delay;'),
        contains('Duration? get lottieDuration => widget.duration;'),
      ]),
    );
  });

  test('when generating playback controls, it should default to one-time playback', () {
    final code = GeneratorFixture.sample().generateWidgetClass();

    expect(
      code,
      allOf(
        contains('final LottiePlayback playback;'),
        contains('this.playback = LottiePlayback.once'),
        contains('LottiePlayback get lottiePlayback => widget.playback;'),
      ),
    );
  });

  test('when generating code, it should replace the animated property with nullable progress', () {
    final code = GeneratorFixture.sample().generateWidgetClass();

    expect(code, isNot(contains('final bool animated;')));
  });

  test('when generating code, it should include the painter with reusable paints', () {
    final code = GeneratorFixture.sample().generateWidgetClass();

    expect(
      code,
      allOf(
        contains('class _TestPainter extends CustomPainter'),
        contains('void paint(Canvas canvas, Size size)'),
        contains('final Paint _fillPaint = Paint()'),
        contains('final Paint _strokePaint = Paint()'),
        contains('bool shouldRepaint'),
      ),
    );
  });

  test('when generating a painter, it should compute canvas scale once outside the paint hot path', () {
    final code = GeneratorFixture.sample().generateWidgetClass();

    expect(
      code,
      allOf(
        contains('canvasScaleX: width / _Test._lottieWidth,'),
        contains('canvas.scale(_canvasScaleX, _canvasScaleY);'),
        isNot(contains('final scaleX = size.width / _Test._lottieWidth;')),
      ),
    );
  });

  test('when clipping a generated painter, it should reuse a canvas rectangle allocated during build', () {
    final code = GeneratorFixture.sample().generateWidgetClass();

    expect(
      code,
      allOf(
        contains('canvasRect: Rect.fromLTWH(0, 0, width, height),'),
        contains('if (clip) canvas.clipRect(_canvasRect);'),
        isNot(contains('Offset.zero & size')),
      ),
    );
  });

  test('when generating automatic playback, it should keep the painter attached while the controller is paused', () {
    final code = GeneratorFixture.jobCards.generateWidgetClass();

    expect(
      code,
      allOf(
        contains('final progress = widget.progress ?? _controller!;'),
        contains('animationProgress: progress,'),
        isNot(contains('animationProgress: _shouldAnimate() ? _controller : null,')),
      ),
    );
  });

  test('a parent rebuild reuses the painter when all paint inputs are identical', () {
    expect(
      GeneratorFixture.sample().generateWidgetClass(),
      stringContainsInOrder([
        'widget.progress ?? const AlwaysStoppedAnimation<double>(0)',
        'identical(current._animationProgress, progress)',
        'current._canvasRect.width == width && current._canvasRect.height == height',
        'current.overrides._matches(widget.overrides)',
        'current.clip == widget.clip',
        'return _artwork;',
        'final painter = _TestPainter(',
      ]),
    );
  });

  test('when generating code, it should delegate lifecycle management to the mixin', () {
    final code = GeneratorFixture.sample().generateWidgetClass();

    expect(
      code,
      allOf(
        contains('_DotdartLottieAnimationState<_Test>'),
        isNot(contains('void initState()')),
        isNot(contains('void didChangeAppLifecycleState')),
        isNot(contains('_controller.dispose()')),
      ),
    );
  });

  test('when generating code, it should include the draw method for the layer', () {
    final code = GeneratorFixture.sample().generateWidgetClass();

    expect(code, contains('_drawLayer10'));
  });

  test('when generating code, it should include the rect drawing code', () {
    final code = GeneratorFixture.sample().generateWidgetClass();

    expect(
      code,
      allOf(
        contains('static final RRect _rrect0_0_0 = RRect.fromRectAndRadius('),
        contains('canvas.drawRRect(_rrect0_0_0, fillPaint0_0);'),
      ),
    );
  });

  test('when generating code with fills and strokes, it should allocate only two reusable paint objects', () {
    final code = GeneratorFixture.sample().generateWidgetClass();

    expect(RegExp(r'Paint\(\)').allMatches(code).length, 2);
  });

  test('when generating code, it should include the fill and stroke paints', () {
    final code = GeneratorFixture.sample().generateWidgetClass();

    expect(code, allOf(contains('PaintingStyle.fill'), contains('PaintingStyle.stroke')));
  });

  test('when generating code for reduced-motion users, it should expose the respect flag via a getter', () {
    final code = GeneratorFixture.sample().generateWidgetClass();

    expect(
      code,
      allOf(
        contains('bool get lottieRespectDisableAnimations => widget.respectDisableAnimations;'),
        contains('this.respectDisableAnimations = true'),
      ),
    );
  });

  test('when generating code with manual progress, it should expose progress via a getter', () {
    final code = GeneratorFixture.sample().generateWidgetClass();

    expect(code, contains('Animation<double>? get lottieProgress => widget.progress;'));
  });

  test('when generating code with manual progress, it should clamp the current value during paint', () {
    final code = GeneratorFixture.sample().generateWidgetClass();

    expect(code, contains('final progress = _animationProgress.value.clamp(0.0, 1.0);'));
  });

  test('when generating code with manual progress, it should repaint when the animation changes', () {
    final code = GeneratorFixture.sample().generateWidgetClass();

    expect(code, contains('!identical(oldDelegate._animationProgress, _animationProgress)'));
  });

  test('when generating code with layer opacity, it should apply opacity via the shared helper', () {
    final code = GeneratorFixture.sample().generateWidgetClass();

    expect(
      code,
      allOf(
        contains('_dotdartApplyOpacity(overrides.layer1Color1 ?? const Color(0xffff0000), layerOpacity * 1)'),
        isNot(contains('saveLayer')),
      ),
    );
  });

  test('when generating clipping controls, it should conditionally clip and repaint at the canvas boundary', () {
    final code = GeneratorFixture.sample().generateWidgetClass();

    expect(
      code,
      allOf(
        contains('this.clip = true'),
        contains('final bool clip;'),
        contains('clip: widget.clip'),
        contains('required this.clip'),
        contains('if (clip) canvas.clipRect(_canvasRect);'),
        contains('oldDelegate.clip != clip'),
      ),
    );
  });

  test('when generating source, it should emit the maintainAspectRatio field declaration in Lottie widgets', () {
    final code = GeneratorFixture.sample().generateWidgetClass();

    expect(code, contains('final bool maintainAspectRatio;'));
  });

  test('when generating source, it should emit the lottieMaintainAspectRatio getter override in Lottie state', () {
    final code = GeneratorFixture.sample().generateWidgetClass();

    expect(code, contains('bool get lottieMaintainAspectRatio => widget.maintainAspectRatio;'));
  });
}
