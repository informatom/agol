# agol – Another Game of Life

A multiplayer Game of Life built with Phoenix, LiveView and Ash. The project is in the exploration phase.

## Rules

- **Automated tests are always appreciated.** Write tests together with every new feature and change, without being asked. Run them and report the results.
  - Elixir: ExUnit (generation step function, game processes, Ash resources and actions, LiveViews).
  - TypeScript: Vitest (canvas hook, input handling, decoding updates), plus a `tsc --noEmit` type check.
  - Rust: `cargo test` for the step function.
- Run everything with `mix precommit` (compile, format, ExUnit, `mix test.native`, `mix test.assets`).
- **Browser smoke tests:** `mix test.browser` (headless Chrome, ~15 s): starts its own server on port 4123, checks the screensaver in both themes and lets two tabs play Five in a row. Screenshots in `tmp/browser/`. Run it after UI or hook changes – LiveView tests can't see canvas or connect-param bugs. Scripts: `test/browser/*.mjs` (no npm dependencies).
- Phoenix coding guidelines: see [AGENTS.md](AGENTS.md).

## Layout

- `native/agol_life/` – Rust NIF (Rustler) that computes generations. The NIF glue sits behind the `nif` Cargo feature, so `cargo test --no-default-features` runs without Erlang.
- `lib/agol/life/` – board, rules, RLE parser, stall detection, board size from the window.
- `lib/agol/patterns/` – Ash pattern library; `priv/patterns/*.rle` are imported by `priv/repo/seeds.exs`.
- `lib/agol/screensaver/game.ex` – one GenServer per running screensaver.
- `lib/agol_web/live/screensaver_live.ex` + `assets/js/hooks/board.ts` – page and canvas hook.
- `lib/agol/five_in_a_row/` – Five in a row: `rules.ex` (pure rules), `colours.ex` (10 colours, contrast rule), `server.ex` (one GenServer per game, Registry + DynamicSupervisor). Pages: `lib/agol_web/live/five_*`; hooks `assets/js/hooks/five.ts`, `countdown.ts` (turn and leave timers), `viewport.ts` (window size during the ready step); per-tab player id `assets/js/player.ts`.
- PWA: `priv/static/manifest.json`, `priv/static/icons/` (from `icon.svg`), `priv/static/offline.html`, and `assets/js/sw.ts` (built to `priv/static/sw.js` by the esbuild `sw` profile; network first, pages never cached).
- Icons: Tabler, only the ones in use, vendored in `assets/vendor/tabler-icons/` (the full repository is over 1 GB). Add one with `mix agol.icon NAME` (`--filled`); `test/agol_web/components/icons_test.exs` fails if a used `tabler-*` class has no file.
- Tuning values (board size, speed, density, stall detection) live in `config/config.exs`.

## Working with decisions

- Open questions live in [backlog.md](backlog.md), numbered `#001`, `#002`, … Reference them by number.
- Decided questions and finished items move to [done.md](done.md) and keep their number.
- Check done.md before proposing something that may already be decided.

## Environment

- Development runs in dev mode on the developer's laptop. A test deployment runs on the home server with Docker Compose behind Caddy (`agol.mittenin.at`): `Dockerfile`, `docker-compose.yml`, `.env.example`, `docker/entrypoint.sh`, `lib/agol/release.ex`; guide in [DOCKER.md](DOCKER.md) (#016).
