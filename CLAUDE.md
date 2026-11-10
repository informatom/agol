# agol – Another Game of Life

A multiplayer Game of Life built with Phoenix, LiveView and Ash. The project is in the exploration phase: try the design on real devices first, think about real hosting later (#016).

## Rules

- **Automated tests are always appreciated.** Write tests together with every new feature and change, without being asked. Run them and report the results.
  - Elixir: ExUnit (generation step function, game processes, Ash resources and actions, LiveViews).
  - TypeScript: Vitest (canvas hook, input handling, decoding updates), plus a `tsc --noEmit` type check.
  - Rust: `cargo test` for the step function.
- Run everything with `mix precommit` (compile, format, ExUnit, `mix test.native`, `mix test.assets`).
- **Browser smoke tests:** `mix test.browser` (headless Chrome, ~15 s): builds assets, starts its own server on port 4123 (a running `mix phx.server` on 4000 stays untouched), checks the screensaver in both themes and lets two tabs play Five in a row. Screenshots in `tmp/browser/` – look at them for visual changes. Scripts: `test/browser/*.mjs`, helper `test/browser/lib/cdp.mjs` (no npm dependencies); add a check there for every new page or interaction.
  - Why: LiveView tests passed while the real page was broken (connect params arrive as strings; LiveView doesn't patch width/height of `phx-update="ignore"` canvases; window measured while scrollbars showed).
  - "Done" for anything visual = `mix precommit` + `mix test.browser` green.
  - The same scripts run against any server: `node test/browser/run.mjs <base-url> <out-dir>` (local Docker `http://localhost:4020`, home server `https://agol.mittenin.at`).
  - Pitfalls: in the matrix theme `innerText` is UPPERCASE (text-transform) – compare case-insensitively; wrap `x?.a ?? ""` in parentheses before chaining `.includes()`; call `Page.bringToFront` before screenshots of background tabs.
  - A running dev server may have stale config (`config/*.exs` and application children need a restart) – say so instead of guessing.
- **Missing global tools:** tell the user what to install globally (via asdf) and wait; don't install or emulate it in a scratchpad. Project-local dependencies (mix deps, npm packages in `assets/`) are fine. Versions are pinned in `.tool-versions` (erlang 29.1.1, elixir 1.20.4-otp-29); Rust is available.
- Phoenix coding guidelines: see [AGENTS.md](AGENTS.md).

## UI

- Two daisyUI themes: **matrix** (dark: green phosphor, glow, scanlines, monospace, uppercase panels – the user loves it, it can go even more matrix) and **paper** (light: e-book reader, serif, ink).
- Never use controls the browser draws itself (e.g. native `<select>` dropdowns) – they break the look. Use radio chips (`agol-chip`, `has-checked:`), `agol-panel` boxes, Tabler icons (`tabler-*`, not Heroicons). Colours come from CSS variables per theme (board `--board-*`, players `--colour-<name>`).
- Check every new UI in both themes (screenshots from `mix test.browser`).
- **Phone:** the user tests on a Fairphone 6 (Chrome, Android): 1116 x 2484 physical px ≈ **412 x 915 CSS px**. Convert if the user quotes physical pixels. Check layout changes at phone size; `test/browser/screensaver.mjs` has a phone check (headless Chrome won't go below 500 px wide, so it runs at 500 x 828).
- **Static files, PWA, install:** dev and test don't fingerprint assets, so some bugs only show in a prod build (e.g. a linked `manifest-<hash>.json` that `Plug.Static only:` doesn't serve). Build prod locally (see Environment), curl every link on the page, and/or curl `https://agol.mittenin.at`.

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

## Working style

- Decisions are made in **question rounds**: AskUserQuestion (up to 4 questions, recommended option first), then record the answers in backlog.md / done.md by number. The user often answers with "Other" and a free-text idea that changes the plan – read it carefully and follow it.
- When the user says "ask me one by one", ask one AskUserQuestion per topic/backlog item, in sequence.
- **Commit only when the user says "commit"**; one focused commit per feature. If a change mixes two features, offer to split it into two commits. After finishing a feature, summarise and wait.
- The user tests in their own browser while you work and sends short mid-turn messages (bugs, design wishes) – take them in immediately.
- For bigger work, build in **stages with checkpoints**: announce the stages up front; after each one say clearly "try X, Y, Z now" and that it's a good point to commit.

## Working with decisions

- Open questions live in [backlog.md](backlog.md), numbered `#001`, `#002`, … Reference them by number.
- Decided questions and finished items move to [done.md](done.md) and keep their number.
- Check done.md before proposing something that may already be decided.
- Decisions can be reversed after trying them (e.g. #029): update the done.md entry and note what it was before.

## Environment

- Development runs in dev mode on the developer's laptop; performance numbers come from there.
- A test deployment runs on the home server with Docker Compose (app + PostgreSQL 17) behind Caddy at `https://agol.mittenin.at` (Let's Encrypt), modelled on the mercator project (`/daten/DATA/phoenix/mercator`). Files: `Dockerfile`, `docker-compose.yml`, `.env.example`, `docker/entrypoint.sh`, `lib/agol/release.ex`; guide in [DOCKER.md](DOCKER.md) (#016). Keep the setup minimal (no mail, uploads, clustering) and in step with DOCKER.md.
  - Server: public IP 94.136.7.79; app on `127.0.0.1:4020`, the mercator demo (biber.mittenin.at) shares the host on 4010. The user deploys and pulls; Claude only tests from the laptop.
  - Domain DNS: mittenin.at is hosted at ipax (`ns1.ipax.at`), negative TTL 1 h.
- Local prod build without touching the user's setup: `docker compose --env-file <scratchpad env> -p agol-local up -d --build`, test, then `down -v`.
