// Draws the Game of Life board on a <canvas> (backlog #008, #019).
//
// The server pushes a "board" event per generation. `cells` is the board as
// base64: one byte per cell, row by row, 0 = dead, 1.. = colour.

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
  /** Colour per cell value; index 0 (dead) is unused. */
  colours: string[]
}

export function decodeCells(base64: string): Uint8Array {
  const raw = atob(base64)
  const cells = new Uint8Array(raw.length)
  for (let i = 0; i < raw.length; i++) cells[i] = raw.charCodeAt(i)
  return cells
}

export function drawBoard(ctx: Ctx2D, cells: Uint8Array, opts: BoardOptions): void {
  const {width, height, cellSize, background, colours} = opts
  if (cells.length !== width * height) {
    throw new Error(`expected ${width * height} cells, got ${cells.length}`)
  }

  ctx.fillStyle = background
  ctx.fillRect(0, 0, width * cellSize, height * cellSize)

  // Leave a 1 px gap so the grid stays visible.
  const size = cellSize > 2 ? cellSize - 1 : cellSize
  let current = ""
  for (let i = 0; i < cells.length; i++) {
    const value = cells[i]
    if (value === 0) continue
    const colour = colours[value] ?? colours[1]
    if (colour !== current) {
      ctx.fillStyle = colour
      current = colour
    }
    ctx.fillRect((i % width) * cellSize, Math.floor(i / width) * cellSize, size, size)
  }
}

/** Reads board options from the canvas' data attributes and CSS variables. */
export function optionsFromElement(el: HTMLElement): BoardOptions {
  const style = getComputedStyle(el)
  const css = (name: string, fallback: string) => style.getPropertyValue(name).trim() || fallback
  return {
    width: Number(el.dataset.width),
    height: Number(el.dataset.height),
    cellSize: Number(el.dataset.cellSize),
    background: css("--board-background", "#0b0f14"),
    colours: ["", css("--board-colour-1", "#4ade80"), css("--board-colour-2", "#f472b6")],
  }
}

interface HookContext {
  el: HTMLElement
  handleEvent(event: string, callback: (payload: BoardEvent) => void): void
}

export const BoardHook = {
  mounted(this: HookContext) {
    const canvas = this.el as HTMLCanvasElement
    const ctx = canvas.getContext("2d")
    if (!ctx) return
    const opts = optionsFromElement(canvas)
    canvas.width = opts.width * opts.cellSize
    canvas.height = opts.height * opts.cellSize

    this.handleEvent("board", ({cells}) => drawBoard(ctx, decodeCells(cells), opts))
  },
}
