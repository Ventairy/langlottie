import { readFile, realpath } from "node:fs/promises";
import { basename, isAbsolute, relative, resolve, sep } from "node:path";
import { fileURLToPath } from "node:url";
import type { AstroIntegration } from "astro";
import { type Animation, generate, imageBase } from "./generate.js";
import { declarations, virtualModules } from "./virtual.js";

export type AstroLottieAsset = string | { readonly src: string; readonly name: string };

export interface AstroLottieOptions {
  /** Project-relative JSON paths. Use { src, name } to override the inferred component name. */
  readonly assets: readonly AstroLottieAsset[];
}

function assertProjectPath(root: string, path: string) {
  const local = relative(root, path);
  if (isAbsolute(local) || local === ".." || local.startsWith(`..${sep}`)) {
    throw new Error(`astrolottie: path escapes the Astro project: ${path}`);
  }
}

function componentName(src: string) {
  return basename(src, ".json")
    .split(/[._\s-]+/)
    .map((word) => word.charAt(0).toUpperCase() + word.slice(1))
    .join("");
}

function resolveAssets(assets: readonly AstroLottieAsset[]) {
  if (!Array.isArray(assets)) {
    throw new TypeError("astrolottie: assets must be an array of paths or { src, name } entries");
  }
  const names = new Set<string>();
  return assets.map((asset: AstroLottieAsset, index) => {
    const src = typeof asset === "string" ? asset : asset?.src;
    if (typeof src !== "string" || isAbsolute(src) || !src.endsWith(".json")) {
      throw new Error(`astrolottie: assets[${index}] needs a project-relative .json file`);
    }
    const name = typeof asset === "string" ? componentName(src) : asset.name;
    if (typeof name !== "string" || !/^[A-Z][a-zA-Z0-9]*$/.test(name)) {
      throw new Error(
        `astrolottie: ${src} needs a PascalCase component name. Use { src, name } to specify one.`,
      );
    }
    const key = name.toLowerCase();
    if (names.has(key)) {
      throw new Error(`astrolottie: component names must be unique. Duplicate ${name} for ${src}`);
    }
    names.add(key);
    return { src, name };
  });
}

async function components(
  project: string,
  entries: ReturnType<typeof resolveAssets>,
  imageBase?: string,
) {
  const root = await realpath(project);
  const animations = new Map<string, Animation>();
  const compiled = new Map<string, Animation>();
  const inputs = new Set<string>();
  for (const { name, src } of entries) {
    try {
      const input = resolve(project, src);
      assertProjectPath(project, input);
      const source = await realpath(input);
      assertProjectPath(root, source);
      // Astro compares watch paths verbatim. Watch the link as well as its target.
      inputs.add(input);
      inputs.add(source);

      let asset = compiled.get(source);
      if (!asset) {
        asset = generate(await readFile(source, "utf8"), imageBase);
        compiled.set(source, asset);
      }
      animations.set(name, asset);
    } catch (cause) {
      const message = cause instanceof Error ? cause.message : String(cause);
      throw new Error(`astrolottie: ${name} (${src}): ${message}`, { cause });
    }
  }
  return { animations, inputs };
}

export default function astrolottie({ assets }: AstroLottieOptions): AstroIntegration {
  const entries = resolveAssets(assets);
  return {
    name: "astrolottie",
    hooks: {
      async "astro:config:setup"({ config, command, addWatchFile, updateConfig }) {
        if (command === "preview") return;
        const project = fileURLToPath(config.root);
        const base = command === "build" ? imageBase(config) : undefined;
        const { animations, inputs } = await components(project, entries, base);
        for (const input of inputs) addWatchFile(input);
        if (command === "sync") return;
        updateConfig({ vite: virtualModules(config, animations) });
      },
      "astro:config:done"({ injectTypes }) {
        injectTypes({
          filename: "lotties.d.ts",
          content: declarations(entries.map(({ name }) => name)),
        });
      },
    },
  };
}
