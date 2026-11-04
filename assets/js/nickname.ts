// Remembers the Five in a row nickname in localStorage (backlog #024), so the
// lobby and the join form start with it. Shared by all tabs of the browser;
// each tab is still its own player (player.ts). The colour is not remembered.

import {StorageLike} from "./player"

const KEY = "agol:nickname"
const MAX = 20

export function loadNickname(storage: StorageLike | null = safeLocalStorage()): string {
  try {
    return (storage?.getItem(KEY) ?? "").slice(0, MAX)
  } catch {
    return ""
  }
}

/** Saves a non-empty, trimmed nickname; empty names are ignored. */
export function saveNickname(name: string, storage: StorageLike | null = safeLocalStorage()): void {
  const trimmed = name.trim().slice(0, MAX)
  if (!trimmed || !storage) return
  try {
    storage.setItem(KEY, trimmed)
  } catch {
    // Private windows may refuse to store; the form just starts empty next time.
  }
}

function safeLocalStorage(): StorageLike | null {
  try {
    return window.localStorage
  } catch {
    return null
  }
}
