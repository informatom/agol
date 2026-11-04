// Sends the window size to the server after a resize (Five in a row ready
// step, #022): the board size follows both players' windows until it is fixed.
// The size at connect time travels in the connect params (app.js).

import {Viewport, viewport} from "./board"

interface HookContext {
  pushEvent(event: string, payload: object): void
  onResize?: () => void
}

/** Calls `send` once things have been quiet for `wait` ms. */
export function debounce<T>(send: (value: T) => void, wait: number): (value: T) => void {
  let timer: ReturnType<typeof setTimeout> | undefined
  return (value: T) => {
    clearTimeout(timer)
    timer = setTimeout(() => send(value), wait)
  }
}

export const ViewportHook = {
  mounted(this: HookContext) {
    const send = debounce((size: Viewport) => this.pushEvent("viewport", size), 300)
    this.onResize = () => send(viewport())
    window.addEventListener("resize", this.onResize)
  },

  destroyed(this: HookContext) {
    if (this.onResize) window.removeEventListener("resize", this.onResize)
  },
}
