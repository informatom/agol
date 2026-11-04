import {describe, expect, it} from "vitest"
import {BoardOptions} from "./board"
import {cellAt, isLegal, moveCursor, resolveColours, startCursor, tapAction} from "./five"

const opts: BoardOptions = {width: 10, height: 5, cellSize: 20, background: "", ghost: "", colours: []}

describe("cellAt", () => {
  it("maps pointer positions to cells", () => {
    const rect = {left: 100, top: 50, width: 200, height: 100}
    expect(cellAt(100, 50, rect, opts)).toEqual({x: 0, y: 0})
    expect(cellAt(139, 69, rect, opts)).toEqual({x: 1, y: 0})
    expect(cellAt(299, 149, rect, opts)).toEqual({x: 9, y: 4})
  })

  it("accounts for a canvas scaled down by CSS", () => {
    // 200 x 100 px canvas shown at half size.
    const rect = {left: 0, top: 0, width: 100, height: 50}
    expect(cellAt(55, 25, rect, opts)).toEqual({x: 5, y: 2})
  })

  it("returns null outside the board", () => {
    const rect = {left: 0, top: 0, width: 200, height: 100}
    expect(cellAt(-1, 10, rect, opts)).toBeNull()
    expect(cellAt(200, 10, rect, opts)).toBeNull()
    expect(cellAt(10, 10, {...rect, width: 0}, opts)).toBeNull()
  })
})

describe("isLegal", () => {
  // 3 x 3 board with one cell in the middle.
  const cells = new Uint8Array([0, 0, 0, 0, 1, 0, 0, 0, 0])

  it("allows empty cells touching an occupied cell on a side", () => {
    expect(isLegal(cells, 3, 3, 1, 0)).toBe(true)
    expect(isLegal(cells, 3, 3, 0, 1)).toBe(true)
    expect(isLegal(cells, 3, 3, 2, 1)).toBe(true)
    expect(isLegal(cells, 3, 3, 1, 2)).toBe(true)
  })

  it("rejects diagonal-only contact, occupied cells and cells outside", () => {
    expect(isLegal(cells, 3, 3, 0, 0)).toBe(false)
    expect(isLegal(cells, 3, 3, 1, 1)).toBe(false)
    expect(isLegal(cells, 3, 3, 3, 1)).toBe(false)
    expect(isLegal(cells, 3, 3, -1, 1)).toBe(false)
  })

  it("does not wrap around the edges", () => {
    const edge = new Uint8Array([1, 0, 0, 0, 0, 0, 0, 0, 0])
    expect(isLegal(edge, 3, 3, 2, 0)).toBe(false)
    expect(isLegal(edge, 3, 3, 0, 2)).toBe(false)
  })
})

describe("resolveColours", () => {
  it("looks colour names up as CSS variables", () => {
    const vars: Record<string, string> = {"--colour-red": "#ff3355", "--colour-teal": "#00ffc3"}
    expect(resolveColours(["", "red", "teal"], (v) => vars[v] ?? "")).toEqual(["", "#ff3355", "#00ffc3"])
  })

  it("falls back to grey for unknown colours", () => {
    expect(resolveColours(["", "beige"], () => "")).toEqual(["", "#888888"])
  })
})

describe("tapAction (touch: tap to preview, tap again to place)", () => {
  it("previews a new cell, places on a second tap of the same cell", () => {
    expect(tapAction(null, 7)).toBe("preview")
    expect(tapAction(7, 7)).toBe("place")
    expect(tapAction(7, 8)).toBe("preview")
  })

  it("clears the preview when tapping a cell that isn't legal", () => {
    expect(tapAction(7, null)).toBe("clear")
    expect(tapAction(null, null)).toBe("clear")
  })
})

describe("moveCursor", () => {
  it("moves one cell per arrow key", () => {
    expect(moveCursor({x: 2, y: 2}, "ArrowUp", 5, 5)).toEqual({x: 2, y: 1})
    expect(moveCursor({x: 2, y: 2}, "ArrowDown", 5, 5)).toEqual({x: 2, y: 3})
    expect(moveCursor({x: 2, y: 2}, "ArrowLeft", 5, 5)).toEqual({x: 1, y: 2})
    expect(moveCursor({x: 2, y: 2}, "ArrowRight", 5, 5)).toEqual({x: 3, y: 2})
  })

  it("stays on the board and ignores other keys", () => {
    expect(moveCursor({x: 0, y: 0}, "ArrowUp", 5, 5)).toEqual({x: 0, y: 0})
    expect(moveCursor({x: 4, y: 4}, "ArrowRight", 5, 5)).toEqual({x: 4, y: 4})
    expect(moveCursor({x: 2, y: 2}, "a", 5, 5)).toBeNull()
  })
})

describe("startCursor", () => {
  it("starts on the first legal cell next to the last move", () => {
    // 3 x 3, last move in the middle: above it is free.
    const cells = new Uint8Array([0, 0, 0, 0, 1, 0, 0, 0, 0])
    expect(startCursor(cells, 3, 3, 4)).toEqual({x: 1, y: 0})
  })

  it("skips occupied neighbours", () => {
    // above and below the middle are taken: left is next.
    const cells = new Uint8Array([0, 2, 0, 0, 1, 0, 0, 2, 0])
    expect(startCursor(cells, 3, 3, 4)).toEqual({x: 0, y: 1})
  })

  it("falls back to the last move, or the middle without one", () => {
    const full = new Uint8Array([1, 1, 1, 1, 1, 1, 1, 1, 1])
    expect(startCursor(full, 3, 3, 4)).toEqual({x: 1, y: 1})
    expect(startCursor(new Uint8Array(15), 5, 3, null)).toEqual({x: 2, y: 1})
  })
})
