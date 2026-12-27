import type { Timeline } from "langlottie/runtime";

export function literal(value: unknown) {
  return JSON.stringify(value)
    .replaceAll("<", "\\u003c")
    .replaceAll("\u2028", "\\u2028")
    .replaceAll("\u2029", "\\u2029");
}

// Only the union of the tracks matters. A whole scene can sleep until
// the next change even if the individual attributes have different keys.
export function holds({ frames, tracks }: Timeline) {
  const changes = new Uint8Array(frames);
  for (const { starts } of tracks) for (const frame of starts) changes[frame] = 1;
  const spans: number[] = [];
  let start = 0;
  for (let end = 1; end <= frames; end++) {
    if (end !== frames && !changes[end]) continue;
    if (end - start > 2) spans.push(start, end);
    start = end;
  }
  return spans.length ? `export const holds=${literal(spans)};` : "";
}

// Build JS literals, interning shared tracks and repeated long transforms.
// The browser gets ordinary arrays ready to use, without an unpacking pass.
function dataModule(data: Timeline) {
  const seen = new Set<string>();
  const shared = new Map<string, string>();
  const declarations: string[] = [];

  function emit(value: unknown, count: boolean): string {
    // Atomic arrays can be reused as a whole, including the arrays of
    // timestamps shared between drawings with different motion.
    const candidate =
      (typeof value === "string" && value.length >= 24) ||
      (Array.isArray(value) &&
        value.length > 1 &&
        value.every((v) => v === null || typeof v !== "object"));
    const key = candidate ? literal(value) : undefined;
    if (key) {
      if (count && seen.has(key)) {
        shared.set(key, "");
        return "";
      }
      if (count) seen.add(key);
      const name = shared.get(key);
      if (name) return name;
    }
    let code: string;
    if (Array.isArray(value)) {
      code = `[${value.map((v) => emit(v, count)).join(",")}]`;
    } else if (value && typeof value === "object") {
      const fields = Object.entries(value).filter(([, v]) => v !== undefined);
      code = `{${fields.map(([k, v]) => `${literal(k)}:${emit(v, count)}`).join(",")}}`;
    } else {
      code = literal(value);
    }
    if (!count && key && shared.has(key)) {
      const name = `a${declarations.length}`;
      declarations.push(`const ${name}=${code};`);
      shared.set(key, name);
      return name;
    }
    return code;
  }

  emit(data, true);
  const body = emit(data, false);
  return `${declarations.join("\n")}\nexport default ${body};`;
}

export function motionModule(timeline: Timeline) {
  const spans = "layers" in timeline && !timeline.tracks.length ? "" : holds(timeline);
  return spans + dataModule(timeline);
}
