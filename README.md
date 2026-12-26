<a href="https://ventairy.com"><img src="https://avatars.githubusercontent.com/u/264021525?s=96" width="48" height="48" align="right" alt="Ventairy"></a>

# Langlottie

Compile Lottie JSON into artwork and playback code during the build. On the
web, the server can send the first frame with the HTML. In Flutter, generated
widgets draw with the framework's own painting APIs. Both targets keep the
source document and compiler out of the application at runtime.

## Choose a package

| Package                                                  | Use it for                                                                |
| -------------------------------------------------------- | ------------------------------------------------------------------------- |
| [@ventairy/astrolottie](packages/typescript/astrolottie) | Generate an Astro component for each configured animation.                |
| [langlottie for Node](packages/typescript/langlottie)    | Generate SVG and playback tracks for another web integration.             |
| [langlottie for Dart](packages/dart/langlottie)          | Emit Flutter source for standalone widgets or an existing code generator. |

### Astro

List files in `astro.config.mjs`. Each filename becomes a PascalCase
component name unless you provide an explicit name.

```js
import { defineConfig } from "astro/config";
import astrolottie from "@ventairy/astrolottie";

export default defineConfig({
  integrations: [
    astrolottie({
      assets: [
        "src/assets/coin_flip.json",
        { src: "src/illustrations/curved_arrow_draw.json", name: "Arrow" },
      ],
    }),
  ],
});
```

Import a component from the virtual module in `src/pages/index.astro`.
Astro generates editor types in `.astro/` and keeps the components in memory.

```astro
---
import { CoinFlip } from "virtual:astrolottie";
---

<CoinFlip aria-hidden="true" />
```

### Flutter

The Dart generator accepts an explicit widget class name. A standalone
library generated with `widgetClassName: 'CoinFlip'` exposes `const CoinFlip()`.
A builder can also use the widget's source, constructor parameters and shared
playback declarations to keep its own public API.

## How compilation works

The [Rust core](core) validates the composition graph,
resolves timing defaults and precomputes spatial motion tables. It preserves
layer order and authored properties in a shared intermediate representation.
Both targets build the same crate and call it through a small byte interface.

- The Node package bundles the compiler as WebAssembly. During a build, the
  TypeScript generator draws the SVG directly at the source frame rate
  and records changes to SVG attributes. Astro ships the first frame, image
  resources and separately loaded playback tracks.
- The Dart package loads the bundled native library for the Dart process
  running the build. Its generator turns the model into Flutter drawing and
  playback code. Both packages work offline after installation.

Both generators support a defined subset of 2D Lottie. The web target also
supports embedded WebP images and keyframed time remapping on nested
compositions. Unsupported features fail the build with a diagnostic that
identifies the source field. There is no fallback player.

### Where to make a change

| Change | Owner |
| --- | --- |
| Composition references, timing or spatial curves | [Rust front end](core/src/lib.rs), [graph](core/src/graph.rs) and [motion](core/src/motion.rs) |
| Accepted layers, shapes and properties | [Layer checks](core/src/layers.rs) and [shared property checks](core/src/support.rs) |
| SVG drawing and sampling | [Web model](packages/typescript/langlottie/src/model.ts), [layers](packages/typescript/langlottie/src/layers.ts) and [shapes](packages/typescript/langlottie/src/shapes.ts) |
| Astro virtual modules and browser lifecycle | [Integration](packages/typescript/astrolottie/src/index.ts) and [custom element](packages/typescript/astrolottie/src/client.ts) |
| Flutter drawing decisions and emitted code | [Planning](packages/dart/langlottie/lib/src/generators/planning) and [source emission](packages/dart/langlottie/lib/src/generators/emission) |

For a new feature, start with a small animation that isolates it. Exercise both
targets in [the compiler tests](core/tests). A target should accept the feature
only once it can draw it. Check the first frame, a point during the motion and
the end of playback in each affected renderer.

## Development

Install [mise](https://mise.jdx.dev/) and [FVM](https://fvm.app/). From
the repository root, review `mise.toml` and run the following commands.

```sh
mise trust
mise install
mise run setup
mise run check
```

Mise installs Node, pnpm and stable Rust with Clippy, rustfmt and the
WebAssembly target. It uses your existing rustup installation when present,
so installing stable can update the shared toolchain. The setup task installs
the locked pnpm dependencies and uses FVM to select the Flutter SDK pinned
in the Dart package.

| Command | Purpose |
| --- | --- |
| `mise run build` | Build the native Rust library and both web packages, including WebAssembly. |
| `mise run build:dart` | Refresh the precompiled Dart libraries for all build hosts on a Mac. |
| `mise run check` | Check formatting, run static analysis and execute all tests. |
| `mise run test` | Run the test suites, building web packages first. |
| `mise run format` | Format Rust, TypeScript and Dart sources. |

For focused work, use a task such as `mise run test:rust` or
`mise run check:dart`. List all tasks with `mise tasks`.
The pnpm workspace lives in `packages/typescript/`. Run package-specific
pnpm commands there. Keep its `packageManager` version in sync with
`mise.toml`.

For a local Astro project, build the workspace and link
`packages/typescript/astrolottie`. For a local Dart consumer, point
`dependency_overrides.langlottie.path` in `pubspec_overrides.yaml` at
`packages/dart/langlottie`. Rebuild the web packages after editing their source.

Edit Rust code in `core/`. The TypeScript build reads that directory directly.
The relative symlink at `packages/dart/langlottie/core` points to the same
directory. Check out the repository with symlinks enabled for Dart development.

### Refreshing the Dart compilers

The Dart package ships [prebuilt host libraries](packages/dart/langlottie/native).
After changing the Rust core, rebuild the full set on macOS with Xcode command
line tools, Zig 0.15.2 and LLVM-MinGW 20261215 (UCRT) on `PATH`. The current
libraries were built with Rust 1.101.0. Install these targets for that toolchain.

```sh
mise exec -- rustup target add aarch64-apple-darwin x86_64-apple-darwin \
  aarch64-unknown-linux-gnu x86_64-unknown-linux-gnu \
  armv7-unknown-linux-gnueabihf riscv64gc-unknown-linux-gnu \
  aarch64-pc-windows-gnullvm x86_64-pc-windows-gnullvm
mise run build:dart
mise run check
```

Commit the libraries and `test/native.sha256` with the core change. Dart tests
check the source files, build scripts and library checksums and run the
generator with an empty tool search path. Review third-party notices when
updating dependencies. The release tools are only needed to refresh the bundle.

## Package checks

Build before packing. Use pnpm to replace workspace dependency ranges in the
archives. The npm compiler package must be available before installing the
published Astro integration.

Pub follows the relative link when preparing the Dart archive. The package's
`.pubignore` selects `Cargo.toml`, `Cargo.lock` and `src/` from the crate.
Check the dry-run listing for these files, the third-party notices and all
eight libraries under `native/`. Consumers get regular files and can generate
widgets without a checkout of this repository.

```sh
mise run build:typescript
mise exec -- pnpm --dir packages/typescript --filter langlottie pack
mise exec -- pnpm --dir packages/typescript --filter @ventairy/astrolottie pack
(cd packages/dart/langlottie && fvm dart pub publish --dry-run)
```

## Releases

The Dart and npm packages share one version. Use Conventional Commits on
`main`. Release Please keeps one PR open with the proposed versions and
[release notes](packages/dart/langlottie/CHANGELOG.md). Review the versions,
package changes and required checks before merging. Merging the release PR
creates the tag and starts publication.

Changes to the Rust core trigger a clean macOS build of all eight native
libraries on the pull request. The workflow uploads the tested libraries and
their checksums as the `dart-compilers` artifact. Include the refreshed
bundle in the PR so the checked-in files match the compiler source.

The private Ventairy release app needs write access to contents, issues and
pull requests on this repository. Configure its client ID in the Actions
variable `RELEASE_APP_CLIENT_ID` and store its key in the repository secret
`RELEASE_APP_PRIVATE_KEY`. Restrict changes to the default branch and
creation of release tags to trusted maintainers and the release automation.

Version 0.1.0 establishes ownership manually on both registries. Subsequent
releases use trusted publishing from this repository. Configure both npm
packages for `publish.yml` and the Dart package for tags matching
`v{{version}}`. The npm job verifies the compiler before publishing Astro.
If a registry is unavailable, rerun the failed jobs on the original tag.
Never move or reuse a version tag.
