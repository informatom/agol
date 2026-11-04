import {describe, expect, it} from "vitest"
import {secondsLeft} from "./countdown"

describe("secondsLeft", () => {
  it("rounds up to whole seconds", () => {
    expect(secondsLeft(100_000, 0)).toBe(100)
    expect(secondsLeft(100_000, 1)).toBe(100)
    expect(secondsLeft(100_000, 99_800)).toBe(1)
  })

  it("never goes below zero", () => {
    expect(secondsLeft(1_000, 1_000)).toBe(0)
    expect(secondsLeft(1_000, 5_000)).toBe(0)
  })
})
