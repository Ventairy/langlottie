import 'dart:io';

import 'package:langlottie/langlottie.dart';

/// Run from your Flutter package after adding the compiler as a dev dependency.
void main() {
  final input = File('assets/coin_flip.json');
  final animation = compileLottie(
    source: input.readAsStringSync(),
    sourcePath: input.path,
    widgetClassName: 'CoinFlip',
  );
  File('lib/coin_flip.g.dart').writeAsStringSync(animation.toLibrary());
}
