import { createHash } from "node:crypto";
import type { AstroConfig } from "astro";
import { compile } from "langlottie";

export const moduleId = "virtual:astrolottie";
export type Animation = ReturnType<typeof generate>;

// Match image attributes so a literal data URL in a text layer stays untouched.
const embeddedImage =
  /(<image\b[^>]*?\s(?:xlink:)?href=")data:image\/webp;base64,([a-z0-9+/]+=*)(?=")/gi;
const inlineLimit = 4 * 1024;

function literal(value: unknown) {
  return JSON.stringify(value)
    .replaceAll("<", "\\u003c")
    .replaceAll("\u2028", "\\u2028")
    .replaceAll("\u2029", "\\u2029");
}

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
  const { svg, timeline } = compile(source);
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
  function component(name: string) {
    return `---
import { prepare } from "@ventairy/astrolottie/render";
const { attributes, markup } = prepare(Astro.props, "${name}", ${timeline.frames}, ${artwork});
---

<astro-lottie {...attributes} set:html={markup} />

<script>
  import { register } from "@ventairy/astrolottie/client";
  register("${name}", () => import("${moduleId}/${name}.motion.js"));
</script>

<style>
  astro-lottie { display: block; }
  astro-lottie > :global(svg) { display: block; width: 100%; height: 100%; }
</style>
`;
  }

  return { component, motion: `export default ${literal(timeline)};`, images };
}
