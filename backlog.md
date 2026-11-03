# agol – Backlog

Open questions and decisions. Reference them by number (e.g. "#003").
Decided items move to [done.md](done.md) and keep their number.

Status: `open` · `partly decided` · `decided` · `deferred`

## Gameplay

### #001 – Board size and players per game
How big are the boards, and how many players can join one game?
- Board size: **190 × 90 cells** (17,100 cells), 10 × 10 px each, so 1900 × 900 px. Fits a normal browser window on a Full HD screen without scrolling.
- Players per game: depends on the mode. Screensaver: 1 (watching only). Typical games: 2 (see #002 in done.md). Whether modes with more than 2 players exist is still open.
Status: partly decided

### #003 – Game modes
Which modes do we build, and in which order?
Candidates: shared sandbox, two-colour battle (Immigration), turn-based placement, pattern duel, solo puzzles.
- First mode: screensaver (see #002 in done.md).
- Which 2-player turn-based modes come next is still open.
Status: partly decided

### #004 – Rules
Use only the classic B3/S23 rule, or allow configurable rules (HighLife B36/S23, Seeds B2/S, …)?
- Screensaver mode uses B3/S23.
- Whether other modes get configurable rules is still open.
Status: partly decided

### #005 – Grid edges
A wrap-around grid (torus), a fixed size with dead borders, or a sparse "infinite" grid?
Status: open

## Architecture

### #006 – Who runs the simulation
Server-authoritative (the server computes and broadcasts each generation), or lockstep (clients compute it; the server only orders player inputs)?
Leaning: start server-authoritative.
Status: open

### #007 – LiveView vs. Phoenix Channels
LiveView for the whole app, or a dedicated Channel for streaming the grid?
Leaning: LiveView, plus a JS hook that draws the grid and receives updates via `push_event`. Add a Channel only if needed.
Status: open

### #008 – Grid rendering in the browser
How do we draw the grid: `<canvas>` (2D or WebGL) or HTML/SVG?
Leaning: canvas.
Status: open

### #009 – Update format
How do we send each generation: the full board, only the changed cells, or a binary encoding?
Status: open

### #010 – Simulation engine
Plain Elixir, Nx (matrix operations), or a Rust NIF via Rustler?
Leaning: plain Elixir behind a small interface, so we can swap it later.
Status: open

## Product

### #011 – Accounts and saved data
Do we need accounts, saved patterns, and leaderboards, or are anonymous rooms enough at first?
Status: open

## Screensaver mode

### #015 – Pattern library: source and format
Where do the patterns come from, and how are they stored? For example, RLE files (the standard Game of Life pattern format, used on LifeWiki), stored in the repo or in a database.
Status: open

### #017 – Screensaver tuning values
Values to pick while building the screensaver (all in config, easy to change):
- Density of the "random" pattern (#012), e.g. 25 %.
- Generations per second (#013), suggestion: 10.
- How many past generations to keep for stall detection (#014), N.
Status: open

## Operations

### #016 – Deployment
Where and how do we deploy (hosting, clustering, database)?
- During the exploration phase we develop in dev mode on the laptop only. Performance measurements (#013) are done there too.
Status: deferred
