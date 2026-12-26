# Langlottie for Dart

Compile a Lottie animation into a Flutter widget at build time. Dart and Flutter
draw the animation directly. The application ships without a JSON parser,
native compiler or Lottie player for this animation.

## Requirements

Use Dart 3.14 or later and Flutter 3.50 or later. The package includes the
compiler. Once pub resolves your dependencies, generation works offline
without Rust, Cargo or additional downloads.

The machine running the generator can use macOS or Windows on x64 or Arm64,
or Linux with glibc on x64, Arm64, Armv7 hard-float or RISC-V 64. This choice
depends on the Dart process running the build. Generated widgets use only
Flutter and can run on any Flutter target.

## Generate a widget

Add `langlottie` to your Flutter project's `dev_dependencies`. Save this code as
`tool/generate.dart`, then run `dart run tool/generate.dart`.

```dart
import 'dart:io';

import 'package:langlottie/langlottie.dart';

void main() {
  final input = File('assets/coin_flip.json');
  final animation = compileLottie(
    source: input.readAsStringSync(),
    sourcePath: input.path,
    widgetClassName: 'CoinFlip',
  );
  File('lib/coin_flip.g.dart').writeAsStringSync(animation.toLibrary());
}
```

Import `coin_flip.g.dart` in a Flutter view and use `const CoinFlip()`.
Use `playback: LottiePlayback.loop` to repeat the animation or pass
`progress: animation` to control it with an `Animation<double>`.

## Build integrations

Use `CompiledLottie.widgetSource` and `params` to assemble several widgets in
one library. Emit the playback enum once per package. Emit the lifecycle mixin
and opacity helper once per library with `LottieSupport`. The `requires*`
properties describe the extra imports and backdrop helper needed by each widget.

## Supported artwork

The Dart target supports 2D vector shape layers, animated paths, fills, strokes,
precompositions, static text, additive masks and adjacent alpha mattes.
Unsupported layers and shape types stop generation with
`UnsupportedLottieFeature`. For example, convert a solid layer to a rectangle
with a fill before exporting. Expressions, embedded images, effects and 3D
layers also stop generation.

Malformed documents raise `InvalidLottieException`. Use the JSON field path
in the diagnostic to locate the problem in the source animation.
