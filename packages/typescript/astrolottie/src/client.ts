import type { LayerPlan } from "langlottie";
import { createRenderer, type Timeline } from "langlottie/runtime";

import { isolateArtwork } from "./artwork.js";
import { reserve } from "./budget.js";
import { PlaybackClock } from "./clock.js";
import { compose, type LayerSource, supported } from "./compositor.js";
import type { paintContours } from "./contours.js";
import { preload, type Rendering } from "./preload.js";

export type { Timeline } from "langlottie/runtime";

type Loader = () => Promise<{ default: Timeline; holds?: readonly number[] }>;
const loaders = new Map<string, { load: Loader; layers?: LayerSource }>();
const registrations = new EventTarget();
const motion = matchMedia("(prefers-reduced-motion: reduce)");

function hasLayers(timeline: Timeline): timeline is LayerPlan {
  return "layers" in timeline;
}

declare global {
  interface HTMLElementTagNameMap {
    "astro-lottie": AstroLottieElement;
  }
}

/** Astro executes each component's script once, even if the page renders it many times. */
export function register(name: string, load: Loader, layers?: LayerSource) {
  loaders.set(name, { load, layers: layers && supported(layers) ? layers : undefined });
  if (!customElements.get("astro-lottie")) {
    customElements.define("astro-lottie", AstroLottieElement);
  } else {
    registrations.dispatchEvent(new Event(name));
  }
}

export class AstroLottieElement extends HTMLElement {
  #lifetime?: AbortController;
  #reduced = false;
  #clock?: PlaybackClock;
  #sheet?: ReturnType<typeof reserve>;
  #pendingFrame = 0;
  #visible = false;
  #playing?: boolean;
  #finished = false;
  #loading = false;
  #waitingForPreload = false;
  #rendering: Rendering = "layers";
  #area?: DOMRectReadOnly;
  #listeners?: WeakMap<EventListenerOrEventListenerObject, EventListener>;

  // Let the DOM manage capture, once, AbortSignal and duplicate registrations.
  // Only a listener that actually runs renews the request for continuous ticks.
  #onFrame(listener: EventListenerOrEventListenerObject) {
    this.#listeners ??= new WeakMap();
    const existing = this.#listeners.get(listener);
    if (existing) return existing;
    const notify: EventListener = (event) => {
      this.#clock?.observeFrames();
      if (typeof listener === "function") listener.call(this, event);
      else listener.handleEvent(event);
    };
    this.#listeners.set(listener, notify);
    return notify;
  }

  override addEventListener<K extends keyof HTMLElementEventMap>(
    type: K,
    listener: (this: HTMLElement, event: HTMLElementEventMap[K]) => void,
    options?: boolean | AddEventListenerOptions,
  ): void;
  override addEventListener(...args: Parameters<HTMLElement["addEventListener"]>): void;
  override addEventListener(
    ...[type, listener, options]: Parameters<HTMLElement["addEventListener"]>
  ) {
    if (type !== "frame" || !listener) return super.addEventListener(type, listener, options);
    if (typeof options === "object" && options?.signal?.aborted) return;
    super.addEventListener(type, this.#onFrame(listener), options);
    this.#clock?.observeFrames();
  }

  override removeEventListener<K extends keyof HTMLElementEventMap>(
    type: K,
    listener: (this: HTMLElement, event: HTMLElementEventMap[K]) => void,
    options?: boolean | EventListenerOptions,
  ): void;
  override removeEventListener(...args: Parameters<HTMLElement["removeEventListener"]>): void;
  override removeEventListener(
    ...[type, listener, options]: Parameters<HTMLElement["removeEventListener"]>
  ) {
    const wrapped = type === "frame" && listener ? this.#listeners?.get(listener) : undefined;
    super.removeEventListener(type, wrapped ?? listener, options);
  }

  get #position() {
    return this.#clock?.position ?? this.#pendingFrame;
  }

  /** Zero-based source frame at the playback position. */
  get currentFrame() {
    return Math.floor(this.#position);
  }

  get totalFrames() {
    return this.#clock?.frames ?? Number(this.dataset.lottieFrames);
  }

  /** Elapsed fraction of this iteration, including time within a frame. */
  get progress() {
    return this.#finished ? 1 : this.#position / this.totalFrames;
  }

  /** Visibility and reduced motion suspend the clock without changing playback intent. */
  get paused() {
    return !this.#playing;
  }

  get finished() {
    return this.#finished;
  }

  play() {
    if (this.#finished) this.seek(0);
    this.#playing = true;
    this.#update();
  }

  pause() {
    this.#playing = false;
    this.#update();
  }

  seek(frame: number) {
    if (!Number.isFinite(frame)) throw new RangeError("frame must be finite");
    const position = Math.min(Math.max(frame, 0), this.totalFrames - 1);
    this.#finished = false;
    if (this.#clock) this.#clock.seek(position);
    else this.#pendingFrame = position;
    if (this.#clock) this.#clock.surface.show(this.#displayFrame);
    else this.#prepare();
  }

  connectedCallback() {
    // Observe the entire group together even if some scripts are still loading.
    if (this.#lifetime) return;
    this.#lifetime = new AbortController();
    const { signal } = this.#lifetime;
    this.#playing ??= !this.hasAttribute("data-lottie-manual");
    motion.addEventListener("change", this.#syncMotion, { signal });
    document.addEventListener("visibilitychange", this.#update, { signal });

    if (!("IntersectionObserver" in window)) {
      this.#visible = true;
    } else {
      const selector = this.dataset.lottieObserve;
      const target = selector ? (this.closest(selector) ?? this) : this;
      this.#observe(target, signal);
    }
    this.#syncMotion();
  }

  #observe(target: Element, signal: AbortSignal) {
    // Preload manual animations too, so an interaction can start immediately.
    const manual = this.hasAttribute("data-lottie-manual");
    this.#waitingForPreload = !manual;
    preload(target, signal, {
      layers: () => loaders.get(this.dataset.lottie ?? "")?.layers,
      effects:
        manual || this.hasAttribute("data-lottie-once")
          ? 0
          : Number(this.dataset.lottieEffects ?? Infinity),
      prepare: (mode, area) => {
        this.#waitingForPreload = false;
        this.#rendering = mode;
        this.#area = area;
        this.#prepare();
      },
    });

    if (manual) {
      this.#visible = true;
      return;
    }
    const threshold = Number(this.dataset.lottieThreshold);
    const observer = new IntersectionObserver(
      (entries) => {
        const entry = entries.at(-1);
        if (signal.aborted || !entry) return;
        this.#visible = entry.isIntersecting && entry.intersectionRatio >= threshold;
        this.#update();
      },
      { threshold },
    );
    observer.observe(target);
    signal.addEventListener("abort", () => observer.disconnect());
  }

  disconnectedCallback() {
    this.#lifetime?.abort();
    this.#lifetime = undefined;
    this.#unbind();
    this.#visible = false;
    this.#loading = false;
    this.#waitingForPreload = false;
    delete this.dataset.lottieReady;
  }

  #unbind() {
    this.#sheet?.release();
    this.#sheet = undefined;
    const clock = this.#clock;
    if (!clock) return;
    this.#stopClock();
    this.#pendingFrame = clock.position;
    // Each renderer binds to the SVG as it was on the server.
    clock.surface.show(0);
    clock.surface.dispose?.();
    this.#clock = undefined;
  }

  // Keep the playback position separate from the reduced-motion still.
  get #displayFrame() {
    return this.#reduced ? Number(this.dataset.lottieStill) : this.#position;
  }

  #syncMotion = () => {
    const changed = motion.matches !== this.#reduced;
    if (changed) this.#stopClock();
    this.#reduced = motion.matches;
    if (this.#clock) {
      if (changed) this.#clock.surface.show(this.#displayFrame);
    } else if (this.#reduced || this.#position > 0) this.#prepare();
    this.#update();
  };

  async #prepare() {
    const name = this.dataset.lottie ?? "";
    const signal = this.#lifetime?.signal;
    if (this.#loading || this.#clock || !signal) return;
    this.#loading = true;
    const source = loaders.get(name);
    if (!source) {
      registrations.addEventListener(
        name,
        () => {
          this.#loading = false;
          this.#prepare();
        },
        { signal, once: true },
      );
      return;
    }
    let layers =
      this.#rendering !== "svg" && !this.#reduced && this.ownerDocument === document
        ? source.layers
        : undefined;
    const compact = this.#rendering === "contours";
    if (compact && !window.ResizeObserver) layers = undefined;
    if (layers?.atlas) {
      const size = compact ? layers.contours : layers.atlas;
      this.#sheet = size && reserve(size, this.#area);
      if (!this.#sheet) layers = undefined;
    }
    try {
      const pending = (layers ?? source).load();
      const [module, paint] =
        compact && layers
          ? await Promise.all([pending, import("./contours.js")])
          : ([await pending, undefined] as const);
      if (signal.aborted) return;
      const surface = this.#bind(module, paint?.paintContours);
      this.#sheet?.watch(this, () => this.#useSvg(source.load, signal), surface.resize);
    } catch (error) {
      if (signal.aborted) return;
      this.#loading = false;
      if (layers) {
        // A partially implemented browser API can reject an effect even
        // after feature detection. The original SVG is still available.
        this.#unbind();
        this.#rendering = "svg";
        this.#prepare();
        return;
      }
      this.dispatchEvent(new ErrorEvent("error", { error }));
      return;
    }
    this.#loading = false;
    this.#update();
    this.dataset.lottieReady = "";
    this.dispatchEvent(new Event("ready"));
  }

  #bind({ default: timeline, holds }: Awaited<ReturnType<Loader>>, paint?: typeof paintContours) {
    const svg = (this.shadowRoot ?? this).querySelector("svg");
    if (!svg) throw new Error("Missing inline Lottie SVG");
    const rate = (timeline.fps * Number(this.dataset.lottieSpeed)) / 1000;
    const once = this.hasAttribute("data-lottie-once");
    const native = hasLayers(timeline);
    if (native || timeline.tracks.length) isolateArtwork(this, svg);
    const surface = native
      ? compose(svg, timeline, rate, once, paint && this.#area && paint(svg, this.#area))
      : { show: createRenderer(svg, timeline) };
    this.#clock = new PlaybackClock({
      timeline,
      holds,
      rate,
      surface,
      once,
      tick: this.#tick,
    });
    this.#clock.seek(this.#pendingFrame);
    this.#clock.surface.show(this.#displayFrame);
    if (this.#listeners) this.#clock.observeFrames();
    return this.#clock.surface;
  }

  // Keep the old artwork and clock alive while the fallback loads. Change
  // surfaces at the current playback position without a second ready event.
  async #useSvg(load: Loader, signal: AbortSignal) {
    try {
      const module = await load();
      if (signal.aborted) return;
      this.#unbind();
      this.#bind(module);
      this.#update();
    } catch (error) {
      if (!signal.aborted) this.dispatchEvent(new ErrorEvent("error", { error }));
    }
  }

  #update = () => {
    if (!this.#playing || !this.#visible || this.#reduced || document.hidden) {
      this.#stopClock();
      return;
    }
    if (!this.#clock) {
      // Browsers can deliver the viewport observer before the preload batch.
      if (!this.#waitingForPreload) this.#prepare();
    } else if (!this.#clock.active) {
      this.setAttribute("data-lottie-playing", "");
      this.#clock.start();
    }
  };

  #stopClock() {
    if (!this.#clock?.active) return;
    this.#clock.stop();
    if (this.#clock.surface.play) this.#clock.surface.show(this.#displayFrame);
    this.removeAttribute("data-lottie-playing");
  }

  #tick = (finished: boolean) => {
    if (finished) {
      this.#finished = true;
      this.#playing = false;
      this.removeAttribute("data-lottie-playing");
    }
    this.dispatchEvent(new Event("frame"));
    if (this.#finished) this.dispatchEvent(new Event("finish"));
  };
}
