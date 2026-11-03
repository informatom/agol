# agol – Done

Decided questions and finished items, moved here from [backlog.md](backlog.md). Numbers stay the same.

## Gameplay

### #001 – Board size and players per game
How big are the boards, and how many players can join one game?
- Cells are **20 × 20 px** (changed from 10 px: too small for game modes).
- **Screensaver** (single viewer): the board fills the viewer's browser window, i.e. as many 20 px cells as fit (e.g. 96 × 47 on a Full HD window). Clamped to 40 × 20 … 400 × 250. A resized window applies to the next game. Fallback without a window size: 95 × 45.
- **Multiplayer**: see #022 in backlog.
- History: first decision was 190 × 90 cells of 10 px.
- Players: **1 (screensaver) or 2.** No work for 3+ players now, but don't hard-code 2 where it's cheap to avoid (e.g. store players as a list).
Status: decided

### #002 – Real-time or turn-based
Do games run in real time, turn by turn, or does it depend on the mode?
- **It depends on the mode.**
- First mode: **screensaver**. One player who only watches; the board runs continuously. No interaction. Standard rules (B3/S23).
- Typical later modes: **turn by turn, 2 players**.
Status: decided

### #003 – Game modes
Which modes do we build, and in which order?
1. **Screensaver** (#002).
2. **Five in a row** (2 players, turn by turn): grow cells next to existing ones; first with five in a row wins. No Life algorithm. Details: #020 in backlog.
- History: the first idea for mode 2 was a two-colour Life game (Immigration rules); replaced by five in a row.
- Later candidates: shared sandbox, pattern duel, cell-by-cell duel, solo puzzles.
Status: decided

### #004 – Rules
Only B3/S23, or other rule sets?
- **The rule is a setting** on each mode/game, stored in B/S notation (e.g. `B3/S23`).
- Start with B3/S23 only. The Rust step function takes the rule as a parameter, so other rules (HighLife, Seeds, …) are a config change later.
Status: decided

### #005 – Grid edges
A wrap-around grid (torus), a fixed size with dead borders, or a sparse "infinite" grid?
- **Wrap-around (torus).** The left edge neighbours the right edge, the top neighbours the bottom.
- Patterns keep living at the edges, and gliders come back around, so stall detection (#014) also catches them.
Status: decided

### #011 – Accounts
Accounts or anonymous play?
- **Anonymous first.** Players pick a nickname; no sign-up.
- Accounts (AshAuthentication) come later, e.g. for saved patterns, game history and leaderboards.
- Joining and recognising anonymous players: #021 in backlog.
Status: decided

## Screensaver mode

### #012 – Starting pattern
How does the board start: random cells, a known pattern, or a random pick from a pattern library?
- **Pick from a pattern library.** "Random" is one of the entries in the library.
- Random density: 25 % (#017). Pattern source and format: see #015.
Status: decided

### #015 – Pattern library: source and format
Where do the patterns come from, and how are they stored?
- **RLE files** (the standard Game of Life pattern format, copyable from LifeWiki) in `priv/patterns`.
- **Imported into an Ash `Pattern` resource** via seeds. This is ready for user-saved patterns later (#011).
Status: decided

### #013 – Speed
How many generations per second? Fixed, or adjustable by the viewer?
- **Fixed to start with.** Measure how the server and browser cope, then decide whether to make it adjustable.
- Starting value: 5 generations/s (#017).
- Measured in dev: the laptop isn't bothered at all by computing or sending (one generation ≈ 0.1 ms in Rust).
Status: decided (revisit after measuring)

### #014 – When the board dies out or stalls
What happens when every cell is dead, or the board only repeats itself (still lifes and oscillators)?
- **If we can detect it: stop the simulation and ask the user which mode to play next.**
- The dialog also offers **"Continue anyway"**: the same board keeps running with stall detection off for the rest of that run. Not offered when the board is empty.
- Detection, the board counts as stalled when any of these is true:
  1. **Empty:** no live cells.
  2. **Exact repeat:** the current board matches one of the last N generations (by hash). Catches still lifes and oscillators.
  3. **Flat population:** the number of live cells stays within 3 % over the last 200 generations (was 10, see #023), i.e. (max − min) / max ≤ 3 %. Catches slow cases like a lone glider, which on the 190 × 90 torus would take 6,840 generations to repeat exactly.
- Values for N, 3 % and 200: see #017.
Status: decided

### #017 – Screensaver tuning values
All values live in config, so they are easy to change.
- Random pattern density (#012): **25 %**.
- Generations per second (#013): **5**.
- Stall detection (#014): hash history **N = 30** generations; population band **3 % over 200 generations** (#023; was 10).
- Watch for false stalls: a busy board can keep a nearly constant population for 10 generations (2 s at 5/s). If that happens, widen the window or tighten the band.
Status: decided (revisit after watching it run)

### #023 – Spaceships stall too early
The flat-population rule stopped a lone Glider after 9 generations.
- **The population window is now 200 generations** (40 s at 5/s) instead of 10. A lone glider flies for 199 generations before the dialog appears; busy boards are much less likely to be stopped too early.
Status: decided

## Architecture

### #006 – Who runs the simulation
Server-authoritative, or lockstep (browsers compute; the server only orders player inputs)?
- **Server-authoritative.** The game process computes each generation and sends it to the browsers. Simple, no cheating, all players see the same board.
Status: decided

### #007 – LiveView vs. Phoenix Channels
LiveView for the whole app, or a dedicated Channel for streaming the grid?
- **LiveView only.** The LiveView pushes each generation to the canvas hook with `push_event`. One connection.
- Add a dedicated Channel later only if measurements show a need.
Status: decided

### #009 – Update format
How do we send each generation: the full board, only the changed cells, or a binary encoding?
- **Full board every generation, then measure.** Simplest and always correct.
- Optimise (changed cells only, binary bitmap) only if measurements show a need.
Status: decided

### #010 – Simulation engine
How does the server compute the next generation (only this function; the app is #018)?
- **Rust NIF via Rustler.** The step function is written in Rust and called from Elixir.
- Kept behind a small Elixir module interface, so the rest of the app doesn't depend on Rust.
- Needs a Rust toolchain on the dev laptop. Tests: `cargo test` for the Rust code, ExUnit for the Elixir interface.
Status: decided

### #018 – Application framework
Which frameworks do we build the app on?
- **Phoenix + LiveView** for web and UI.
- **Ash** for the domain: users (AshAuthentication), modes, patterns, games, players, results. The team knows Ash and has good results with it in other projects.
- **OTP** (GenServer, Registry, DynamicSupervisor) for running games: one process per game holds the board in memory and ticks.
- Ash stays out of the per-tick loop. Ash actions cover the moments that matter: start game, make a move, end game, save result.
- Computing a generation is a separate function, see #010.
Status: decided

### #008 – Grid rendering in the browser
How do we draw the grid: `<canvas>` (2D or WebGL) or HTML/SVG?
- **Canvas 2D.** 190 × 90 cells at ~10 generations/s is easy for it.
- HTML/SVG is ruled out: 17,100 DOM elements updated 10× per second is too slow.
- WebGL/PixiJS only if we later need much bigger boards, zoom/pan or effects.
Status: decided

## Testing

### #028 – Browser tests
LiveView tests missed two bugs that only showed in a real browser (window size as text, canvas pixel size).
- **Smoke tests in the repo:** `mix test.browser` drives headless Chrome over the DevTools protocol with small Node scripts in `test/browser/` (no npm dependencies, no global installs). It starts its own server on port 4123.
- Checks: the screensaver in both themes (board fills the window, cells drawn, pattern dialog opens, no page errors); two tabs play Five in a row to a win.
- It found a third browser-only bug right away: the window was measured while the first render briefly had scrollbars, so the board was one row short. Fixed (measure `innerWidth`/`innerHeight`, board pages don't scroll).
- Wallaby or Playwright: not needed for now.
Status: decided

## Frontend

### #019 – Frontend JS
Alpine.js, Svelte, or something else?
- **No Alpine, no Svelte for now.** App UI uses LiveView and its JS commands (`JS.show`, `JS.toggle`, …).
- **Board: a LiveView hook in TypeScript** that owns the canvas, draws each generation (`handleEvent`) and sends input (`pushEvent`). Colocated hooks (LiveView 1.1) where it fits.
- TypeScript chosen for type safety and better testability. esbuild only strips types, so add a `tsc --noEmit` check. Unit tests with Vitest.
- LiveSvelte stays an option if a complex client-side editor (e.g. a pattern editor) is needed later.
Status: decided
