# Changelog

## 0.1.0 (2026-12-26)


### Features

* compile Lottie animations into Flutter widgets and Astro components ([601cf9e](https://github.com/Ventairy/langlottie/commit/601cf9ea5707b097bc75b8676d12cdaab14d24b9))

## 0.1.0

- Compile Lottie JSON into Flutter widget libraries using the shared Rust core.
- Bundle the compiler for macOS, Linux and Windows so generation works offline
  without a Rust toolchain.
- Expose source fragments, shared playback declarations and constructor metadata
  for Dart build integrations.
- Reject unsupported Lottie features before emitting a partial widget.
