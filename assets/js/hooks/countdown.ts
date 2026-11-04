// Ticks a countdown in the browser (Five in a row turn timer #033, leave
// countdown #024). The server renders `data-ends-in` (ms left when rendered)
// and the starting text; this hook counts down from there once a second.
// Using "ms left" instead of a timestamp avoids clock differences between
// server and browser.

/** Whole seconds left, never negative; 0.2 s left still shows as 1 s. */
export function secondsLeft(deadline: number, now: number): number {
  return Math.max(0, Math.ceil((deadline - now) / 1000))
}

interface HookContext {
  el: HTMLElement
  deadline?: number
  timer?: ReturnType<typeof setInterval>
}

function start(this: HookContext) {
  const endsIn = Number(this.el.dataset.endsIn)
  clearInterval(this.timer)
  if (!Number.isFinite(endsIn) || this.el.dataset.endsIn === "") return
  const deadline = Date.now() + endsIn
  const tick = () => {
    this.el.textContent = `${secondsLeft(deadline, Date.now())} s`
  }
  tick()
  this.timer = setInterval(tick, 250)
}

export const CountdownHook = {
  mounted: start,
  updated: start,
  destroyed(this: HookContext) {
    clearInterval(this.timer)
  },
}
