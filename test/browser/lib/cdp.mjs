// Minimal headless Chrome driver over the DevTools protocol (backlog #028).
// No dependencies: Node's built-in fetch and WebSocket. Chrome binary: $CHROME or google-chrome.

import {spawn} from "node:child_process"
import {mkdtempSync, rmSync, writeFileSync} from "node:fs"
import {tmpdir} from "node:os"
import {join} from "node:path"

export const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms))

export function assert(condition, message) {
  if (!condition) throw new Error(message)
}

/** Waits until `fn()` returns a truthy value (polling), or throws after `timeout` ms. */
export async function waitFor(fn, message, timeout = 10_000) {
  const start = Date.now()
  for (;;) {
    const value = await fn()
    if (value) return value
    if (Date.now() - start > timeout) throw new Error(`timed out: ${message}`)
    await sleep(200)
  }
}

/** Starts Chrome. `width`/`height` is the window size; `scheme` is "light" or "dark". */
export async function launch({width = 1536, height = 760, scheme = "dark"} = {}) {
  const profile = mkdtempSync(join(tmpdir(), "agol-chrome-"))
  const port = 9300 + Math.floor(Math.random() * 500)
  const chrome = spawn(
    process.env.CHROME || "google-chrome",
    [
      "--headless=new",
      "--disable-gpu",
      "--no-first-run",
      `--user-data-dir=${profile}`,
      `--remote-debugging-port=${port}`,
      `--window-size=${width},${height}`,
      "about:blank",
    ],
    {stdio: "ignore"},
  )

  const json = async (path, method = "GET") => {
    for (let i = 0; i < 50; i++) {
      try {
        return await (await fetch(`http://127.0.0.1:${port}${path}`, {method})).json()
      } catch {
        await sleep(200)
      }
    }
    throw new Error("Chrome did not start (set $CHROME to the Chrome binary?)")
  }

  const tabs = []

  return {
    /** Opens a new tab (its own sessionStorage, so its own agol player). */
    async tab() {
      const target = await json("/json/new?about:blank", "PUT")
      const t = await connect(target.webSocketDebuggerUrl, scheme)
      tabs.push(t)
      return t
    },
    close() {
      for (const t of tabs) t.ws.close()
      chrome.kill()
      setTimeout(() => rmSync(profile, {recursive: true, force: true}), 500)
    },
  }
}

async function connect(url, scheme) {
  const ws = new WebSocket(url)
  await new Promise((resolve, reject) => {
    ws.addEventListener("open", resolve)
    ws.addEventListener("error", reject)
  })

  let id = 0
  const pending = new Map()
  const errors = []

  ws.addEventListener("message", (event) => {
    const msg = JSON.parse(event.data)
    if (msg.id && pending.has(msg.id)) {
      pending.get(msg.id)(msg)
      pending.delete(msg.id)
    }
    if (msg.method === "Runtime.exceptionThrown") {
      errors.push(msg.params.exceptionDetails.exception?.description ?? msg.params.exceptionDetails.text)
    }
    if (msg.method === "Runtime.consoleAPICalled" && msg.params.type === "error") {
      errors.push(msg.params.args.map((a) => a.value ?? a.description).join(" "))
    }
  })

  const send = (method, params = {}) =>
    new Promise((resolve, reject) => {
      const i = ++id
      pending.set(i, (msg) => (msg.error ? reject(new Error(`${method}: ${msg.error.message}`)) : resolve(msg.result)))
      ws.send(JSON.stringify({id: i, method, params}))
    })

  await send("Runtime.enable")
  await send("Page.enable")
  await send("Emulation.setEmulatedMedia", {features: [{name: "prefers-color-scheme", value: scheme}]})

  return {
    ws,
    errors,
    send,
    /** Evaluates JS in the page and returns the (awaited) value. */
    async evaluate(expression) {
      const result = await send("Runtime.evaluate", {expression, returnByValue: true, awaitPromise: true})
      if (result.exceptionDetails) throw new Error(`in page: ${result.exceptionDetails.exception?.description}`)
      return result.result.value
    },
    async go(url) {
      await send("Page.navigate", {url})
      await sleep(300)
    },
    /** Saves a PNG screenshot (brings the tab to the front first). */
    async screenshot(file) {
      await send("Page.bringToFront")
      await sleep(300)
      const shot = await send("Page.captureScreenshot", {format: "png"})
      writeFileSync(file, Buffer.from(shot.data, "base64"))
    },
  }
}
