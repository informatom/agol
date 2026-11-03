import {describe, expect, it} from "vitest"
import {BoardOptions} from "./board"
import {cellAt, isLegal, resolveColours} from "./five"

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
