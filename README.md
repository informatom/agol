# agol – Another Game of Life

A multiplayer Game of Life playground built with Phoenix, LiveView and Ash.
The project is in the exploration phase: it runs in dev mode on a laptop,
deployment comes later (backlog #016).

## Game modes

### Screensaver (`/`)

One viewer, no interaction. A Game of Life board (rules B3/S23, wrap-around
edges) fills the browser window with 20 px cells and runs continuously. It
starts from a pattern in the library (glider gun, pulsar, R-pentomino, …) or a
random board. Every visit starts with random cells and the "Pick Another Game
of Life" dialog open over the running board: choose a pattern, switch to Five in a row, or keep
watching. When the board dies out or stalls, the same dialog offers the next
pattern, and the button next to the theme switcher opens it at any time.

### Five in a row (`/five`)

Two players, turn by turn, no Life algorithm:

1. Player 1 creates a game in the lobby (nickname and one of 10 colours) and
   shares the link. Open games are also listed in the lobby.
2. Player 2 joins and picks a colour that contrasts with player 1's.
3. **Ready step:** both see the board size that fits both windows, updated live
   while either window is resized. The size is fixed once both press Ready.
4. **Play:** the starting player's first cell sits in the middle. After that
   each player places one cell per turn, on an empty cell that touches an
   existing cell on a side (diagonal contact doesn't count). First with five
   or more in a row (across, down or diagonal) wins. The board doesn't wrap
   around. No legal move left means a draw.
5. **Time:** 100 s per turn, with a countdown. Running out loses the game. A
   player who closes their tab has 100 s to come back, otherwise they lose.
   There's a Give up button (with a confirmation).
6. **Rematch:** both press Rematch; same board and colours, and the other
   player starts.

Input: mouse (hover to preview, click to place), touch (tap to preview, tap the
same cell again to place) and keyboard (arrow keys move a cursor, Enter or
Space places).

Players are anonymous: each browser tab gets its own player id, so a reload
keeps your seat and two tabs can play against each other. The lobby remembers
your nickname. Anyone with the link can watch; running games are listed in the
lobby, and spectators show up as person icons on the board.

### Themes and PWA

Two themes: **paper** (light, ink on paper) and **matrix** (dark, neon on
black), or follow the system setting. agol can be installed as a PWA; the
service worker is network first and shows an offline page when the server is
down.

## Setup

Tools (via [asdf](https://asdf-vm.com/); versions in `.tool-versions`):

- Erlang 29 and Elixir 1.20
- Rust, stable (for the NIF that computes generations)
- Node.js (only for the TypeScript type check and Vitest)
- PostgreSQL, reachable as `postgres`/`postgres` on localhost (see
  `config/dev.exs`)
- Google Chrome, for the browser smoke tests (set `$CHROME` if it isn't
  `google-chrome`)

Then:

```sh
mix setup                      # deps, database, assets, pattern library seeds
npm install --prefix assets    # TypeScript and Vitest
mix phx.server                 # or: iex -S mix phx.server
```

Open [localhost:4000](http://localhost:4000) for the screensaver and
[localhost:4000/five](http://localhost:4000/five) for Five in a row.

## Deployment

To run agol on a server with Docker Compose behind a reverse proxy (e.g. the
home server at agol.mittenin.at), see [DOCKER.md](DOCKER.md): `.env` settings,
the Caddy config, build, update and rollback.

## Tests

```sh
mix precommit      # compile (warnings as errors), format, ExUnit, cargo test, tsc + Vitest
mix test.browser   # headless Chrome smoke tests, ~15 s
```

- **ExUnit** covers the Life step, the game processes, the Ash resources and the
  LiveViews.
- **`mix test.native`** runs `cargo test --no-default-features` on the step
  function, without Erlang.
- **`mix test.assets`** runs `tsc --noEmit` and Vitest for the canvas hooks.
- **`mix test.browser`** starts its own server on port 4123 and drives Chrome
  over the DevTools protocol (`test/browser/*.mjs`, no npm dependencies). It
  checks the screensaver in both themes and has two tabs play a full Five in a
  row game: ready step with a resize, mouse, keyboard and touch moves, a
  spectator from the lobby, a rematch. Screenshots go to `tmp/browser/`. Run it
  after UI or hook changes; LiveView tests can't see canvas or connect-param
  bugs.

## Architecture

- **Phoenix + LiveView** for pages and UI. There is no client framework: board
  pages use a `<canvas>` (Canvas 2D) owned by a LiveView hook written in
  TypeScript (`assets/js/hooks/`).
- **OTP** runs the games. Each screensaver and each Five in a row game is its
  own GenServer that keeps its board in memory
  (`lib/agol/screensaver/game.ex`, `lib/agol/five_in_a_row/server.ex`, with
  Registry and DynamicSupervisor). Changes go out over Phoenix PubSub.
- **Rust NIF** (Rustler, `native/agol_life/`) computes Life generations. The
  NIF glue sits behind the `nif` Cargo feature, so the step function can be
  tested without Erlang.
- **Ash** for the domain. So far that's the pattern library
  (`lib/agol/patterns/`), seeded from the RLE files in `priv/patterns/`. Ash
  stays out of the per-tick loop.
- **Updates to the browser:** each generation or move is pushed as one byte per
  cell (base64). The hook draws it with the theme's colours from CSS variables,
  so every viewer sees their own theme.
- **Pure rules** are kept apart from processes:
  `lib/agol/five_in_a_row/rules.ex` (Five in a row),
  `lib/agol/five_in_a_row/colours.ex` (10 colours and the contrast rule),
  `lib/agol/life/` (board, RLE parser, stall detection, board size from the
  window).
- Tuning values (board size, speed, density, stall detection, Five in a row
  timeouts) live in `config/config.exs`.

## Working with the backlog

Decisions are made as numbered questions:

- [backlog.md](backlog.md) holds open and deferred questions, numbered `#001`,
  `#002`, …
- Once decided or done, an item moves to [done.md](done.md) and keeps its
  number. Code comments and commits refer to these numbers (e.g. "#022").
- Check done.md before proposing something; it may already be decided.

Coding guidelines for Phoenix, LiveView and Ash: [AGENTS.md](AGENTS.md).
Project rules for AI assistants: [CLAUDE.md](CLAUDE.md).
