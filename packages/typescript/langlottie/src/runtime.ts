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

/** Locate a key after a seek, a dropped frame or a loop. */
function findKey(starts: readonly number[], frame: number) {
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
    key = frame === end ? key + 1 : findKey(starts, frame);
    start = starts[key] ?? 0;
    end = starts[key + 1] ?? Infinity;
    const value = values[key];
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

  let previous = 0;
  return (position: number) => {
    if (!Number.isFinite(position)) throw new RangeError("frame must be finite");
    const frame = Math.min(timeline.frames - 1, Math.max(0, Math.floor(position)));
    if (frame === previous) return;
    previous = frame;
    for (const apply of tracks) apply(frame);
  };
}
