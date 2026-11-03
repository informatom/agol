# agol – Backlog

Open questions and decisions. Reference them by number (e.g. "#003").
Decided items move to [done.md](done.md) and keep their number.

Status: `open` · `partly decided` · `decided` · `deferred`

## Five in a row (2 players)

### #020 – Five in a row: rules
Ruleset (decided; replaces the earlier two-colour Life idea):
1. Two players take turns, **one after the other**, placing **one cell** per turn. No Life algorithm runs in this mode.
2. **Start:** player 1's first cell is placed in the **middle of the board** automatically; it counts as player 1's. Then player 2 moves.
3. **Placing:** a new cell goes on an empty cell that touches an existing cell **on a side** (above, below, left or right; diagonal contact alone is not enough). Cells of **both colours** count, so players can block each other.
4. **Winning:** the first player with **5 in a row** of their colour wins: horizontally, vertically or diagonally.
5. **Edges:** the board does **not** wrap around. Rows of five must lie fully on the board.
6. **Time:** no time limit per turn (for now).
7. **Colours:** player 1 picks one of 10 colours; player 2 picks from a reduced set that contrasts with player 1's colour.

Open:
- The 10 colours. Proposal: each colour has an identity (e.g. "red") with one variant per theme: dark, ink-like for paper, neon for matrix. Each viewer sees their own theme's variant. "Contrasting" works on identities: the colours sit on a wheel, and player 2 can't pick player 1's colour or its two neighbours (7 left).

  | # | Colour | Paper | Matrix |
  |---|---|---|---|
  | 1 | red | `#b3261e` | `#ff3355` |
  | 2 | orange | `#c2570c` | `#ff8a1f` |
  | 3 | yellow | `#9a7b00` | `#ffe600` |
  | 4 | lime | `#5f7f00` | `#b6ff00` |
  | 5 | green | `#2e7d32` | `#00ff41` |
  | 6 | teal | `#00796b` | `#00ffc3` |
  | 7 | cyan | `#00838f` | `#00e5ff` |
  | 8 | blue | `#1f4fa3` | `#3d7bff` |
  | 9 | violet | `#6a3fb5` | `#b46bff` |
  | 10 | magenta | `#a0287a` | `#ff3dd8` |
- Implemented in `lib/agol/five_in_a_row/rules.ex` (with tests): no legal move left = draw; five **or more** in a row wins.
Status: partly decided

### #022 – Multiplayer board size
Both players' windows can differ. Before the game starts, the board is fixed to what fits both: the smaller width and the smaller height (in 20 px cells).
- Is the size fixed when player 2 joins, or can players resize until both press "ready"?
- What does the player with the bigger window see around the board (centred, empty margin)?
- What if a player resizes the window during the game: scale the canvas down, or show scrollbars?
Status: open

### #021 – Starting and joining a game (anonymous)
- Decided: **shareable link + lobby.** Player 1 creates a game and gets a link; open games are also listed in a lobby.
- How is an anonymous player recognised again after a page reload (session cookie)?
- What happens when a player leaves or disconnects mid-game?
Status: partly decided


## Operations

### #016 – Deployment
Where and how do we deploy (hosting, clustering, database)?
- During the exploration phase we develop in dev mode on the laptop only. Performance measurements (#013) are done there too.
Status: deferred
