// Players that require script updates share the browser's frame callback.
// Separate queues let a listener pause, detach or restart a sibling safely.
let pending = new Set<FrameRequestCallback>();
let running = new Set<FrameRequestCallback>();
let request: number | undefined;

function render(time: number) {
  request = undefined;
  const next = running;
  running = pending;
  pending = next;
  for (const publish of running) {
    running.delete(publish);
    try {
      publish(time);
    } catch (error) {
      window.reportError(error);
    }
  }
}

export function schedule(frame: FrameRequestCallback) {
  pending.add(frame);
  request ??= requestAnimationFrame(render);
}

export function unschedule(frame: FrameRequestCallback) {
  pending.delete(frame);
  running.delete(frame);
  if (request !== undefined && !pending.size) {
    cancelAnimationFrame(request);
    request = undefined;
  }
}
