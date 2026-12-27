# Changelog

## [0.2.0](https://github.com/Ventairy/langlottie/compare/v0.1.0...v0.2.0) (2026-12-27)


### Features

* accelerate browser and Flutter animation playback ([#5](https://github.com/Ventairy/langlottie/issues/5)) ([4c705a8](https://github.com/Ventairy/langlottie/commit/4c705a8090777bcdd1899cde002b1ea3e56d48af))

## 0.1.0

- Generate Astro components with inline SVG artwork and separate playback tracks.
- Compile Lottie JSON into Flutter widget libraries using the shared Rust core.
- Bundle the compiler for macOS, Linux and Windows so generation works offline
  without a Rust toolchain.
- Expose source fragments, shared playback declarations and constructor metadata
  for Dart build integrations.
- Reject unsupported Lottie features before emitting a partial widget.
