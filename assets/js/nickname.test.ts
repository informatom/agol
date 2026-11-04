import {describe, expect, it} from "vitest"
import {loadNickname, saveNickname} from "./nickname"

const memory = () => {
  const data = new Map<string, string>()
  return {getItem: (k: string) => data.get(k) ?? null, setItem: (k: string, v: string) => void data.set(k, v)}
}

describe("nickname", () => {
  it("is empty until one was saved", () => {
    expect(loadNickname(memory())).toBe("")
    expect(loadNickname(null)).toBe("")
  })

  it("saves trimmed names and loads them back", () => {
    const storage = memory()
    saveNickname("  Alice ", storage)
    expect(loadNickname(storage)).toBe("Alice")
  })

  it("ignores empty names and limits the length to 20", () => {
    const storage = memory()
    saveNickname("Alice", storage)
    saveNickname("   ", storage)
    expect(loadNickname(storage)).toBe("Alice")
    saveNickname("x".repeat(30), storage)
    expect(loadNickname(storage)).toBe("x".repeat(20))
  })

  it("survives storage that throws", () => {
    const broken = {
      getItem: () => {
        throw new Error("denied")
      },
      setItem: () => {
        throw new Error("denied")
      },
    }
    expect(loadNickname(broken)).toBe("")
    expect(() => saveNickname("Alice", broken)).not.toThrow()
  })
})
