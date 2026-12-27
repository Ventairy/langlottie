import { createHash } from "node:crypto";
import type { AstroConfig } from "astro";
import { compile } from "langlottie";
import { literal, motionModule } from "./motion.js";

export const moduleId = "virtual:astrolottie";
export type Animation = ReturnType<typeof generate>;

// Match image attributes so a literal data URL in a text layer stays untouched.
const embeddedImage =
  /(<image\b[^>]*?\s(?:xlink:)?href=")data:image\/webp;base64,([a-z0-9+/]+=*)(?=")/gi;
const inlineLimit = 4 * 1024;

export function imageBase(config: AstroConfig) {
  const prefix = config.build.assetsPrefix;
  const base = typeof prefix === "object" ? prefix.webp || prefix.fallback : prefix || config.base;
  return `${base.replace(/\/$/, "")}/${config.build.assets}/`
    .replaceAll("&", "&amp;")
    .replaceAll('"', "&quot;")
    .replaceAll("<", "&lt;");
}

// Development serves the original inline images. Builds extract large WebPs without re-encoding.
export function generate(source: string, base?: string) {
  const { svg, timeline, layers } = compile(source, { layers: true });
  const images = new Map<string, Buffer>();
  const markup =
    base === undefined
      ? svg
      : svg.replace(embeddedImage, (match, prefix, base64) => {
          const bytes = Buffer.from(base64, "base64");
          if (bytes.length <= inlineLimit) return match;
          const hash = createHash("sha256").update(bytes).digest("hex");
          const file = `astrolottie-${hash}.webp`;
          images.set(file, bytes);
          return prefix + base + file;
        });
  const artwork = literal(markup);
  const sheets = layers?.layers.flatMap(({ sheet }) => (sheet ? [sheet] : []));
  const contours = sheets?.flatMap(({ contour, scale = 1 }) =>
    contour ? [[contour.width * scale, contour.height * scale]] : [],
  );
  const effects =
    layers &&
    layers.layers.filter((layer) => layer.animation).length +
      (layers.blend ? layers.layers.length * 2 : 0);
  const capabilities = layers && {
    shape: layers.layers.some((layer) => layer.clip?.startsWith("shape(")),
    blend: !!layers.blend,
    contours:
      contours?.length && contours.length === sheets?.length
        ? { ratio: layers.aspectRatio, cells: contours }
        : undefined,
    atlas: sheets?.length
      ? {
          ratio: layers.aspectRatio,
          width: Math.max(...sheets.map((s) => s.width)),
          height: Math.max(...sheets.map((s) => s.height)),
          area: sheets.reduce((sum, s) => sum + s.width * s.height, 0),
        }
      : undefined,
  };
  function component(name: string) {
    const accelerated = capabilities
      ? `, { load: () => import("${moduleId}/${name}.layers.js"), ...${literal(capabilities)} }`
      : "";
    return `---
import { prepare } from "@ventairy/astrolottie/render";
const { attributes, markup } = prepare(Astro.props, "${name}", ${timeline.frames}, ${artwork});
---

<astro-lottie {...attributes} data-lottie-effects={${effects ?? (timeline.tracks.length ? "undefined" : 0)}} set:html={markup} />

<script>
  import { register } from "@ventairy/astrolottie/client";
  register("${name}", () => import("${moduleId}/${name}.motion.js")${accelerated});
</script>

<style is:global>
  astro-lottie { display: block; }
  astro-lottie > svg { display: block; width: 100%; height: 100%; }
  astro-lottie[data-lottie-playing] [data-ll-plane] { will-change: transform; }
</style>
`;
  }

  return {
    component,
    motion: motionModule(timeline),
    layers: layers && motionModule(layers),
    images,
  };
}
