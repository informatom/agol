// Draws the Game of Life board on a <canvas> (backlog #008, #019).
//
// The server pushes a "board" event per generation. `cells` is the board as
// base64: one byte per cell, row by row, 0 = dead, 1.. = colour.
//
// Colours come from CSS variables of the active theme (paper / matrix) and are
// re-read when the theme changes. Cells that died in the last generation are
// drawn as faint "ghosts": a phosphor trail in matrix, e-ink ghosting in paper.
//
// The board size follows the viewer's window (backlog #001): the window size is
// sent when connecting (see app.js) and after a resize; the server picks the
// size of the next game and sends it along with every generation.

export interface BoardEvent {
  cells: string
  width: number
  height: number
  generation: number
}

export interface Viewport {
  width: number
  height: number
}

/**
 * The size of the browser window in px. Uses innerWidth/innerHeight, which
 * don't shrink when the first render briefly shows scrollbars (the pages
 * themselves never scroll: .agol-screen hides overflow).
 */
export function viewport(): Viewport {
  return {width: window.innerWidth, height: window.innerHeight}
}

/** Options for a board of a new size; returns the same object if nothing changed. */
export function resize(opts: BoardOptions, width: number, height: number): BoardOptions {
  return opts.width === width && opts.height === height ? opts : {...opts, width, height}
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

/** Optional extras, used by Five in a row (hooks/five.ts). */
export interface DrawExtras {
  /** Cell indices to mark, e.g. the winning row: a small background-coloured square inside. */
  highlight?: number[]
  /** A move preview: a slightly smaller square in the given colour. */
  preview?: {index: number; colour: string} | null
  /** The keyboard cursor: a thin frame around the cell (#026). */
  cursor?: {index: number; colour: string} | null
}

export function drawBoard(
  ctx: Ctx2D,
  cells: Uint8Array,
  previous: Uint8Array | null,
  opts: BoardOptions,
  extras: DrawExtras = {},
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

  const inset = (i: number, by: number) =>
    ctx.fillRect((i % width) * cellSize + by, Math.floor(i / width) * cellSize + by, size - 2 * by, size - 2 * by)

  if (extras.preview) {
    ctx.fillStyle = extras.preview.colour
    inset(extras.preview.index, Math.max(1, Math.floor(cellSize / 5)))
  }

  if (extras.highlight?.length) {
    ctx.fillStyle = background
    for (const i of extras.highlight) inset(i, Math.floor(size / 3))
  }

  if (extras.cursor) {
    // Four bars just inside the cell, so it also shows on an occupied cell.
    const x = (extras.cursor.index % width) * cellSize
    const y = Math.floor(extras.cursor.index / width) * cellSize
    const bar = Math.max(1, Math.floor(cellSize / 10))
    ctx.fillStyle = extras.cursor.colour
    ctx.fillRect(x, y, size, bar)
    ctx.fillRect(x, y + size - bar, size, bar)
    ctx.fillRect(x, y, bar, size)
    ctx.fillRect(x + size - bar, y, bar, size)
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
  pushEvent(event: string, payload: object): void
  observer?: MutationObserver
  onResize?: () => void
}

export const BoardHook = {
  mounted(this: HookContext) {
    const canvas = this.el as HTMLCanvasElement
    const ctx = canvas.getContext("2d")
    if (!ctx) return
    let opts = optionsFromElement(canvas)
    let cells: Uint8Array | null = null
    let previous: Uint8Array | null = null

    // Always set the pixel size ourselves: LiveView updates the data-* attributes
    // of this phx-update="ignore" element, but not width/height.
    const applySize = () => {
      canvas.width = opts.width * opts.cellSize
      canvas.height = opts.height * opts.cellSize
    }
    applySize()

    const redraw = () => cells && drawBoard(ctx, cells, previous, opts)

    this.handleEvent("board", (payload) => {
      const next = resize(opts, payload.width, payload.height)
      if (next !== opts) {
        // A new game with a different board size: resize the canvas, drop the ghosts.
        opts = next
        applySize()
        cells = null
      }
      previous = cells
      cells = decodeCells(payload.cells)
      redraw()
    })

    // Tell the server about a new window size (used for the next game).
    let timer: ReturnType<typeof setTimeout> | undefined
    this.onResize = () => {
      clearTimeout(timer)
      timer = setTimeout(() => this.pushEvent("viewport", viewport()), 300)
    }
    window.addEventListener("resize", this.onResize)

    // Theme switch (paper / system / matrix): pick up the new colours right away.
    // Keep the current board size: the data attributes only hold the initial one.
    this.observer = new MutationObserver(() => {
      opts = resize(optionsFromElement(canvas), opts.width, opts.height)
      redraw()
    })
    this.observer.observe(document.documentElement, {attributes: true, attributeFilter: ["data-theme"]})
  },

  destroyed(this: HookContext) {
    this.observer?.disconnect()
    if (this.onResize) window.removeEventListener("resize", this.onResize)
  },
}
