import { fileURLToPath } from "node:url";
import type { AstroConfig, ViteUserConfig } from "astro";
import { type Animation, moduleId } from "./generate.js";

export function declarations(names: readonly string[]) {
  const components = names.map(
    (name) =>
      `  export function ${name}(props: import("@ventairy/astrolottie/render").AstroLottieProps): astroHTML.JSX.Element;`,
  );
  return `declare module "${moduleId}" {\n${components.join("\n")}\n}\n`;
}

const indexPrefix = `\0${moduleId}:`;

export function virtualModules(
  config: AstroConfig,
  animations: ReadonlyMap<string, Animation>,
): ViteUserConfig {
  // Astro uses the filename to associate a component with its script and style subrequests.
  // Only the index gets a null prefix. These paths exist solely in Vite's module graph.
  const root = fileURLToPath(new URL(".astro/astrolottie/", config.root)).replaceAll("\\", "/");
  const modules = new Map<string, string>();
  const names = [...animations.keys()];
  for (const [name, animation] of animations) {
    modules.set(`${name}.astro`, animation.component(name));
    modules.set(`${name}.motion.js`, animation.motion);
    if (animation.layers) modules.set(`${name}.layers.js`, animation.layers);
  }

  const imports = new Map<string, Set<string>>();
  return {
    plugins: [
      {
        name: "astrolottie",
        // Astro discovers client scripts before tree shaking. Limit each index to its
        // named imports so an unused component never registers a playback entry.
        transform: {
          filter: { code: /["']virtual:astrolottie["']/ },
          handler(code, id) {
            imports.delete(id);
            const selected = new Set<string>();
            const lang = /\.[jt]sx$/.test(id) ? "tsx" : "ts";
            for (const node of this.parse(code, { lang }).body) {
              if (node.type !== "ImportDeclaration" || node.source.value !== moduleId) continue;
              for (const item of node.specifiers) {
                // Namespace imports need the full module.
                if (item.type !== "ImportSpecifier" || item.imported.type !== "Identifier") {
                  return;
                }
                selected.add(item.imported.name);
              }
            }
            if (selected.size) imports.set(id, selected);
          },
        },
        resolveId(id, importer) {
          if (id === moduleId) {
            const selected = importer ? imports.get(importer) : undefined;
            const used = selected ? names.filter((name) => selected.has(name)) : names;
            return indexPrefix + used.join(",");
          }
          if (!id.startsWith(`${moduleId}/`)) return;
          const file = id.slice(moduleId.length + 1);
          if (modules.has(file)) return root + file;
        },
        load(id) {
          if (id.startsWith(indexPrefix)) {
            return id
              .slice(indexPrefix.length)
              .split(",")
              .filter((name) => animations.has(name))
              .map((name) => `export { default as ${name} } from "${moduleId}/${name}.astro";`)
              .join("\n");
          }
          if (id.startsWith(root)) return modules.get(id.slice(root.length));
        },
        generateBundle() {
          // Follow the client graph so unused images stay out of the build too.
          const emitted = new Set<string>();
          for (const [name, animation] of animations) {
            if (!animation.images.size || !this.getModuleInfo(`${root}${name}.motion.js`)) continue;
            for (const [file, source] of animation.images) {
              if (emitted.has(file)) continue;
              emitted.add(file);
              this.emitFile({ type: "asset", fileName: `${config.build.assets}/${file}`, source });
            }
          }
        },
      },
    ],
  };
}
