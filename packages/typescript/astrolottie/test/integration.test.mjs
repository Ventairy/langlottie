import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import {
  mkdir,
  mkdtemp,
  readdir,
  readFile,
  realpath,
  rm,
  symlink,
  writeFile,
} from "node:fs/promises";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import { build } from "astro";
import { JSDOM } from "jsdom";
import astrolottie from "../dist/index.js";
import { bouncingDot, bouncingImage, pixelWebP } from "./fixture.mjs";

const asset = "src/art/dot.json";

async function project(t) {
  const root = await mkdtemp(join(await realpath(tmpdir()), "astrolottie-"));
  t.after(() => rm(root, { recursive: true, force: true }));
  const file = (name) => join(root, name);
  const read = (name) => readFile(file(name), "utf8");
  async function write(name, data) {
    await mkdir(dirname(file(name)), { recursive: true });
    await writeFile(file(name), data);
  }
  const config = {
    root: pathToFileURL(`${root}/`),
    srcDir: pathToFileURL(`${file("src")}/`),
  };
  async function sync(assets = [asset]) {
    const watched = [];
    await astrolottie({ assets }).hooks["astro:config:setup"]({
      command: "sync",
      config,
      addWatchFile(path) {
        watched.push(path);
      },
    });
    return watched;
  }
  await write(asset, bouncingDot());
  return { root, file, read, write, sync };
}

async function buildPage({ root, file, write, read }, { assets, source, base }) {
  await write("package.json", JSON.stringify({ type: "module" }));
  await mkdir(file("node_modules/@ventairy"), { recursive: true });
  await symlink(
    fileURLToPath(new URL("..", import.meta.url)),
    file("node_modules/@ventairy/astrolottie"),
    "junction",
  );
  await symlink(
    fileURLToPath(new URL("../node_modules/astro", import.meta.url)),
    file("node_modules/astro"),
    "junction",
  );
  await write("src/pages/index.astro", source);
  await build({
    root,
    base,
    configFile: false,
    logLevel: "silent",
    integrations: [astrolottie({ assets })],
  });
  return JSDOM.fragment(await read("dist/index.html"));
}

test("Astro serves the first frame for each instance before playback JavaScript runs", async (t) => {
  const app = await project(t);
  await app.write("src/art/unused.json", bouncingImage(pixelWebP(4200)));
  const page = await buildPage(app, {
    assets: [asset, "src/art/unused.json"],
    source: `---
import { Dot as AnimatedDot } from "virtual:astrolottie"
---
<AnimatedDot aria-label="Bouncing dot" />
<AnimatedDot autoplay={false} loop={false} stillFrame={5} speed={2} />
`,
  });
  await assert.rejects(readdir(app.file("src/gen")), { code: "ENOENT" });
  const scripts = await readdir(app.file("dist/_astro"));
  assert.ok(scripts.some((file) => file.includes("Dot.motion")));
  assert.ok(scripts.some((file) => file.includes("Dot.layers")));
  assert.ok(
    !scripts.some((file) => file.includes("Unused") || file.endsWith(".webp")),
    scripts.join(", "),
  );
  const instances = page.querySelectorAll('astro-lottie[data-lottie="Dot"]');
  assert.equal(instances.length, 2);
  const [automatic, manual] = instances;
  assert.equal(automatic.getAttribute("aria-label"), "Bouncing dot");
  assert.equal(automatic.dataset.lottieFrames, "12");
  assert.equal(automatic.dataset.lottieEffects, "1");
  assert.equal(automatic.dataset.lottieStill, "11");
  assert.equal(automatic.dataset.lottieManual, undefined);
  assert.equal(automatic.dataset.lottieOnce, undefined);
  assert.equal(manual.dataset.lottieManual, "");
  assert.equal(manual.dataset.lottieOnce, "");
  assert.equal(manual.dataset.lottieStill, "5");
  assert.equal(manual.dataset.lottieSpeed, "2");
  for (const instance of instances) {
    const svg = instance.querySelector("svg");
    assert.equal(svg.getAttribute("viewBox"), "0 0 32 32");
    assert.ok(svg.querySelector("ellipse, path, circle"));
    for (const [, reference] of svg.outerHTML.matchAll(/url\(#([^)]+)\)/g)) {
      assert.ok(svg.getElementById(reference));
    }
  }
  const ids = Array.from(page.querySelectorAll("[id]"), (element) => element.id);
  assert.equal(new Set(ids).size, ids.length);
});

test("Astro inlines images through 4 KiB and emits a shared URL above it", async (t) => {
  const app = await project(t);
  const small = pixelWebP(4096);
  const large = pixelWebP(4098);
  await app.write("src/art/small.json", bouncingImage(small));
  await app.write("src/art/large.json", bouncingImage(large));
  const page = await buildPage(app, {
    base: "/demo/",
    assets: [
      "src/art/small.json",
      "src/art/large.json",
      { src: "src/art/large.json", name: "Duplicate" },
    ],
    source: `---
import { Small, Large, Duplicate } from "virtual:astrolottie"
---
<Small /><Large /><Duplicate />
`,
  });
  const names = Array.from(
    page.querySelectorAll("astro-lottie"),
    (element) => element.dataset.lottie,
  );
  assert.deepEqual(names, ["Small", "Large", "Duplicate"]);
  const [inline, url, duplicate] = Array.from(
    page.querySelectorAll("astro-lottie svg image"),
    (image) => image.getAttribute("href") ?? image.getAttribute("xlink:href"),
  );
  assert.equal(inline, `data:image/webp;base64,${small.toString("base64")}`);
  assert.ok(url.startsWith("/demo/_astro/"), "expected a base-aware asset URL");
  assert.equal(duplicate, url);
  const files = await readdir(app.file("dist/_astro"));
  const images = files.filter((name) => name.endsWith(".webp"));
  assert.deepEqual(images, [url.slice("/demo/_astro/".length)]);
  assert.deepEqual(await readFile(app.file(`dist/_astro/${images[0]}`)), large);
});

test("sync reports an unsupported embedded PNG with its component and input path", async (t) => {
  const { write, sync } = await project(t);
  const source = JSON.parse(bouncingImage(pixelWebP(4098)));
  source.assets[0].p =
    "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=";
  await write(asset, JSON.stringify(source));
  await assert.rejects(sync(), /astrolottie: Dot \(src\/art\/dot\.json\): .*WebP/i);
});

test("sync leaves a project's own files untouched as inputs change", async (t) => {
  const { read, write, sync } = await project(t);
  const path = "src/gen/lotties/Dot.astro";
  const content = "<p>Owned by the project</p>";
  await write(path, content);
  await sync();
  await write(asset, "{");
  await assert.rejects(sync(), /dot\.json|Dot/);
  await sync([]);
  assert.equal(await read(path), content);
});

test("aliases watch the shared source and each link once", async (t) => {
  const { file, sync } = await project(t);
  const link = "src/art/link.json";
  await symlink(file(asset), file(link), "file");
  const inputs = await sync([asset, { src: asset, name: "Large" }, link]);
  assert.deepEqual(inputs, [file(asset), file(link)]);
});

test("an unsupported layer fails sync even if its component is never imported", async (t) => {
  const { write, sync } = await project(t);
  const unsupported = JSON.parse(bouncingDot());
  unsupported.layers.push({ ty: 1, ind: 2, ip: 0, op: 12, sw: 32, sh: 32, sc: "#000000" });
  await write("src/art/solid.json", JSON.stringify(unsupported));
  await assert.rejects(
    sync([asset, "src/art/solid.json"]),
    /astrolottie: Solid \(src\/art\/solid\.json\): .*layer/i,
  );
});

test("an alias must be a valid component identifier", async (t) => {
  const { sync } = await project(t);
  await assert.rejects(sync([{ src: asset, name: "../Escape" }]), /component name/);
});

test("an input symlink cannot reference a private file outside the project", async (t) => {
  const { file, sync } = await project(t);
  const other = await project(t);
  await symlink(other.file(asset), file("src/art/outside.json"), "file");
  await assert.rejects(sync(["src/art/outside.json"]), /escapes/);
});

test("names with the same spelling on a case-insensitive filesystem are rejected", async (t) => {
  const { sync } = await project(t);
  await assert.rejects(sync([asset, { src: asset, name: "DOT" }]), /unique/);
});

test("Astro provides typed named imports for inferred names and aliases", async (t) => {
  const app = await project(t);
  const paths = ["coin_flip", "rolling-toggle-off", "selectUserAvatar", "3d"].map(
    (name) => `src/art/${name}.json`,
  );
  for (const path of paths) await app.write(path, bouncingDot());
  await assert.rejects(app.sync(paths), /3d.json/);
  await buildPage(app, {
    assets: [...paths.slice(0, 3), { src: paths[3], name: "ThreeD" }],
    source: `---
import { ThreeD } from "virtual:astrolottie";
---
<ThreeD />`,
  });
  await app.write(
    "consumer.ts",
    `
import { CoinFlip, RollingToggleOff, SelectUserAvatar, ThreeD } from "virtual:astrolottie";
// @ts-expect-error Only configured names are available.
import { Missing } from "virtual:astrolottie";
for (const animation of [CoinFlip, RollingToggleOff, SelectUserAvatar, ThreeD]) {
  const props: Parameters<typeof animation>[0] = { speed: 1.5, loop: true };
  // @ts-expect-error Playback speed has to be numeric.
  const invalid: Parameters<typeof animation>[0] = { speed: "fast" };
}
`,
  );
  await app.write(
    "tsconfig.json",
    JSON.stringify({
      files: [".astro/types.d.ts", "consumer.ts"],
      compilerOptions: {
        module: "ESNext",
        moduleResolution: "Bundler",
        target: "ESNext",
        strict: true,
        skipLibCheck: true,
        noEmit: true,
        types: [],
      },
    }),
  );
  const tsc = new URL("./bin/tsc", import.meta.resolve("typescript/package.json"));
  execFileSync(process.execPath, [fileURLToPath(tsc)], { cwd: app.root, stdio: "inherit" });
});

test("different paths that infer the same name fail before any files are read", async (t) => {
  const { sync } = await project(t);
  await assert.rejects(sync(["one/coin_flip.json", "two/coin-flip.json"]), /CoinFlip/);
});
