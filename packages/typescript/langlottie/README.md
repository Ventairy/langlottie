<a href="https://ventairy.com"><img src="https://avatars.githubusercontent.com/u/264021525?s=96" width="48" height="48" align="right" alt="Ventairy"></a>

# langlottie

Compile a self-contained Lottie JSON file to an inline SVG first frame and
a separate timeline of attribute changes. Use `@ventairy/astrolottie` to generate
Astro components directly. This package supplies the lower-level web compiler.

## Build an animation

Run the compiler in Node during the build. The package includes the Rust
compiler as WebAssembly and generates SVG directly. The build needs no
browser, Lottie player or Rust toolchain.

```js
import { readFile, writeFile } from "node:fs/promises";
import { compile } from "langlottie";
import { scopeSvg } from "langlottie/svg";

const source = await readFile("coin_flip.json", "utf8");
const { svg, timeline } = compile(source);
await writeFile("coin.svg", scopeSvg(svg, "coin"));
await writeFile("coin.motion.json", JSON.stringify(timeline));
```

Inline the SVG in the page. Call `scopeSvg` with a distinct identifier per
instance so clip paths, masks and gradients resolve within the right drawing.
Use letters, digits, hyphens or underscores. Preserve the generated
`data-ll` attributes and element order.

Framework integrations can request `compile(source, { layers: true })`.
The result keeps the same `svg` and `timeline` and may include a `layers`
plan. The plan describes independently animated drawings, the source
elements they use, and any SVG attributes that still need updates.
Use the complete timeline when a plan is absent or the browser cannot
play its effects. AstroLottie handles this selection automatically.

## Draw a frame

Import only the runtime entry point in the browser. Bind the timeline to the
inline SVG once, then call the returned function with a zero-based frame.

```js
import { createRenderer } from "langlottie/runtime";

const svg = document.querySelector("#coin svg");
const timeline = await fetch("/coin.motion.json").then(response => response.json());
const draw = createRenderer(svg, timeline);
draw(timeline.frames - 1);
draw(0);
```

For playback, pass `elapsedMilliseconds * timeline.fps / 1000`. The renderer
uses the last authored frame at or before that position and clamps at the
ends. Repeated values cause no DOM writes. The caller owns the clock,
visibility, looping, reduced motion and lifecycle.

## Supported assets

The compiler accepts a subset of 2D Lottie. It supports nested compositions,
parenting, groups, paths, rectangles, ellipses, fills, gradients, strokes,
trim paths, fixed rectangle repeaters, transforms, alpha mattes, additive
path masks and static text. Supply page fonts for text. The web target also
accepts embedded WebP images and keyframed time remapping on precompositions.

Use trusted project assets. Compile between 1 and 36,000 frames per file.
Compilation fails on unsupported features such as solid layers, external
images, other image formats, expressions, 3D, effects and animated text.
For example, export a filled rectangle in place of a solid layer.
The generated timeline samples at the source frame rate. Long
animations with complex path changes can produce large timelines.
