# Changelog

## 0.1.0

- Generate Astro components with inline SVG artwork and separate playback tracks.
- Compile Lottie JSON into Flutter widget libraries using the shared Rust core.
- Bundle the compiler for macOS, Linux and Windows so generation works offline
  without a Rust toolchain.
- Expose source fragments, shared playback declarations and constructor metadata
  for Dart build integrations.
- Reject unsupported Lottie features before emitting a partial widget.
