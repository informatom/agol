import {describe, expect, it} from "vitest"
import {BoardOptions, Ctx2D, decodeCells, drawBoard, resize} from "./board"

function fakeCtx() {
  const calls: Array<{fill: string; rect: number[]}> = []
  const ctx: Ctx2D = {
    fillStyle: "",
    fillRect(x, y, w, h) {
      calls.push({fill: String(this.fillStyle), rect: [x, y, w, h]})
    },
  }
  return {ctx, calls}
}

const opts: BoardOptions = {
  width: 3,
  height: 2,
  cellSize: 10,
  background: "black",
  ghost: "grey",
  colours: ["", "green", "pink"],
}

describe("decodeCells", () => {
  it("turns base64 into one byte per cell", () => {
    const base64 = btoa(String.fromCharCode(0, 1, 2, 0))
    expect(Array.from(decodeCells(base64))).toEqual([0, 1, 2, 0])
  })

  it("handles an empty board", () => {
    expect(decodeCells("").length).toBe(0)
  })
})

describe("drawBoard", () => {
  it("clears the whole board with the background first", () => {
    const {ctx, calls} = fakeCtx()
    drawBoard(ctx, new Uint8Array(6), null, opts)
    expect(calls).toEqual([{fill: "black", rect: [0, 0, 30, 20]}])
  })

  it("draws live cells at their grid position with a 1 px gap", () => {
    const {ctx, calls} = fakeCtx()
    // Row 0: dead, alive, dead. Row 1: dead, dead, colour 2.
    drawBoard(ctx, new Uint8Array([0, 1, 0, 0, 0, 2]), null, opts)
    expect(calls.slice(1)).toEqual([
      {fill: "green", rect: [10, 0, 9, 9]},
      {fill: "pink", rect: [20, 10, 9, 9]},
    ])
  })

  it("falls back to colour 1 for unknown colour values", () => {
    const {ctx, calls} = fakeCtx()
    drawBoard(ctx, new Uint8Array([7, 0, 0, 0, 0, 0]), null, opts)
    expect(calls[1].fill).toBe("green")
  })

  it("rejects a board of the wrong size", () => {
    const {ctx} = fakeCtx()
    expect(() => drawBoard(ctx, new Uint8Array(5), null, opts)).toThrow("expected 6 cells, got 5")
  })

  it("draws cells that just died as ghosts, below the live cells", () => {
    const {ctx, calls} = fakeCtx()
    const previous = new Uint8Array([1, 1, 0, 0, 0, 0])
    const cells = new Uint8Array([0, 1, 1, 0, 0, 0])
    drawBoard(ctx, cells, previous, opts)
    expect(calls.slice(1)).toEqual([
      {fill: "grey", rect: [0, 0, 9, 9]},
      {fill: "green", rect: [10, 0, 9, 9]},
      {fill: "green", rect: [20, 0, 9, 9]},
    ])
  })

  it("ignores a previous board of a different size", () => {
    const {ctx, calls} = fakeCtx()
    drawBoard(ctx, new Uint8Array(6), new Uint8Array([1, 1]), opts)
    expect(calls).toHaveLength(1)
  })
})

describe("resize", () => {
  it("keeps the same options when the size is unchanged", () => {
    expect(resize(opts, 3, 2)).toBe(opts)
  })

  it("returns new options for a new board size", () => {
    const next = resize(opts, 50, 30)
    expect(next).not.toBe(opts)
    expect(next).toEqual({...opts, width: 50, height: 30})
    expect(opts.width).toBe(3)
  })
})

describe("drawBoard extras", () => {
  it("draws a move preview as a smaller square", () => {
    const {ctx, calls} = fakeCtx()
    drawBoard(ctx, new Uint8Array(6), null, opts, {preview: {index: 4, colour: "red"}})
    // cell 4 = x 1, y 1; inset by 2 px (cell size 10 / 5)
    expect(calls[1]).toEqual({fill: "red", rect: [12, 12, 5, 5]})
  })

  it("marks highlighted cells with a background square inside", () => {
    const {ctx, calls} = fakeCtx()
    drawBoard(ctx, new Uint8Array([1, 0, 0, 0, 0, 0]), null, opts, {highlight: [0]})
    expect(calls.at(-1)).toEqual({fill: "black", rect: [3, 3, 3, 3]})
  })

  it("draws the keyboard cursor as a frame inside the cell", () => {
    const {ctx, calls} = fakeCtx()
    drawBoard(ctx, new Uint8Array(6), null, opts, {cursor: {index: 1, colour: "blue"}})
    // cell 1 = x 10, y 0; size 9, bars 1 px
    expect(calls.slice(1)).toEqual([
      {fill: "blue", rect: [10, 0, 9, 1]},
      {fill: "blue", rect: [10, 8, 9, 1]},
      {fill: "blue", rect: [10, 0, 1, 9]},
      {fill: "blue", rect: [18, 0, 1, 9]},
    ])
  })
})
