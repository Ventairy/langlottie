<a href="https://ventairy.com"><img src="https://avatars.githubusercontent.com/u/264021525?s=96" width="48" height="48" align="right" alt="Ventairy"></a>

# @ventairy/astrolottie

Generate typed Astro components from individual Lottie JSON files. The server
renders each animation's first frame as inline SVG. The browser loads the
compiled timeline separately as the artwork approaches the viewport. The SVG
remains visible when JavaScript is disabled or the timeline cannot load.

Production builds keep embedded WebP images up to 4 KiB inline. Larger
images get a cacheable URL in the initial SVG. Identical images share one
file in the build output. Development keeps the images inline. Neither
mode re-encodes the original bytes.

## Configure

Install `@ventairy/astrolottie` as a project dependency. Register the
integration and list individual JSON paths in `astro.config.mjs`.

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

Filenames determine the component name. Both `coin_flip.json` and
`coin-flip.json` produce `CoinFlip`. Use `{ src, name }` to choose a different
name, as with `Arrow` above. Names must be unique even when case is ignored.
Use PascalCase with an ASCII capital letter first and only ASCII letters
and digits after it. All paths are relative to the Astro project root.

Run `astro sync` to generate editor types in `.astro/`. The integration
provides the components and playback modules in memory through Vite.
It watches the configured files during development and compiles each
source once per build, even when multiple names refer to it.

## Display

Use named imports from `virtual:astrolottie` in your Astro frontmatter.
This lets Astro skip playback scripts for components you never import.

```astro
---
import { CoinFlip } from "virtual:astrolottie";
---

<div style="width: 12rem">
  <CoinFlip loop={false} threshold={0.8} aria-hidden="true" />
</div>
```

Each instance uses a block-level `<astro-lottie>` element with its own SVG IDs
and playback position. Standard HTML attributes such as `class`, `id`,
`aria-*` and `data-*` apply to that element. Give meaningful illustrations an
accessible label and hide decorative ones from assistive technology.

| Prop | Default | Purpose |
| --- | --- | --- |
| `autoplay` | `"visible"` | Start on viewport entry and pause on exit. Pass `false` for manual control. |
| `loop` | `true` | Pass `false` to stop on the last frame after one play. |
| `speed` | `1` | Positive multiplier of the source frame rate. |
| `threshold` | `0` | Fraction of the observed target that must be visible, from 0 to 1. |
| `observe` | Artwork | CSS selector for an ancestor to watch, such as `"li"`. |
| `stillFrame` | Last frame | Zero-based frame shown when reduced motion is requested. |

## Manual control

```astro
---
import { Arrow } from "virtual:astrolottie";
---

<Arrow id="hint" autoplay={false} loop={false} aria-hidden="true" />
<button id="replay">Play</button>

<script>
  import type { AstroLottieElement } from "@ventairy/astrolottie/client";
  const arrow = document.querySelector<AstroLottieElement>("#hint");
  document.querySelector("#replay")?.addEventListener("click", async () => {
    await customElements.whenDefined("astro-lottie");
    arrow?.play();
  });
</script>
```

Use `play()` to start or resume playback, `pause()` to hold the current
position, and `seek(frame)` to move to a zero-based source frame. Calling
`play()` on a finished animation replays it from the start.

Read playback state directly from the element.

- `currentFrame` is the zero-based source frame. `totalFrames` is the frame count.
- `progress` is the elapsed fraction of the current iteration, including
  time within a frame. It reaches 1 when a one-shot finishes and wraps on loops.
- `paused` is true while waiting for manual playback, after `pause()`, and
  when a one-shot finishes. Visibility and reduced motion can suspend the
  clock without changing this property.
- `finished` is true after one-shot completion until the next seek or replay.

Listen for `ready` when the timeline loads, `frame` on playback ticks,
`finish` after the last tick of a one-shot, and `error` if loading fails.
The original exception is available as `event.error`. Wait for the custom
element to be defined before subscribing to `frame` so the player knows
to deliver continuous updates.

```ts
await customElements.whenDefined("astro-lottie");
const player = document.querySelector("astro-lottie");
if (player) {
  player.addEventListener("frame", () => {
    console.log(player.progress);
  });
}
```

While reduced motion is enabled, the component shows `stillFrame` and
remembers the playback position, including manual seeks.

## Playback cost

The compiler looks for drawings that can move independently. When the
browser supports the resulting effects, Web Animations plays those layers
at the source frame boundaries. A repeating animation made entirely of
these effects can run without a JavaScript callback on every refresh.

For short path sequences, the player can reveal individual poses from a
shared vector sheet. It considers the display size, pixel density and
nearby animations before allocating surfaces. When a full sheet would
cost too much, eligible solid paths can use a small canvas that redraws
only when the pose changes. The player loads this helper on demand.

Other drawings use the SVG timeline. The renderer changes only the
attributes needed for the current pose and can sleep through long holds.
If a resize makes a surface too large, the player keeps playing while it
loads the SVG timeline and switches at the current position.

Set dimensions on `<astro-lottie>` and use its methods and events to
control playback. The first frame is ordinary inline SVG. Playback can
move the artwork into a shadow root and split it across multiple layers.
Use `currentFrame` to check progress. A `frame` listener on the player
requests continuous updates during playback, so remove it when done.

## Compilation

Langlottie compiles a subset of Lottie during Astro setup. It supports
2D shape layers, animated paths, fills, strokes, precompositions, static text,
masks and alpha mattes. The web target also supports embedded WebP images
and time remapping of precompositions.

If any configured animation uses an unsupported feature, Astro reports its
component name and source path. Validation includes every configured animation,
even those you have yet to import. Fix the asset and run sync again.

The initial SVG ships with the page. The component imports the selected
playback module as it approaches the viewport. Playback needs no Lottie
player or Rust runtime.
