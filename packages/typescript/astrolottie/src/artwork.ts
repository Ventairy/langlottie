let styles: CSSStyleSheet | undefined;

export function canIsolate() {
  return (
    typeof window.Element.prototype.attachShadow === "function" &&
    typeof window.CSSStyleSheet?.prototype.replaceSync === "function" &&
    "adoptedStyleSheets" in window.ShadowRoot.prototype
  );
}

function containerUnits() {
  return window.CSS.supports("container-type", "size") && window.CSS.supports("width", "1cqw");
}

export function canSizeLayers() {
  return (
    containerUnits() ||
    (typeof window.ResizeObserver === "function" && window.CSS.supports("aspect-ratio", "1"))
  );
}

// Match the poster's xMidYMid meet inside any host, including a letterbox.
// Older Android WebViews support Web Animations but lack container units.
// Observe the fixed viewport there, never the transformed artwork.
export function sizeLayers(viewport: HTMLElement, clip: HTMLElement, aspect: number) {
  if (containerUnits()) {
    clip.style.width = `min(100cqw, ${100 * aspect}cqh)`;
    return;
  }
  clip.classList.add("measured");
  const observer = new window.ResizeObserver(([entry]) => {
    if (!entry) return;
    const { width, height } = entry.contentRect;
    clip.style.width = `${Math.min(width, height * aspect)}px`;
    clip.style.setProperty("--w", `${width}px`);
    clip.style.setProperty("--h", `${height}px`);
  });
  observer.observe(viewport);
  return observer;
}

// Keep the first frame in the HTML. Once playback is ready, move the
// original SVG so page-wide observers don't follow every animated path.
export function isolateArtwork(host: HTMLElement, svg: SVGSVGElement) {
  if (!canIsolate() || host.ownerDocument !== document) return;
  if (!styles) {
    styles = new window.CSSStyleSheet();
    styles.replaceSync(`
      svg { display: block; width: 100%; height: 100%; }
      /* Keep changing SVGs from repainting their neighbors. Release the
         layer on pause. Native drawings already have their own planes. */
      :host([data-lottie-playing]) > svg { transform: translateZ(0); }
      :host([data-lottie-playing]) > svg[data-ll-plane],
      :host([data-lottie-playing]) > svg [data-ll-plane] { will-change: transform; }
      .viewport { position: relative; display: grid; place-items: center; width: 100%; height: 100%; container-type: size; }
      .clip { position: absolute; overflow: clip; aspect-ratio: inherit; }
      .layer { position: absolute; inset: 0; transform-origin: 0 0; }
      /* Preserve the poster's viewport. Sizing the SVG to the letterboxed
         clip would round fractional pixels before applying the viewBox. */
      .layer svg {
        position: absolute;
        overflow: visible;
        width: 100cqw !important;
        height: 100cqh !important;
        left: calc(50% - 50cqw);
        top: calc(50% - 50cqh);
      }
      .measured .layer svg {
        width: var(--w) !important;
        height: var(--h) !important;
        left: calc(50% - var(--w) / 2);
        top: calc(50% - var(--h) / 2);
      }
      .blend { isolation: isolate; }
      .blend > svg + svg { mix-blend-mode: plus-lighter; }
      .anchored > svg > g { transform: var(--anchor); }
      /* On low-density displays, resampling the SVG softens small photos.
         Sample the original image there. Extra layers on high-density
         mobile screens cost more than they save. */
      @media (max-resolution: 1.5dppx) {
        :host([data-lottie-playing]) .anchored > svg > g > image:only-child { will-change: transform; }
      }
      .alpha > svg > g { opacity: 1; display: block !important; }
    `);
  }
  const root = host.shadowRoot ?? host.attachShadow({ mode: "open", clonable: true });
  root.adoptedStyleSheets = [styles];
  if (svg.parentNode === root) return;
  root.append(svg);

  // Older WebViews keep resolving local paint URLs against the document
  // after adoption. Bind them once in the new tree, before splitting layers.
  const references = '[fill^="url("], [stroke^="url("], [mask], [clip-path], [filter]';
  for (const node of svg.querySelectorAll(references)) {
    for (const { name, value } of node.attributes) {
      if (value.startsWith("url(#")) node.setAttribute(name, value);
    }
  }
}
