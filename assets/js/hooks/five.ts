// Five in a row board (backlog #020): draws the game and lets the player click.
//
// The server pushes a "five" event on every change. Colours are colour names
// ("red", ...) resolved through the theme's CSS variables (--colour-red), so
// each viewer sees their own theme's variant. Moves are only previewed and sent
// when they are legal; the server checks them again.

import {BoardOptions, decodeCells, drawBoard, optionsFromElement, resize} from "./board"

export interface FiveEvent {
  cells: string
  width: number
  height: number
  /** Colour name per cell value; index 0 (empty) is unused. */
  colours: string[]
  /** Winning row as cell indices (empty while playing). */
  highlight: number[]
  /** The viewer's colour name when it's their turn, else null. */
  myTurn: string | null
}

export interface Rect {
  left: number
  top: number
  width: number
  height: number
}

/** The cell under a pointer position, taking CSS scaling of the canvas into account. */
export function cellAt(
  clientX: number,
  clientY: number,
  rect: Rect,
  opts: BoardOptions,
): {x: number; y: number} | null {
  if (rect.width === 0 || rect.height === 0) return null
  const x = Math.floor(((clientX - rect.left) / rect.width) * opts.width)
  const y = Math.floor(((clientY - rect.top) / rect.height) * opts.height)
  if (x < 0 || y < 0 || x >= opts.width || y >= opts.height) return null
  return {x, y}
}

/** Same rule as the server: empty, and touching an occupied cell on a side. */
export function isLegal(cells: Uint8Array, width: number, height: number, x: number, y: number): boolean {
  if (x < 0 || y < 0 || x >= width || y >= height || cells[y * width + x] !== 0) return false
  const sides: Array<[number, number]> = [[0, -1], [0, 1], [-1, 0], [1, 0]]
  return sides.some(([dx, dy]) => {
    const nx = x + dx
    const ny = y + dy
    return nx >= 0 && ny >= 0 && nx < width && ny < height && cells[ny * width + nx] !== 0
  })
}

/** Colour names to the active theme's colour values. */
export function resolveColours(names: string[], lookup: (cssVar: string) => string): string[] {
  return names.map((name) => (name ? lookup(`--colour-${name}`) || "#888888" : ""))
}

interface HookContext {
  el: HTMLElement
  handleEvent(event: string, callback: (payload: FiveEvent) => void): void
  pushEvent(event: string, payload: object): void
  observer?: MutationObserver
}

export const FiveHook = {
  mounted(this: HookContext) {
    const canvas = this.el as HTMLCanvasElement
    const ctx = canvas.getContext("2d")
    if (!ctx) return

    const lookup = (cssVar: string) => getComputedStyle(canvas).getPropertyValue(cssVar).trim()
    let opts = optionsFromElement(canvas)
    let state: FiveEvent | null = null
    let cells: Uint8Array | null = null
    let hover: number | null = null

    const applySize = () => {
      canvas.width = opts.width * opts.cellSize
      canvas.height = opts.height * opts.cellSize
    }
    applySize()

    const redraw = () => {
      if (!state || !cells) return
      const colours = resolveColours(state.colours, lookup)
      const preview = hover !== null && state.myTurn ? {index: hover, colour: lookup(`--colour-${state.myTurn}`)} : null
      drawBoard(ctx, cells, null, {...opts, colours}, {highlight: state.highlight, preview})
    }

    this.handleEvent("five", (payload) => {
      const next = resize(opts, payload.width, payload.height)
      if (next !== opts) {
        opts = next
        applySize()
      }
      state = payload
      cells = decodeCells(payload.cells)
      hover = null
      redraw()
    })

    const legalCellAt = (event: MouseEvent) => {
      if (!state?.myTurn || !cells) return null
      const cell = cellAt(event.clientX, event.clientY, canvas.getBoundingClientRect(), opts)
      return cell && isLegal(cells, opts.width, opts.height, cell.x, cell.y) ? cell : null
    }

    canvas.addEventListener("mousemove", (event) => {
      const cell = legalCellAt(event)
      const index = cell ? cell.y * opts.width + cell.x : null
      if (index !== hover) {
        hover = index
        canvas.style.cursor = cell ? "pointer" : "default"
        redraw()
      }
    })

    canvas.addEventListener("mouseleave", () => {
      hover = null
      redraw()
    })

    canvas.addEventListener("click", (event) => {
      const cell = legalCellAt(event)
      if (cell) this.pushEvent("place", cell)
    })

    // Theme switch: new colour values for the same colour names.
    this.observer = new MutationObserver(() => {
      opts = resize(optionsFromElement(canvas), opts.width, opts.height)
      redraw()
    })
    this.observer.observe(document.documentElement, {attributes: true, attributeFilter: ["data-theme"]})
  },

  destroyed(this: HookContext) {
    this.observer?.disconnect()
  },
}
