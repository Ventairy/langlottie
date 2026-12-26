import { execFileSync } from "node:child_process";
import { copyFileSync } from "node:fs";
import { fileURLToPath } from "node:url";

const core = new URL("../../../../core/", import.meta.url);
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
