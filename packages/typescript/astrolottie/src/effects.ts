import type { LayerPlan } from "langlottie";

type Motion = NonNullable<LayerPlan["layers"][number]["animation"]>;

// Cloning a parsed effect avoids parsing hundreds of CSS transforms for
// each instance. Never cache a target element, clock, or playback options.
const templates = new WeakMap<Motion, WeakRef<KeyframeEffect>>();

export function animate(target: Element, motion: Motion, timing: OptionalEffectTiming) {
  let template = templates.get(motion)?.deref();
  if (!template) {
    // Discrete boundaries are authored frames, even on high refresh displays.
    template = new window.KeyframeEffect(null, { ...motion, easing: "steps(1,end)" });
    templates.set(motion, new WeakRef(template));
  }
  const effect = new window.KeyframeEffect(template);
  effect.target = target;
  effect.updateTiming(timing);
  return new window.Animation(effect);
}
