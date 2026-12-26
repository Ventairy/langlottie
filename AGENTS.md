# Langlottie

Langlottie is a build-time compiler for Lottie animations. It turns a Lottie
JSON file and its assets into code and resources a target platform can render
directly. Applications should be able to show the first frame without loading
a general-purpose Lottie player or parsing the source JSON at runtime.

## Why Langlottie exists

Langlottie aims to make animations load faster and play smoothly, especially
on slower devices and connections. It moves work that would otherwise run
on every user's device into the build, where it can be done once.

- **Faster first frame.** A web page can include the initial vector artwork
  in its HTML, so visitors can see it while playback code loads.
- **Smaller downloads.** Each animation can ship just the drawing instructions,
  assets, and playback helpers it needs. Shared assets can be reused.
- **Less work per frame.** Precomputing fixed transforms and geometry leaves
  more time for drawing and responding to user input.
- **Earlier feedback.** Developers can catch invalid files and unsupported
  features during the build, before a user encounters missing artwork.
- **Consistent playback.** Shared timing and geometry rules let a fix for
  a motion curve benefit both web and Flutter.

## Public APIs

Design each package's public API to feel native and familiar on its platform.
Follow the conventions of the host language and framework for naming, types,
configuration, events, and lifecycle. Share compilation behavior across
targets without imposing a single way to use every package. For example,
Astro components use DOM methods and events, while Flutter widgets use
constructors and callbacks.

## Workspace

Keep cross-language tasks in the root `mise.toml`. Run `mise run check`
for full validation or scope a task to one language, such as
`mise run test:typescript`. Keep pnpm manifests, its lockfile and Biome
configuration under `packages/typescript/`. Keep Cargo configuration in
`core/` and FVM and pub configuration in the Dart package.

## Architecture

At build time, a framework integration discovers the source files and invokes
the generator for its target. Each generator uses the same Rust core to
interpret the animation.

```text
Lottie JSON + assets
        |
    Rust core
        |
    Optimized animation model (IR)
        |
        +-- TypeScript generator --> SVG, JavaScript, and image assets
        |
        +-- Dart generator --------> Flutter widgets and drawing code
```

- **Rust core.** Keep the shared crate in the repository's `core/` directory.
  The TypeScript build reads it directly. Preserve the relative symlink at
  `packages/dart/langlottie/core` so pub bundles the same sources.
  Ship the compiled core with each package. Consumers must be able to
  generate offline after installation without Rust or Cargo. When the core
  changes, refresh the Dart host libraries with `mise run build:dart`
  and check them with `mise run test:dart`.
  Parse and validate the source, resolve layer references and
  timing, and precompute static values. Expose the result as a platform-independent
  intermediate representation (IR). Rust runs only during compilation.
  Reject unsupported features with a source path. Keep target-specific
  extensions explicit and test both acceptance and rejection across targets.
- **Target generators.** Translate the IR into code for the target platform.
  The TypeScript generator emits the initial SVG and browser playback code.
  The Dart generator emits Flutter widgets and drawing instructions.
- **Framework integrations.** Discover assets, configure the build, organize
  generated files and imports, and decide when to load, play, pause, or
  dispose of an animation.
