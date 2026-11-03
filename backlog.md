# agol – Backlog

Open questions and decisions. Reference them by number (e.g. "#003").
Decided items move to [done.md](done.md) and keep their number.

Status: `open` · `partly decided` · `decided` · `deferred`

## Two-colour placement mode

### #020 – Two-colour placement: rules and values
- How many cells does a player place per turn (K)?
- How many generations run after each turn (M)?
- How many rounds per game (R), or play until one colour is gone?
- Where can a player place cells: anywhere on empty cells, only in their own half, or also on top of enemy cells?
- Do both players place at the same time (hidden), or one after the other?
- What happens on a tie?
Note: the Rust step function must track colours (newborn cell takes the majority colour of its 3 parents).
Status: open

### #022 – Multiplayer board size
Both players' windows can differ. Before the game starts, the board is fixed to what fits both: the smaller width and the smaller height (in 20 px cells).
- Is the size fixed when player 2 joins, or can players resize until both press "ready"?
- What does the player with the bigger window see around the board (centred, empty margin)?
- What if a player resizes the window during the game: scale the canvas down, or show scrollbars?
Status: open

### #021 – Starting and joining a game (anonymous)
- How does player 2 join: a shareable link, a lobby list of open games, or both?
- How is an anonymous player recognised again after a page reload (session cookie)?
- What happens when a player leaves or disconnects mid-game?
Status: open

## Screensaver

### #023 – Spaceships stall too early
The "flat population" stall rule (#014: live cells within 3 % over 10 generations) stops a lone Glider after 9 generations and the Lightweight spaceship about as fast. Both are nearly useless as screensaver patterns that way.
Options:
- Skip the population rule for small boards (e.g. fewer than 50 live cells), and rely on the exact-repeat check plus a long history.
- Use a much longer window for the population rule (e.g. 200 generations instead of 10).
- Let a moving pattern run until it wraps around and repeats exactly (a glider on a 96 × 47 board: 4 × lcm(96, 47) = 18,048 generations ≈ 1 hour at 5/s).
Status: open

## Operations

### #016 – Deployment
Where and how do we deploy (hosting, clustering, database)?
- During the exploration phase we develop in dev mode on the laptop only. Performance measurements (#013) are done there too.
Status: deferred
