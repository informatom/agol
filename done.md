# agol – Done

Decided questions and finished items, moved here from [backlog.md](backlog.md). Numbers stay the same.

## Gameplay

### #002 – Real-time or turn-based
Do games run in real time, turn by turn, or does it depend on the mode?
- **It depends on the mode.**
- First mode: **screensaver**. One player who only watches; the board runs continuously. No interaction. Standard rules (B3/S23).
- Typical later modes: **turn by turn, 2 players**.
Status: decided

### #005 – Grid edges
A wrap-around grid (torus), a fixed size with dead borders, or a sparse "infinite" grid?
- **Wrap-around (torus).** The left edge neighbours the right edge, the top neighbours the bottom.
- Patterns keep living at the edges, and gliders come back around, so stall detection (#014) also catches them.
Status: decided

## Screensaver mode

### #012 – Starting pattern
How does the board start: random cells, a known pattern, or a random pick from a pattern library?
- **Pick from a pattern library.** "Random" is one of the entries in the library.
- Random density: see #017. Pattern source and format: see #015.
Status: decided

### #013 – Speed
How many generations per second? Fixed, or adjustable by the viewer?
- **Fixed to start with.** Measure how the server and browser cope, then decide whether to make it adjustable.
- Starting value: see #017.
Status: decided (revisit after measuring)

### #014 – When the board dies out or stalls
What happens when every cell is dead, or the board only repeats itself (still lifes and oscillators)?
- **If we can detect it: stop the simulation and ask the user which mode to play next.**
- Detection: an empty board is easy to spot. Repetition can be found by keeping hashes of the last N generations and checking whether the current board matches one of them. This catches still lifes and oscillators with a period up to N.
- The grid wraps around (#005), so gliders flying forever eventually return to the same position and are caught too.
- N: see #017.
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

## Frontend

### #019 – Frontend JS
Alpine.js, Svelte, or something else?
- **No Alpine, no Svelte for now.** App UI uses LiveView and its JS commands (`JS.show`, `JS.toggle`, …).
- **Board: a LiveView hook in TypeScript** that owns the canvas, draws each generation (`handleEvent`) and sends input (`pushEvent`). Colocated hooks (LiveView 1.1) where it fits.
- TypeScript chosen for type safety and better testability. esbuild only strips types, so add a `tsc --noEmit` check. Unit tests with Vitest.
- LiveSvelte stays an option if a complex client-side editor (e.g. a pattern editor) is needed later.
Status: decided
