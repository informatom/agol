# agol – Backlog

Open questions and decisions. Reference them by number (e.g. "#003").
Decided items move to [done.md](done.md) and keep their number.

Status: `open` · `partly decided` · `decided` · `deferred`

## Five in a row (2 players)

### #027 – Saving games and results
Games live only in memory (one process each) and are gone when they end or the server restarts.
- Store finished games (players, colours, moves, result) with Ash, e.g. for a history or a leaderboard? Needs accounts (#011) to be really useful.
- Survive a server restart during a game?
- **Deferred.** Storing finished games waits for accounts (#011). Surviving a server restart waits for deployment (#016); until then a restart ends running games.
Status: deferred

## Housekeeping

### #030 – Leftovers from the generators
- `README.md` is still Phoenix's default text: describe agol, how to set it up and run the tests.
- Rustler: the Elixir package is 0.38, the Rust crate 0.39 (the generator picked the newest crate). Align them.
- Decided: **README in full:** what agol is, the game modes, setup (asdf tools), running, tests (`mix precommit`, `mix test.browser`), an architecture overview and the backlog workflow.
- Decided: **upgrade the Elixir package to 0.39** to match the crate (or pin the crate to 0.38 if 0.39 isn't on hex).
Status: decided, to do

## Operations

### #016 – Deployment
Where and how do we deploy (hosting, clustering, database)?
- During the exploration phase we develop in dev mode on the laptop only. Performance measurements (#013) are done there too.
Status: deferred
