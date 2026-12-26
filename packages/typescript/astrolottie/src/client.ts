import { createRenderer, type Timeline } from "langlottie/runtime";

export type { Timeline } from "langlottie/runtime";

type Loader = () => Promise<{ default: Timeline }>;
const loaders = new Map<string, Loader>();
const registrations = new EventTarget();
// Extend both the viewport and any nested scroll containers for preloading only.
const preloadMargins = { rootMargin: "1000px", scrollMargin: "1000px" };

declare global {
  interface HTMLElementTagNameMap {
    "astro-lottie": AstroLottieElement;
  }
}

/** Astro executes each component's script once, even if the page renders it many times. */
export function register(name: string, load: Loader) {
  loaders.set(name, load);
  if (!customElements.get("astro-lottie")) {
    customElements.define("astro-lottie", AstroLottieElement);
  } else {
    registrations.dispatchEvent(new Event(name));
  }
}

export class AstroLottieElement extends HTMLElement {
  #lifetime?: AbortController;
  #motion = matchMedia("(prefers-reduced-motion: reduce)");
  #render?: (frame: number) => void;
  #rate = 0;
  #frame = 0;
  #visible = false;
  #playing?: boolean;
  #finished = false;
  #loading = false;
  #previous?: number;
  #request?: number;

  /** Zero-based source frame at the playback position. */
  get currentFrame() {
    return Math.floor(this.#frame);
  }

  get totalFrames() {
    return Number(this.dataset.lottieFrames);
  }

  /** Elapsed fraction of this iteration, including time within a frame. */
  get progress() {
    return this.#finished ? 1 : this.#frame / this.totalFrames;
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
    this.#frame = Math.min(Math.max(frame, 0), this.totalFrames - 1);
    this.#finished = false;
    this.#previous = undefined;
    if (this.#render) this.#render(this.#displayFrame);
    else this.#prepare();
  }

  connectedCallback() {
    // A different animation's script may have registered the custom element first.
    if (this.#lifetime) return;
    this.#lifetime = new AbortController();
    const { signal } = this.#lifetime;
    const name = this.dataset.lottie ?? "";
    if (loaders.has(name)) this.#watch(signal);
    else registrations.addEventListener(name, () => this.#watch(signal), { signal, once: true });
  }

  #watch(signal: AbortSignal) {
    this.#playing ??= !this.hasAttribute("data-lottie-manual");
    this.#motion.addEventListener("change", this.#syncMotion, { signal });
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
    const preload = new IntersectionObserver((entries) => {
      if (signal.aborted || !entries.at(-1)?.isIntersecting) return;
      preload.disconnect();
      this.#prepare();
    }, preloadMargins);
    preload.observe(target);
    signal.addEventListener("abort", () => preload.disconnect());

    if (this.hasAttribute("data-lottie-manual")) {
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
    this.#stopClock();
    this.#visible = false;
    this.#loading = false;
    // A new renderer binds to the server's first frame on reconnection.
    this.#render?.(0);
    this.#render = undefined;
    delete this.dataset.lottieReady;
  }

  // Keep the playback position separate from the reduced-motion still.
  get #displayFrame() {
    return this.#motion.matches ? Number(this.dataset.lottieStill) : this.#frame;
  }

  #syncMotion = () => {
    if (this.#render) this.#render(this.#displayFrame);
    else if (this.#motion.matches || this.#frame > 0) this.#prepare();
    this.#update();
  };

  async #prepare() {
    const load = loaders.get(this.dataset.lottie ?? "");
    const signal = this.#lifetime?.signal;
    if (this.#loading || this.#render || !load || !signal) return;
    this.#loading = true;
    try {
      const { default: timeline } = await load();
      if (signal.aborted) return;
      const svg = this.querySelector("svg");
      if (!svg) throw new Error("Missing inline Lottie SVG");
      const render = createRenderer(svg, timeline);
      render(this.#displayFrame);
      this.#render = render;
      this.#rate = (timeline.fps * Number(this.dataset.lottieSpeed)) / 1000;
    } catch (error) {
      if (signal.aborted) return;
      this.#loading = false;
      this.dispatchEvent(new ErrorEvent("error", { error }));
      return;
    }
    this.#loading = false;
    this.#update();
    this.dataset.lottieReady = "";
    this.dispatchEvent(new Event("ready"));
  }

  #update = () => {
    if (!this.#playing || !this.#visible || this.#motion.matches || document.hidden) {
      this.#stopClock();
      return;
    }
    if (!this.#render) this.#prepare();
    else if (this.#request === undefined) this.#request = requestAnimationFrame(this.#tick);
  };

  #stopClock() {
    if (this.#request !== undefined) cancelAnimationFrame(this.#request);
    this.#request = undefined;
    this.#previous = undefined;
  }

  #tick = (time: number) => {
    this.#request = undefined;
    this.#frame += (time - (this.#previous ?? time)) * this.#rate;
    this.#previous = time;
    const totalFrames = this.totalFrames;
    if (this.#frame >= totalFrames) {
      if (this.hasAttribute("data-lottie-once")) {
        this.#frame = totalFrames - 1;
        this.#finished = true;
        this.#playing = false;
      } else {
        this.#frame %= totalFrames;
      }
    }
    this.#render?.(this.#frame);
    this.dispatchEvent(new Event("frame"));
    if (this.#finished) {
      this.#stopClock();
      this.dispatchEvent(new Event("finish"));
    } else {
      this.#update();
    }
  };
}
