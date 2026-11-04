// Five in a row smoke test: two tabs (two players) create and join a game, get
// ready (Bob shrinks his window and the shared board size follows), play by
// clicking on the canvas until player 1 wins, then start a rematch. Checks that
// the turn countdown ticks in the browser. Runs in both themes.

import {join} from "node:path"
import {assert, launch, sleep, waitFor} from "./lib/cdp.mjs"

export const name = "five in a row"

const fill = (formId, nickname, colour) => `(() => {
  const form = document.getElementById("${formId}")
  if (!form) throw new Error("no #${formId} on " + location.pathname + ": " + document.body.innerText.slice(0, 200))
  const input = form.querySelector("input[name=name]")
  input.value = "${nickname}"
  input.dispatchEvent(new Event("input", {bubbles: true}))
  form.querySelector("input[name=colour][value=${colour}]").click()
  form.requestSubmit()
  return true
})()`

// Points at the middle of cell (dx, dy) relative to the board's centre cell:
// a mouse hovers and clicks, a finger ("touch") taps once.
const pointer = (dx, dy, pointerType) => `(() => {
  const c = document.getElementById("five-board")
  const r = c.getBoundingClientRect()
  const cols = c.width / Number(c.dataset.cellSize), rows = c.height / Number(c.dataset.cellSize)
  const x = Math.floor(cols / 2) + ${dx}, y = Math.floor(rows / 2) + ${dy}
  const opts = {bubbles: true, pointerType: "${pointerType}", clientX: r.left + (x + 0.5) * r.width / cols, clientY: r.top + (y + 0.5) * r.height / rows}
  if ("${pointerType}" === "mouse") c.dispatchEvent(new PointerEvent("pointermove", opts))
  c.dispatchEvent(new PointerEvent("pointerup", opts))
  return true
})()`
const click = (dx, dy) => pointer(dx, dy, "mouse")
const tap = (dx, dy) => pointer(dx, dy, "touch")

// Presses keys on the focused board.
const keys = (...names) => `(() => {
  const c = document.getElementById("five-board")
  c.focus()
  for (const key of ${JSON.stringify(names)}) c.dispatchEvent(new KeyboardEvent("keydown", {key, bubbles: true}))
  return true
})()`

// Lower-cased text of an element (matrix shows uppercase), in parentheses so
// that `${text(...)}.includes(...)` applies to the whole expression.
const text = (selector) => `(document.querySelector(${JSON.stringify(selector)})?.innerText.toLowerCase() ?? "")`

export async function run({base, out}) {
  for (const [scheme, theme] of [["light", "paper"], ["dark", "matrix"]]) {
    const browser = await launch({width: 1536, height: 760, scheme})
    try {
      const alice = await browser.tab()
      const bob = await browser.tab()

      await alice.go(`${base}/five`)
      await waitFor(() => alice.evaluate(`!!document.querySelector("[data-phx-main].phx-connected")`), "lobby connects")
      await alice.evaluate(fill("create-form", "Alice", "green"))
      await waitFor(() => alice.evaluate(`${text("h1")}.includes("waiting for an opponent")`), "game created")
      const gameUrl = await alice.evaluate("location.href")
      if (process.env.DEBUG) console.log("    game url:", gameUrl)

      await bob.go(gameUrl)
      await waitFor(() => bob.evaluate(`${text("h1")}.includes("join the game")`), "join form shown")
      await bob.evaluate(fill("join-form", "Bob", "red"))
      await waitFor(() => alice.evaluate(`${text("#ready h1")}.includes("get ready")`), "ready step shown")
      const sizeBefore = await alice.evaluate(text("#board-size"))

      // Bob's window gets smaller: the Viewport hook tells the server, Alice sees the new size.
      await bob.send("Emulation.setDeviceMetricsOverride", {width: 1000, height: 600, deviceScaleFactor: 1, mobile: false})
      await waitFor(
        async () => (await alice.evaluate(text("#board-size"))) !== sizeBefore,
        `board size follows Bob's window (was ${sizeBefore})`,
      )
      assert((await alice.evaluate(text("#board-size"))).includes("50 × 30"), "board size 50 x 30")

      await alice.evaluate(`document.getElementById("ready-button").click()`)
      await waitFor(() => bob.evaluate(`${text("#ready-1")}.includes("ready")`), "Bob sees Alice is ready")
      await bob.screenshot(join(out, `five-ready-${theme}.png`))
      await bob.evaluate(`document.getElementById("ready-button").click()`)
      await waitFor(() => bob.evaluate(`${text("#turn")}.includes("your turn")`), "game started, Bob's turn")

      // The Countdown hook ticks without a server render.
      const before = await bob.evaluate(text("#turn-timer"))
      await waitFor(async () => (await bob.evaluate(text("#turn-timer"))) !== before, `turn timer ticks from ${before}`, 3_000)

      // A spectator finds the game in the lobby and shows up as a person icon.
      const carol = await browser.tab()
      await carol.go(`${base}/five`)
      await waitFor(() => carol.evaluate(`!!document.querySelector("#running-games a[href$='${new URL(gameUrl).pathname}']")`), "running game listed in the lobby")
      await carol.evaluate(`document.querySelector("#running-games a[href$='${new URL(gameUrl).pathname}']").click()`)
      await waitFor(() => carol.evaluate(`!!document.getElementById("five-board")`), "Carol watches the board")
      await waitFor(() => alice.evaluate(`!!document.querySelector("#watchers .tabler-user")`), "Alice sees one watcher")
      await bob.screenshot(join(out, `five-playing-${theme}.png`))
      await waitFor(() => alice.evaluate(`${text("#turn")}.includes("bob's turn")`), "Alice sees Bob's turn")

      // Bob builds below, Alice builds a row of five to the right of her start cell.
      const moves = [
        [bob, 0, 1], [alice, 1, 0], [bob, 1, 1], [alice, 2, 0],
        [bob, 2, 1], [alice, 3, 0], [bob, 3, 1], [alice, 4, 0],
      ]
      for (const [player, dx, dy] of moves) {
        const who = player === alice ? "alice" : "bob"
        await waitFor(() => player.evaluate(`${text("#turn")}.includes("your turn")`), `${who}'s turn before (${dx}, ${dy})`)
        await player.evaluate(click(dx, dy))
        await sleep(150)
      }

      await waitFor(() => alice.evaluate(`${text("#result h2")}.includes("you win")`), "Alice sees her win")
      await waitFor(() => bob.evaluate(`${text("#result h2")}.includes("alice wins")`), "Bob sees Alice's win")
      assert((await bob.evaluate(text("#result"))).includes("5 in a row after 9 cells"), "result text")

      await alice.screenshot(join(out, `five-alice-${theme}.png`))
      await bob.screenshot(join(out, `five-bob-${theme}.png`))

      // Rematch: Bob started the board last time, so now Alice moves first.
      await alice.evaluate(`document.getElementById("rematch").click()`)
      await waitFor(() => bob.evaluate(`${text("#rematch-status")}.includes("alice wants a rematch")`), "Bob sees the rematch request")
      await bob.evaluate(`document.getElementById("rematch").click()`)
      await waitFor(() => alice.evaluate(`${text("#turn")}.includes("your turn")`), "rematch started, Alice's turn")

      // Keyboard: the cursor starts next to Bob's start cell (above it), Enter places.
      await alice.evaluate(keys("ArrowUp"))
      await alice.screenshot(join(out, `five-keyboard-${theme}.png`))
      await alice.evaluate(keys("Enter"))
      await waitFor(() => bob.evaluate(`${text("#turn")}.includes("your turn")`), "Alice moved with the keyboard")

      // Touch: the first tap only previews, the second tap on the same cell places.
      await bob.evaluate(tap(0, 1))
      await sleep(300)
      assert((await bob.evaluate(text("#turn"))).includes("your turn"), "one tap doesn't place")
      await bob.screenshot(join(out, `five-touch-${theme}.png`))
      await bob.evaluate(tap(0, 1))
      await waitFor(() => alice.evaluate(`${text("#turn")}.includes("your turn")`), "Bob placed with two taps")

      // The lobby remembers the nickname (localStorage, shared by all tabs of the
      // browser): Bob joined last, so his name is filled in.
      await alice.go(`${base}/five`)
      await waitFor(
        () => alice.evaluate(`document.querySelector("#create-form input[name=name]")?.value === "Bob"`),
        "lobby remembers the last nickname",
      )

      const errors = [...alice.errors, ...bob.errors, ...carol.errors]
      assert(errors.length === 0, `${theme}: page errors: ${errors.join(" | ")}`)
    } finally {
      browser.close()
    }
  }
}
