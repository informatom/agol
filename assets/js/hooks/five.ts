// Five in a row board (backlog #020, #026): draws the game and takes moves.
//
// The server pushes a "five" event on every change. Colours are colour names
// ("red", ...) resolved through the theme's CSS variables (--colour-red), so
// each viewer sees their own theme's variant. Moves are only previewed and sent
// when they are legal; the server checks them again.
//
// Input:
// - Mouse: hover shows the preview, a click places.
// - Touch / pen: no hover, so the first tap shows the preview and a second tap
//   on the same cell places it; tapping another cell moves the preview.
// - Keyboard: arrow keys move a cursor (starting next to the last move),
//   Enter or Space places.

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
  /** Cell index of the last move, or null. */
  last: number | null
}

export interface Cell {
  x: number
  y: number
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

/**
 * What a tap does (touch has no hover): place if it hits the cell already
 * previewed, else preview the tapped cell (null = not a legal cell: clear).
 */
export function tapAction(previewed: number | null, tapped: number | null): "place" | "preview" | "clear" {
  if (tapped === null) return "clear"
  return tapped === previewed ? "place" : "preview"
}

const ARROWS: Record<string, [number, number]> = {
  ArrowUp: [0, -1],
  ArrowDown: [0, 1],
  ArrowLeft: [-1, 0],
  ArrowRight: [1, 0],
}

/** The cursor after an arrow key, kept on the board; null if `key` is no arrow key. */
export function moveCursor(cursor: Cell, key: string, width: number, height: number): Cell | null {
  const step = ARROWS[key]
  if (!step) return null
  return {
    x: Math.min(width - 1, Math.max(0, cursor.x + step[0])),
    y: Math.min(height - 1, Math.max(0, cursor.y + step[1])),
  }
}

/**
 * Where the keyboard cursor starts: the first legal cell next to the last move
 * (above, below, left, right), else the last move itself, else the middle.
 */
export function startCursor(cells: Uint8Array, width: number, height: number, last: number | null): Cell {
  if (last === null) return {x: Math.floor(width / 2), y: Math.floor(height / 2)}
  const x = last % width
  const y = Math.floor(last / width)
  for (const [dx, dy] of Object.values(ARROWS)) {
    if (isLegal(cells, width, height, x + dx, y + dy)) return {x: x + dx, y: y + dy}
  }
  return {x, y}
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
    // The previewed cell (mouse hover, first tap, or keyboard cursor when legal).
    let preview: number | null = null
    // The keyboard cursor, shown once a key was used and hidden again by the pointer.
    let cursor: Cell | null = null

    const applySize = () => {
      canvas.width = opts.width * opts.cellSize
      canvas.height = opts.height * opts.cellSize
    }
    applySize()

    const redraw = () => {
      if (!state || !cells) return
      const colours = resolveColours(state.colours, lookup)
      const mine = state.myTurn ? lookup(`--colour-${state.myTurn}`) : null
      drawBoard(ctx, cells, null, {...opts, colours}, {
        highlight: state.highlight,
        preview: preview !== null && mine ? {index: preview, colour: mine} : null,
        cursor: cursor && mine ? {index: cursor.y * opts.width + cursor.x, colour: mine} : null,
      })
    }

    const legalIndex = (cell: Cell | null) =>
      state?.myTurn && cells && cell && isLegal(cells, opts.width, opts.height, cell.x, cell.y)
        ? cell.y * opts.width + cell.x
        : null

    this.handleEvent("five", (payload) => {
      const next = resize(opts, payload.width, payload.height)
      if (next !== opts) {
        opts = next
        applySize()
      }
      state = payload
      cells = decodeCells(payload.cells)
      preview = null
      // Keyboard players: the cursor jumps next to the opponent's move.
      if (cursor && payload.myTurn) {
        cursor = startCursor(cells, opts.width, opts.height, payload.last)
        preview = legalIndex(cursor)
      }
      redraw()
    })

    const cellOf = (event: PointerEvent) =>
      cellAt(event.clientX, event.clientY, canvas.getBoundingClientRect(), opts)

    const place = (index: number) => {
      this.pushEvent("place", {x: index % opts.width, y: Math.floor(index / opts.width)})
    }

    canvas.addEventListener("pointermove", (event) => {
      if (event.pointerType !== "mouse") return
      const index = legalIndex(cellOf(event))
      if (index !== preview || cursor) {
        preview = index
        cursor = null
        canvas.style.cursor = index !== null ? "pointer" : "default"
        redraw()
      }
    })

    canvas.addEventListener("pointerleave", (event) => {
      if (event.pointerType !== "mouse" || cursor) return
      preview = null
      redraw()
    })

    canvas.addEventListener("pointerup", (event) => {
      const index = legalIndex(cellOf(event))
      cursor = null
      if (event.pointerType === "mouse") {
        if (index !== null) place(index)
        return
      }
      const action = tapAction(preview, index)
      if (action === "place" && index !== null) place(index)
      preview = action === "preview" ? index : null
      redraw()
    })

    canvas.addEventListener("keydown", (event) => {
      if (!state?.myTurn || !cells) return
      if (event.key === "Enter" || event.key === " ") {
        event.preventDefault()
        if (cursor && preview !== null) place(preview)
        return
      }
      if (!ARROWS[event.key]) return
      event.preventDefault()
      // The first key press shows the cursor where it starts.
      cursor = cursor
        ? moveCursor(cursor, event.key, opts.width, opts.height)
        : startCursor(cells, opts.width, opts.height, state.last)
      preview = legalIndex(cursor)
      redraw()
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
