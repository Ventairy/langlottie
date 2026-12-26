import { readFileSync } from "node:fs";
import type { Composition } from "./model.js";

interface Compiler extends WebAssembly.Exports {
  memory: WebAssembly.Memory;
  ll_alloc(length: number): number;
  ll_free(pointer: number, length: number): void;
  ll_compile_web(pointer: number, length: number): number;
}

// Only the Node entrypoint loads WebAssembly. No compiler code ships to browsers.
const module = new WebAssembly.Module(readFileSync(new URL("./core.wasm", import.meta.url)));
const core = new WebAssembly.Instance(module).exports as Compiler;

export function normalize(source: string): Composition {
  const bytes = Buffer.from(source);
  const input = core.ll_alloc(bytes.length);
  try {
    new Uint8Array(core.memory.buffer, input, bytes.length).set(bytes);
    return readResult(core.ll_compile_web(input, bytes.length));
  } finally {
    core.ll_free(input, bytes.length);
  }
}

// The compiler can grow memory. Read the new buffer after compilation and
// release the entire allocation, including the length and status in core/src/abi.rs.
function readResult(pointer: number): Composition {
  const headerSize = 5;
  const { buffer } = core.memory;
  const header = new DataView(buffer, pointer, headerSize);
  const size = header.getUint32(0, true);
  try {
    const text = Buffer.from(buffer, pointer + headerSize, size).toString();
    const status = header.getUint8(4);
    switch (status) {
      case 0:
        return JSON.parse(text);
      case 1:
        throw new SyntaxError(text);
      case 2:
        throw new SyntaxError(`Unsupported: ${text}`);
      default:
        throw new Error(`Unknown Langlottie status ${status}`);
    }
  } finally {
    core.ll_free(pointer, headerSize + size);
  }
}
