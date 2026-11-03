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

## Product

### #011 – Accounts and saved data
Do we need accounts, saved patterns, and leaderboards, or are anonymous rooms enough at first?
Status: open

## Operations

### #016 – Deployment
Where and how do we deploy (hosting, clustering, database)?
- During the exploration phase we develop in dev mode on the laptop only. Performance measurements (#013) are done there too.
Status: deferred
