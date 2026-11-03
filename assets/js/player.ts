// A player id per browser tab (Five in a row, backlog #021): kept in
// sessionStorage, so a reload keeps your seat and a new tab is a new player.

export interface StorageLike {
  getItem(key: string): string | null
  setItem(key: string, value: string): void
}

const KEY = "agol:player"

export function randomId(): string {
  if (typeof crypto !== "undefined" && "randomUUID" in crypto) return crypto.randomUUID()
  // crypto.randomUUID needs a secure context (https or localhost).
  return Math.random().toString(36).slice(2) + Date.now().toString(36)
}

export function tabPlayerId(storage: StorageLike | null = safeSessionStorage()): string {
  if (!storage) return randomId()
  try {
    let id = storage.getItem(KEY)
    if (!id) {
      id = randomId()
      storage.setItem(KEY, id)
    }
    return id
  } catch {
    return randomId()
  }
}

function safeSessionStorage(): StorageLike | null {
  try {
    return window.sessionStorage
  } catch {
    return null
  }
}
