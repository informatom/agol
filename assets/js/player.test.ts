import {describe, expect, it} from "vitest"
import {StorageLike, randomId, tabPlayerId} from "./player"

function memory(): StorageLike & {data: Map<string, string>} {
  const data = new Map<string, string>()
  return {data, getItem: (k) => data.get(k) ?? null, setItem: (k, v) => void data.set(k, v)}
}

describe("tabPlayerId", () => {
  it("creates an id once and then keeps it", () => {
    const storage = memory()
    const id = tabPlayerId(storage)
    expect(id).toMatch(/.{10,}/)
    expect(tabPlayerId(storage)).toBe(id)
  })

  it("gives different tabs (storages) different ids", () => {
    expect(tabPlayerId(memory())).not.toBe(tabPlayerId(memory()))
  })

  it("still returns an id when storage is unavailable or throws", () => {
    expect(tabPlayerId(null)).toMatch(/.{10,}/)
    const broken: StorageLike = {
      getItem: () => {
        throw new Error("denied")
      },
      setItem: () => {},
    }
    expect(tabPlayerId(broken)).toMatch(/.{10,}/)
  })
})

describe("randomId", () => {
  it("is unique", () => {
    expect(randomId()).not.toBe(randomId())
  })
})
