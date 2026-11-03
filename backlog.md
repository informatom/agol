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

Implemented (`lib/agol/five_in_a_row/`, with tests):
- No legal move left = draw. Five **or more** in a row wins.
- The 10 colours: each colour has an identity (e.g. "red") with one variant per theme: dark, ink-like for paper, neon for matrix. Each viewer sees their own theme's variant. "Contrasting" works on identities: the colours sit on a wheel, and player 2 can't pick player 1's colour or its two neighbours (7 left).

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

Open:
- Confirm that six or more in a row also wins (classic "freestyle"), or require exactly five?
- Tune the colour values after playing with them (CSS variables `--colour-*` in `assets/css/app.css`).
- A time limit per turn, if games drag on (rule 6).
Status: partly decided

### #022 – Multiplayer board size
Both players' windows can differ. Before the game starts, the board is fixed to what fits both: the smaller width and the smaller height (in 20 px cells).
- Implemented for now: the size is fixed when player 2 joins; the bigger window shows the board centred with a margin; a window that gets too small scales the board down (clicks still hit the right cell).
- Open: a "ready" step so players can resize before the size is fixed?
Status: partly decided

### #021 – Starting and joining a game (anonymous)
- Decided: **shareable link + lobby.** Player 1 creates a game and gets a link; open games are also listed in a lobby.
- Implemented: a player is recognised by a per-tab id in `sessionStorage`. A reload keeps the seat; a new tab is a new player (so two tabs can play each other). Note: "duplicate tab" copies `sessionStorage`, so a duplicated tab is the same player.
- Implemented: a game ends when nobody has had it open for 60 s (config `:five_in_a_row, :idle_timeout`). Before that, a player can come back (reload or reopen the link in the same tab).
- Open: telling the other player when someone has left, giving up: see #024.
Status: partly decided


### #024 – Rematch and leaving a game
- A "Rematch" button after a game: same players, colours kept, the other player starts?
- Tell the other player when someone has left (closed the tab) – and let a player give up?
- Should the lobby remember your nickname and colour (e.g. in `localStorage`)?
Status: open

### #025 – Balance: who has the advantage?
Player 1's first cell is placed automatically in the middle, then player 2 moves. In classic five in a row the first player has a strong advantage. With the "touch on a side" rule it is unclear who is favoured.
- Watch real games, then decide: swap who starts in a rematch, or extra rules (e.g. player 1's second cell must not touch their first)?
Status: open

### #026 – Touch screens and keyboard
- On touch screens there is no hover, so no move preview: tap once to preview, tap again to place?
- Keyboard play (arrow keys + Enter) for accessibility?
- Small phones: 20 px cells may be too small to hit; zoom, or a smaller board?
Status: open

### #027 – Saving games and results
Games live only in memory (one process each) and are gone when they end or the server restarts.
- Store finished games (players, colours, moves, result) with Ash, e.g. for a history or a leaderboard? Needs accounts (#011) to be really useful.
- Survive a server restart during a game?
Status: open

### #029 – Spectators
Anyone with the link can watch a running game.
- Show how many people are watching?
- List running games in the lobby so others can watch?
Status: open

## Screensaver

### #032 – Restart on window resize?
A resized window only applies to the next game (#001); the running board keeps its size.
- Restart right away with the new size, or keep it as it is?
Status: open

## Housekeeping

### #030 – Leftovers from the generators
- `README.md` is still Phoenix's default text: describe agol, how to set it up and run the tests.
- Rustler: the Elixir package is 0.38, the Rust crate 0.39 (the generator picked the newest crate). Align them.
Status: open

### #031 – Service worker on a shared localhost port
The PWA's service worker is registered for `http://localhost:4000`. Other Phoenix projects on the same laptop usually also run on port 4000, so agol's worker would answer for them too: network first (mostly harmless), but when such a server is down, the browser shows agol's offline page.
- Run agol in dev on its own port (e.g. 4100)?
- Or only register the worker in production?
Status: open

## Operations

### #016 – Deployment
Where and how do we deploy (hosting, clustering, database)?
- During the exploration phase we develop in dev mode on the laptop only. Performance measurements (#013) are done there too.
Status: deferred
