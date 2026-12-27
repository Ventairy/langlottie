/** One SVG attribute, with runs of identical frames collapsed into a single key. */
export interface Track {
  readonly node: number;
  readonly attribute: string;
  readonly starts: readonly number[];
  readonly values: readonly (string | null)[];
}

export interface Timeline {
  readonly frames: number;
  readonly fps: number;
  readonly tracks: readonly Track[];
}

// Sparse timelines share one packed list of changed track indices across all
// instances. The range [offsets[f], offsets[f+1]) contains frame f's changes.
interface Changes {
  offsets: Uint16Array | Uint32Array;
  indices: Uint16Array | Uint32Array;
}

const schedules = new WeakMap<Timeline, Changes | null>();

function schedule(timeline: Timeline) {
  const { tracks, frames } = timeline;
  if (tracks.length < 16) return;
  const cached = schedules.get(timeline);
  if (cached !== undefined) return cached;

  const count = tracks.reduce((sum, { starts }) => sum + starts.length - 1, 0);
  // Dense timelines cost less to scan, and need no second copy of the keys.
  if (count > (frames * tracks.length) / 4 || frames > 36_000) {
    schedules.set(timeline, null);
    return;
  }
  const offsets = count < 65536 ? new Uint16Array(frames + 1) : new Uint32Array(frames + 1);
  const indices = tracks.length < 65536 ? new Uint16Array(count) : new Uint32Array(count);
  for (const { starts } of tracks) {
    for (const start of starts) {
      if (start > 0) offsets[start] = (offsets[start] ?? 0) + 1;
    }
  }
  // Count up to the end of each range, then fill backwards in drawing order.
  let end = 0;
  for (let i = 0; i <= frames; i++) {
    end += offsets[i] ?? 0;
    offsets[i] = end;
  }
  for (let index = tracks.length - 1; index >= 0; index--) {
    for (const start of tracks[index]?.starts ?? []) {
      if (start === 0) continue;
      const offset = (offsets[start] ?? 0) - 1;
      offsets[start] = offset;
      indices[offset] = index;
    }
  }
  const changes = { offsets, indices };
  schedules.set(timeline, changes);
  return changes;
}

/** Locate a key after a seek, a dropped frame or a loop. */
function findKey(starts: readonly number[], frame: number, previous: number, end: number) {
  // At 20–30 Hz a 60 fps source commonly advances two or three keys.
  // Walk only short gaps. Large seeks still take logarithmic time.
  if (frame > end && frame - end < 6) {
    let key = previous + 1;
    while ((starts[key + 1] ?? Infinity) <= frame) key++;
    return key;
  }
  if (frame === 0) return 0;
  let low = 0;
  let high = starts.length;
  while (low + 1 < high) {
    const mid = (low + high) >>> 1;
    const start = starts[mid];
    if (start !== undefined && start <= frame) low = mid;
    else high = mid;
  }
  return low;
}

function bind(element: Element, { attribute, starts, values }: Track) {
  // The server has already applied the first key. A normal forward tick
  // needs only two range checks and never reads back from the DOM.
  let key = 0;
  let start = 0;
  let end = starts[1] ?? Infinity;
  return (frame: number) => {
    if (frame >= start && frame < end) return;
    const previous = key;
    key = frame === end ? key + 1 : findKey(starts, frame, key, end);
    start = starts[key] ?? 0;
    end = starts[key + 1] ?? Infinity;
    const value = values[key];
    if (previous + 1 !== key && value === values[previous]) return;
    if (value == null) element.removeAttribute(attribute);
    else element.setAttribute(attribute, value);
  };
}

/** Bind a compiled timeline to one SVG. Each instance has its own playback state. */
export function createRenderer(svg: SVGSVGElement, timeline: Timeline) {
  const nodes = svg.querySelectorAll("[data-ll]");
  const tracks = timeline.tracks.map((track) => {
    const element = nodes[track.node];
    if (!element) throw new Error("Timeline and SVG do not match");
    return bind(element, track);
  });
  const changes = schedule(timeline);

  let previous = 0;
  return (position: number) => {
    if (!Number.isFinite(position)) throw new RangeError("frame must be finite");
    const frame = Math.min(timeline.frames - 1, Math.max(0, Math.floor(position)));
    if (frame === previous) return;
    const from = previous;
    previous = frame;
    if (changes) {
      const { offsets, indices } = changes;
      const start = offsets[Math.min(from, frame) + 1] ?? 0;
      const end = offsets[Math.max(from, frame) + 1] ?? 0;
      if (end - start < tracks.length) {
        for (let i = start; i < end; i++) tracks[indices[i] ?? 0]?.(frame);
        return;
      }
    }
    for (const apply of tracks) apply(frame);
  };
}
