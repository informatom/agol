// Screensaver smoke test: in both themes the board fills the window, cells are
// drawn, the pattern dialog opens, and the page logs no errors.

import {join} from "node:path"
import {assert, launch, waitFor} from "./lib/cdp.mjs"

export const name = "screensaver"

export async function run({base, out}) {
  for (const [scheme, theme] of [["light", "paper"], ["dark", "matrix"]]) {
    const browser = await launch({width: 1536, height: 760, scheme})
    try {
      const page = await browser.tab()
      await page.go(`${base}/`)

      // Wait for a few generations.
      await waitFor(
        () => page.evaluate(`/generation [2-9]/i.test(document.getElementById("status")?.innerText ?? "")`),
        `${theme}: screensaver did not start`,
      )

      const state = await page.evaluate(`(() => {
        const c = document.getElementById("board")
        const ctx = c.getContext("2d")
        const cell = Number(c.dataset.cellSize)
        const data = ctx.getImageData(0, 0, c.width, c.height).data
        const bg = [data[0], data[1], data[2]]
        let drawn = 0
        for (let y = 0; y < c.height; y += cell)
          for (let x = 0; x < c.width; x += cell) {
            const i = ((y + 2) * c.width + (x + 2)) * 4
            if (Math.abs(data[i] - bg[0]) + Math.abs(data[i + 1] - bg[1]) + Math.abs(data[i + 2] - bg[2]) > 60) drawn++
          }
        const vw = document.documentElement.clientWidth, vh = document.documentElement.clientHeight
        return {theme: document.documentElement.dataset.theme, cell, vw, vh, canvas: [c.width, c.height], drawn}
      })()`)

      assert(state.theme === theme, `expected theme ${theme}, got ${state.theme}`)
      const expected = [Math.floor(state.vw / state.cell) * state.cell, Math.floor(state.vh / state.cell) * state.cell]
      assert(
        state.canvas[0] === expected[0] && state.canvas[1] === expected[1],
        `${theme}: canvas ${state.canvas} should fill the ${state.vw}x${state.vh} window (${expected})`,
      )
      assert(state.drawn > 0, `${theme}: no cells drawn`)

      // Every visit starts with the dialog open. (If the random pattern stalled
      // already, the same dialog shows the stall header – fine as well.)
      await waitFor(
        () => page.evaluate(`/pick another game of life|the board stalled/i.test(document.querySelector("#next-mode h2")?.innerText ?? "")`),
        `${theme}: dialog not open on arrival`,
      )
      // Five in a row comes first and is preselected; picking the screensaver shows the patterns.
      assert(
        await page.evaluate(`document.querySelector("#next-mode-form input[name=mode]:checked")?.value === "five_in_a_row"`),
        `${theme}: Five in a row is not preselected`,
      )
      await page.evaluate(`document.querySelector("#mode-screensaver input[name=mode]").click()`)
      await waitFor(() => page.evaluate(`!!document.getElementById("next-pattern")`), `${theme}: no pattern choice in the dialog`)
      await page.screenshot(join(out, `screensaver-${theme}.png`))

      // Keep watching closes it, the menu button opens it again (unless it stalled).
      if (await page.evaluate(`!!document.getElementById("close-menu")`)) {
        await page.evaluate(`document.getElementById("close-menu").click()`)
        await waitFor(() => page.evaluate(`!document.getElementById("next-mode")`), `${theme}: dialog closes`)
        await page.evaluate(`document.getElementById("open-menu").click()`)
        await waitFor(() => page.evaluate(`!!document.getElementById("next-mode")`), `${theme}: menu button reopens it`)
      }

      assert(page.errors.length === 0, `${theme}: page errors: ${page.errors.join(" | ")}`)
    } finally {
      browser.close()
    }
  }

  await phone({base, out})
}

// Phone (Fairphone 6, ~412 x 915 CSS px): board, dialog and the top-right
// controls all fit on the screen.
async function phone({base, out}) {
  const browser = await launch({width: 412, height: 915, scheme: "dark"})
  try {
    const page = await browser.tab()
    await page.go(`${base}/`)
    await waitFor(() => page.evaluate(`!!document.querySelector("#next-mode h2")`), "phone: dialog not open")

    const offscreen = await page.evaluate(`(() => {
      const vw = document.documentElement.clientWidth, vh = document.documentElement.clientHeight
      const ids = ["board", "status", "open-menu", "theme-toggle", "start-next"]
      const els = ids.map((id) => [id, document.getElementById(id)])
      els.push(["dialog", document.querySelector("#next-mode > div")])
      return els
        .map(([id, el]) => {
          if (!el) return id + " missing"
          const r = el.getBoundingClientRect()
          return r.left < 0 || r.top < 0 || r.right > vw + 0.5 || r.bottom > vh + 0.5
            ? id + " at " + [r.left, r.top, r.right, r.bottom].map(Math.round) + " in " + vw + "x" + vh
            : null
        })
        .filter(Boolean)
    })()`)
    await page.screenshot(join(out, "screensaver-phone.png"))
    assert(offscreen.length === 0, `phone: off screen: ${offscreen.join(" | ")}`)
    assert(page.errors.length === 0, `phone: page errors: ${page.errors.join(" | ")}`)
  } finally {
    browser.close()
  }
}
