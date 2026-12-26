import 'package:langlottie/langlottie.dart';
import 'package:test/test.dart';

void main() {
  final lifecycle = LottieSupport.lottieAnimationStateMixin();

  test('when automatic playback is enabled, it should respect either platform motion preference', () {
    expect(
      lifecycle,
      contains(
        'lottieRespectDisableAnimations &&\n'
        '        ((MediaQuery.maybeDisableAnimationsOf(context) ?? false) ||\n'
        '            (MediaQuery.maybeReduceMotionOf(context) ?? false))',
      ),
    );
  });

  test('when applying full opacity, it should reuse the original color', () {
    expect(LottieSupport.applyOpacityFunction(), contains('if (opacity == 1) return color;'));
  });

  test('when emitting lifecycle code, it should delay once and apply the playback duration', () {
    expect(
      lifecycle,
      allOf([
        contains('Timer? _delayTimer;'),
        contains('bool _hasCompletedInitialDelay = false;'),
        contains("ArgumentError.value(lottieDelay, 'delay', 'must not be negative')"),
        contains("ArgumentError.value(lottieDuration, 'duration', 'must be greater than zero')"),
        contains('final duration = lottieDuration ?? lottieNativeDuration;'),
        contains('controller.duration = duration;'),
        contains('_delayTimer = Timer(lottieDelay, () {'),
        contains('_hasCompletedInitialDelay = true;'),
        contains('_delayTimer?.cancel();'),
      ]),
    );
  });

  test('when emitting playback code, it should handle once and loop modes exhaustively', () {
    expect(
      lifecycle,
      allOf(
        contains('switch (lottiePlayback) {'),
        contains('case LottiePlayback.once:'),
        contains('if (!controller.isCompleted) controller.forward();'),
        contains('case LottiePlayback.loop:'),
        contains('controller.repeat();'),
        isNot(contains('unawaited(controller.')),
      ),
    );
  });

  test('when a widget supplies progress, it should cancel automatic playback and resume from the last frame', () {
    expect(
      lifecycle,
      stringContainsInOrder([
        'if (lottieProgress != null) {',
        '_cancelDelay();',
        '_controller?.stop();',
        '_hasCompletedInitialDelay = true;',
        '_externallyControlled = true;',
        'else if (_externallyControlled)',
        '_controller!.value = lastPaintedProgress;',
      ]),
    );
  });

  test('when painters share a backdrop, it should release the image only after the last owner', () {
    expect(
      LottieSupport.lottieBackdrop(),
      stringContainsInOrder([
        'shared._owners++;',
        'if (--_owners != 0) return;',
        '_live.remove(_key);',
        '_image?.dispose();',
      ]),
    );
  });
}
