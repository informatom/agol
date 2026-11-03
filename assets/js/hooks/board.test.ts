import {describe, expect, it} from "vitest"
import {BoardOptions, Ctx2D, decodeCells, drawBoard} from "./board"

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
    drawBoard(ctx, new Uint8Array(6), opts)
    expect(calls).toEqual([{fill: "black", rect: [0, 0, 30, 20]}])
  })

  it("draws live cells at their grid position with a 1 px gap", () => {
    const {ctx, calls} = fakeCtx()
    // Row 0: dead, alive, dead. Row 1: dead, dead, colour 2.
    drawBoard(ctx, new Uint8Array([0, 1, 0, 0, 0, 2]), opts)
    expect(calls.slice(1)).toEqual([
      {fill: "green", rect: [10, 0, 9, 9]},
      {fill: "pink", rect: [20, 10, 9, 9]},
    ])
  })

  it("falls back to colour 1 for unknown colour values", () => {
    const {ctx, calls} = fakeCtx()
    drawBoard(ctx, new Uint8Array([7, 0, 0, 0, 0, 0]), opts)
    expect(calls[1].fill).toBe("green")
  })

  it("rejects a board of the wrong size", () => {
    const {ctx} = fakeCtx()
    expect(() => drawBoard(ctx, new Uint8Array(5), opts)).toThrow("expected 6 cells, got 5")
  })
})
