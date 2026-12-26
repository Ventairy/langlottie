import { execFileSync } from "node:child_process";
import { copyFileSync } from "node:fs";
import { homedir } from "node:os";
import { resolve } from "node:path";
import { fileURLToPath } from "node:url";

const core = new URL("../../../../core/", import.meta.url);
// Rust embeds source locations in diagnostics, including paths inside dependencies.
const flags = [
  `--remap-path-prefix=${homedir()}=/home`,
  `--remap-path-prefix=${process.env.CARGO_HOME || resolve(homedir(), ".cargo")}=/cargo`,
  `--remap-path-prefix=${process.env.RUSTUP_HOME || resolve(homedir(), ".rustup")}=/rustup`,
  `--remap-path-prefix=${resolve(fileURLToPath(core))}=/langlottie/core`,
];
execFileSync(
  "cargo",
  [
    "build",
    "--locked",
    "--release",
    "--target-dir",
    "target",
    "--target",
    "wasm32-unknown-unknown",
  ],
  {
    cwd: fileURLToPath(core),
    env: { ...process.env, CARGO_ENCODED_RUSTFLAGS: flags.join("\x1f") },
    stdio: "inherit",
  },
);
copyFileSync(
  new URL("target/wasm32-unknown-unknown/release/langlottie_core.wasm", core),
  new URL("../dist/core.wasm", import.meta.url),
);
copyFileSync(
  new URL("THIRD_PARTY_NOTICES", core),
  new URL("../dist/THIRD_PARTY_NOTICES", import.meta.url),
);
