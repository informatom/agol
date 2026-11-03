// Draws the Game of Life board on a <canvas> (backlog #008, #019).
//
// The server pushes a "board" event per generation. `cells` is the board as
// base64: one byte per cell, row by row, 0 = dead, 1.. = colour.
//
// Colours come from CSS variables of the active theme (paper / matrix) and are
// re-read when the theme changes. Cells that died in the last generation are
// drawn as faint "ghosts": a phosphor trail in matrix, e-ink ghosting in paper.

export interface BoardEvent {
  cells: string
  generation: number
}

/** The subset of CanvasRenderingContext2D we use; easy to fake in tests. */
export interface Ctx2D {
  fillStyle: string | CanvasGradient | CanvasPattern
  fillRect(x: number, y: number, w: number, h: number): void
}

export interface BoardOptions {
  width: number
  height: number
  cellSize: number
  background: string
  /** Colour for cells that were alive in the previous generation but not now. */
  ghost: string
  /** Colour per cell value; index 0 (dead) is unused. */
  colours: string[]
}

export function decodeCells(base64: string): Uint8Array {
  const raw = atob(base64)
  const cells = new Uint8Array(raw.length)
  for (let i = 0; i < raw.length; i++) cells[i] = raw.charCodeAt(i)
  return cells
}

export function drawBoard(
  ctx: Ctx2D,
  cells: Uint8Array,
  previous: Uint8Array | null,
  opts: BoardOptions,
): void {
  const {width, height, cellSize, background, ghost, colours} = opts
  if (cells.length !== width * height) {
    throw new Error(`expected ${width * height} cells, got ${cells.length}`)
  }
  const prev = previous && previous.length === cells.length ? previous : null

  ctx.fillStyle = background
  ctx.fillRect(0, 0, width * cellSize, height * cellSize)

  // Leave a 1 px gap so the grid stays visible.
  const size = cellSize > 2 ? cellSize - 1 : cellSize
  const rect = (i: number) =>
    ctx.fillRect((i % width) * cellSize, Math.floor(i / width) * cellSize, size, size)

  if (prev) {
    ctx.fillStyle = ghost
    for (let i = 0; i < cells.length; i++) {
      if (cells[i] === 0 && prev[i] !== 0) rect(i)
    }
  }

  let current = ""
  for (let i = 0; i < cells.length; i++) {
    const value = cells[i]
    if (value === 0) continue
    const colour = colours[value] ?? colours[1]
    if (colour !== current) {
      ctx.fillStyle = colour
      current = colour
    }
    rect(i)
  }
}

/** Reads board options from the canvas' data attributes and the theme's CSS variables. */
export function optionsFromElement(el: HTMLElement): BoardOptions {
  const style = getComputedStyle(el)
  const css = (name: string, fallback: string) => style.getPropertyValue(name).trim() || fallback
  return {
    width: Number(el.dataset.width),
    height: Number(el.dataset.height),
    cellSize: Number(el.dataset.cellSize),
    background: css("--board-background", "#000000"),
    ghost: css("--board-ghost", "rgba(0, 255, 65, 0.14)"),
    colours: ["", css("--board-colour-1", "#00ff41"), css("--board-colour-2", "#00e5ff")],
  }
}

interface HookContext {
  el: HTMLElement
  handleEvent(event: string, callback: (payload: BoardEvent) => void): void
  observer?: MutationObserver
}

export const BoardHook = {
  mounted(this: HookContext) {
    const canvas = this.el as HTMLCanvasElement
    const ctx = canvas.getContext("2d")
    if (!ctx) return
    let opts = optionsFromElement(canvas)
    let cells: Uint8Array | null = null
    let previous: Uint8Array | null = null

    const redraw = () => cells && drawBoard(ctx, cells, previous, opts)

    this.handleEvent("board", (payload) => {
      previous = cells
      cells = decodeCells(payload.cells)
      redraw()
    })

    // Theme switch (paper / system / matrix): pick up the new colours right away.
    this.observer = new MutationObserver(() => {
      opts = optionsFromElement(canvas)
      redraw()
    })
    this.observer.observe(document.documentElement, {attributes: true, attributeFilter: ["data-theme"]})
  },

  destroyed(this: HookContext) {
    this.observer?.disconnect()
  },
}
