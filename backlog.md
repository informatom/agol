# agol – Backlog

Open questions and decisions. Reference them by number (e.g. "#003").

Status: `open` · `decided` · `deferred`

## Gameplay

### #001 – Board size and players per game
How big are the boards, and how many players can join one game?
Status: open

### #002 – Real-time or turn-based
Do games run in real time, turn by turn, or does it depend on the mode?
Status: open

### #003 – Game modes
Which modes do we build, and in which order?
Candidates: shared sandbox, two-colour battle (Immigration), turn-based placement, pattern duel, solo puzzles.
Status: open

### #004 – Rules
Use only the classic B3/S23 rule, or allow configurable rules (HighLife B36/S23, Seeds B2/S, …)?
Status: open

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
