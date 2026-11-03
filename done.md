# agol – Done

Decided questions and finished items, moved here from [backlog.md](backlog.md). Numbers stay the same.

## Gameplay

### #002 – Real-time or turn-based
Do games run in real time, turn by turn, or does it depend on the mode?
- **It depends on the mode.**
- First mode: **screensaver**. One player who only watches; the board runs continuously. No interaction. Standard rules (B3/S23).
- Typical later modes: **turn by turn, 2 players**.
Status: decided

## Screensaver mode

### #012 – Starting pattern
How does the board start: random cells, a known pattern, or a random pick from a pattern library?
- **Pick from a pattern library.** "Random" is one of the entries in the library.
- Random density: see #017. Pattern source and format: see #015.
Status: decided

### #013 – Speed
How many generations per second? Fixed, or adjustable by the viewer?
- **Fixed to start with.** Measure how the server and browser cope, then decide whether to make it adjustable.
- Starting value: see #017.
Status: decided (revisit after measuring)

### #014 – When the board dies out or stalls
What happens when every cell is dead, or the board only repeats itself (still lifes and oscillators)?
- **If we can detect it: stop the simulation and ask the user which mode to play next.**
- Detection: an empty board is easy to spot. Repetition can be found by keeping hashes of the last N generations and checking whether the current board matches one of them. This catches still lifes and oscillators with a period up to N.
- Gliders flying forever are only caught this way on a wrap-around grid, where they eventually return to the same position (depends on #005).
- N: see #017.
Status: decided
