import type { Timeline } from "langlottie/runtime";

import { schedule, unschedule } from "./scheduler.js";

export interface Surface {
  show(frame: number): void;
  position?(): number | undefined;
  update?(frame: number): void;
  resize?(area: DOMRectReadOnly): void;
  play?(time: number, frame: number): void;
  dispose?(): void;
}

interface Playback {
  timeline: Timeline;
  holds?: readonly number[];
  rate: number;
  surface: Surface;
  once: boolean;
  tick: (finished: boolean) => void;
}

// Pairs of [first identical frame, next change). A seek or loop can
// land anywhere within a span.
function nextChange(spans: readonly number[], frame: number) {
  let low = 0;
  let high = spans.length / 2;
  while (low < high) {
    const mid = (low + high) >>> 1;
    const start = spans[mid * 2];
    if (start !== undefined && start <= frame) low = mid + 1;
    else high = mid;
  }
  return Math.max(Math.floor(frame) + 1, spans[low * 2 - 1] ?? 0);
}

// Only elapsed time advances the source clock. A timeout skips browser
// callbacks during identical poses, but never sets the frame or paints.
export class PlaybackClock {
  readonly frames: number;
  readonly #rate: number;
  readonly #holds?: readonly number[];
  readonly #constant: boolean;
  readonly #once: boolean;
  readonly #tick: Playback["tick"];
  readonly surface: Surface;

  #frame = 0;
  #previous?: number;
  #queued = false;
  #timer?: number;
  #sleepUntil?: number;
  #observed = false;

  constructor({ timeline, holds, rate, surface, once, tick }: Playback) {
    this.frames = timeline.frames;
    this.surface = surface;
    this.#rate = rate;
    this.#constant = timeline.tracks.length === 0 && !surface.update;
    this.#holds = holds;
    this.#once = once;
    this.#tick = tick;
  }

  get position() {
    if (this.#sleepUntil === undefined || this.#previous === undefined) return this.#frame;
    // Read the presented pose for native playback. A static SVG may have
    // a frozen document timeline and must keep using monotonic time.
    const native = this.surface.position?.();
    const frame =
      native ?? this.#frame + Math.max(0, performance.now() - this.#previous) * this.#rate;
    if (this.#sleepUntil === Infinity) return frame % this.frames;
    // Animation.currentTime includes earlier iterations. A finite sleep
    // covers only this pose in this iteration, even if the compositor lags.
    const local = native !== undefined && !this.#once ? native % this.frames : frame;
    return Math.min(this.#sleepUntil * (1 - Number.EPSILON), Math.max(this.#frame, local));
  }

  get active() {
    return this.#queued || this.#sleepUntil !== undefined;
  }

  observeFrames() {
    this.#observed = true;
    if (this.#sleepUntil !== undefined) this.#wake();
  }

  seek(frame: number) {
    if (this.#sleepUntil !== undefined) this.#wake();
    this.#sleepUntil = undefined;
    this.#frame = frame;
    this.#previous = undefined;
  }

  start() {
    if (this.#queued) return;
    this.#queued = true;
    schedule(this.#advance);
  }

  stop() {
    this.#frame = this.position;
    this.#sleepUntil = undefined;
    this.#previous = undefined;
    if (this.#timer !== undefined) window.clearTimeout(this.#timer);
    if (this.#queued) unschedule(this.#advance);
    this.#timer = undefined;
    this.#queued = false;
  }

  #wake = () => {
    if (this.#timer !== undefined) window.clearTimeout(this.#timer);
    this.#timer = undefined;
    this.start();
  };

  #sleep(time: number) {
    if (this.#constant && !this.#once) {
      this.#sleepUntil = Infinity;
      return true;
    }
    if (!this.#holds && !this.#constant && this.#rate >= 1 / 64) return false;
    const end = this.#constant
      ? this.frames
      : this.#holds
        ? nextChange(this.#holds, this.#frame)
        : Math.floor(this.#frame) + 1;
    const duration = (end - this.#frame) / this.#rate;
    if (duration <= 64) return false;
    const remaining = duration - (performance.now() - time);
    if (remaining <= 64) return false;
    // Leave two refreshes at 60 Hz for the normal clock to take over.
    this.#sleepUntil = end;
    this.#timer = window.setTimeout(this.#wake, Math.min(remaining - 34, 2 ** 31 - 1));
    return true;
  }

  #advance = (time: number) => {
    this.#queued = false;
    this.#sleepUntil = undefined;
    if (this.#previous === undefined) this.surface.play?.(time, this.#frame);
    this.#frame += (time - (this.#previous ?? time)) * this.#rate;
    this.#previous = time;
    if (this.#frame >= this.frames) {
      if (this.#once) {
        this.#previous = undefined;
        this.#frame = this.frames - 1;
        this.surface.show(this.#frame);
        this.#tick(true);
        return;
      }
      this.#frame %= this.frames;
    }
    // Queue first so a listener can pause or detach synchronously.
    if (this.#observed || !this.#sleep(time)) this.start();
    this.#observed = false;
    if (!this.surface.play) this.surface.show(this.#frame);
    else this.surface.update?.(this.#frame);
    this.#tick(false);
  };
}
