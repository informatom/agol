import {afterEach, describe, expect, it, vi} from "vitest"
import {debounce} from "./viewport"

describe("debounce", () => {
  afterEach(() => vi.useRealTimers())

  it("sends only the last value once things are quiet", () => {
    vi.useFakeTimers()
    const sent: number[] = []
    const send = debounce((v: number) => sent.push(v), 300)

    send(1)
    vi.advanceTimersByTime(200)
    send(2)
    vi.advanceTimersByTime(299)
    expect(sent).toEqual([])

    vi.advanceTimersByTime(1)
    expect(sent).toEqual([2])
  })
})
