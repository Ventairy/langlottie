part of 'lottie_generator.dart';

enum _LottieRenderMode {
  normal('draw', '_fillPaint', '_strokePaint'),
  erase('erase', '_eraseFillPaint', '_eraseStrokePaint');

  const _LottieRenderMode(this.methodPrefix, this.fillPaint, this.strokePaint);

  final String methodPrefix;
  final String fillPaint;
  final String strokePaint;
}
