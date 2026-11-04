# agol – Backlog

Open questions and decisions. Reference them by number (e.g. "#003").
Decided items move to [done.md](done.md) and keep their number.

Status: `open` · `partly decided` · `decided` · `deferred`

## Phase 1

### Operations

#### #016 – Deployment
Where and how do we deploy (hosting, clustering, database)?
- During the exploration phase we develop in dev mode on the laptop only. Performance measurements (#013) are done there too.
- First step: a **test deployment on the home server** with Docker Compose (app + PostgreSQL 17) behind Caddy at `agol.mittenin.at`, see [DOCKER.md](DOCKER.md). Single node, games in memory.
- Open: hosting for real use, clustering (games are one process each on one node), backups once something is stored (#027).
Status: partly decided

## Phase 2

### Five in a row (2 players)

#### #027 – Saving games and results
Games live only in memory (one process each) and are gone when they end or the server restarts.
- Store finished games (players, colours, moves, result) with Ash, e.g. for a history or a leaderboard? Needs accounts (#011) to be really useful.
- Survive a server restart during a game?
- **Deferred.** Storing finished games waits for accounts (#011). Surviving a server restart waits for deployment (#016); until then a restart ends running games.
Status: deferred
