//! Game of Life step function for agol.
//!
//! A board is a flat byte array of `width * height` cells, row by row.
//! `0` is a dead cell, any other value is a live cell of that colour.
//! The grid wraps around at the edges (torus).
//!
//! Rules are bit masks: bit `n` of `birth` set means a dead cell with `n`
//! live neighbours is born; bit `n` of `survive` set means a live cell with
//! `n` live neighbours survives. B3/S23 is `birth = 1 << 3`,
//! `survive = (1 << 2) | (1 << 3)`.

#[cfg(feature = "nif")]
use rustler::{Binary, Env, Error, NewBinary};

#[cfg(feature = "nif")]
#[rustler::nif]
fn step<'a>(
    env: Env<'a>,
    cells: Binary,
    width: usize,
    height: usize,
    birth: u16,
    survive: u16,
) -> Result<Binary<'a>, Error> {
    if width == 0 || height == 0 || cells.len() != width * height {
        return Err(Error::BadArg);
    }
    let mut out = NewBinary::new(env, cells.len());
    step_into(cells.as_slice(), out.as_mut_slice(), width, height, birth, survive);
    Ok(out.into())
}

#[cfg(feature = "nif")]
#[rustler::nif]
fn live_count(cells: Binary) -> usize {
    count_live(cells.as_slice())
}

pub fn count_live(cells: &[u8]) -> usize {
    cells.iter().filter(|&&c| c != 0).count()
}

/// Computes the next generation of `src` into `dst`.
pub fn step_into(src: &[u8], dst: &mut [u8], width: usize, height: usize, birth: u16, survive: u16) {
    for y in 0..height {
        let up = (y + height - 1) % height;
        let down = (y + 1) % height;
        for x in 0..width {
            let left = (x + width - 1) % width;
            let right = (x + 1) % width;
            let neighbours = [
                src[up * width + left],
                src[up * width + x],
                src[up * width + right],
                src[y * width + left],
                src[y * width + right],
                src[down * width + left],
                src[down * width + x],
                src[down * width + right],
            ];
            let n = neighbours.iter().filter(|&&c| c != 0).count();
            let current = src[y * width + x];

            dst[y * width + x] = if current != 0 {
                if survive >> n & 1 == 1 { current } else { 0 }
            } else if birth >> n & 1 == 1 {
                majority_colour(&neighbours)
            } else {
                0
            };
        }
    }
}

/// The most common colour among the live neighbours. Ties go to the lower
/// colour value, so the result is deterministic.
fn majority_colour(neighbours: &[u8; 8]) -> u8 {
    let mut best = 0u8;
    let mut best_count = 0usize;
    for &c in neighbours.iter().filter(|&&c| c != 0) {
        let count = neighbours.iter().filter(|&&o| o == c).count();
        if count > best_count || (count == best_count && c < best) {
            best = c;
            best_count = count;
        }
    }
    best
}

#[cfg(feature = "nif")]
rustler::init!("Elixir.Agol.Life.Native");

#[cfg(test)]
mod tests {
    use super::*;

    const B3: u16 = 1 << 3;
    const S23: u16 = (1 << 2) | (1 << 3);

    fn board(width: usize, height: usize, live: &[(usize, usize, u8)]) -> Vec<u8> {
        let mut cells = vec![0u8; width * height];
        for &(x, y, c) in live {
            cells[y * width + x] = c;
        }
        cells
    }

    fn step(cells: &[u8], width: usize, height: usize) -> Vec<u8> {
        let mut out = vec![0u8; cells.len()];
        step_into(cells, &mut out, width, height, B3, S23);
        out
    }

    #[test]
    fn empty_board_stays_empty() {
        let cells = board(5, 5, &[]);
        assert_eq!(step(&cells, 5, 5), cells);
    }

    #[test]
    fn block_is_a_still_life() {
        let cells = board(6, 6, &[(2, 2, 1), (3, 2, 1), (2, 3, 1), (3, 3, 1)]);
        assert_eq!(step(&cells, 6, 6), cells);
    }

    #[test]
    fn blinker_oscillates_with_period_two() {
        let horizontal = board(5, 5, &[(1, 2, 1), (2, 2, 1), (3, 2, 1)]);
        let vertical = board(5, 5, &[(2, 1, 1), (2, 2, 1), (2, 3, 1)]);
        assert_eq!(step(&horizontal, 5, 5), vertical);
        assert_eq!(step(&vertical, 5, 5), horizontal);
    }

    #[test]
    fn single_cell_dies() {
        let cells = board(5, 5, &[(2, 2, 1)]);
        assert_eq!(count_live(&step(&cells, 5, 5)), 0);
    }

    #[test]
    fn blinker_wraps_around_the_edges() {
        // Horizontal blinker crossing the left/right edge on row 0.
        let cells = board(5, 5, &[(4, 0, 1), (0, 0, 1), (1, 0, 1)]);
        // Becomes vertical at x = 0, crossing the top/bottom edge.
        let expected = board(5, 5, &[(0, 4, 1), (0, 0, 1), (0, 1, 1)]);
        assert_eq!(step(&cells, 5, 5), expected);
    }

    #[test]
    fn glider_returns_to_start_on_a_torus() {
        // A glider moves 1 cell diagonally every 4 generations, so on an
        // 8 x 8 torus it is back at its start after 4 * 8 = 32 generations.
        let start = board(8, 8, &[(1, 0, 1), (2, 1, 1), (0, 2, 1), (1, 2, 1), (2, 2, 1)]);
        let mut cells = start.clone();
        for generation in 1..=32 {
            cells = step(&cells, 8, 8);
            assert_eq!(count_live(&cells), 5, "generation {generation}");
            if generation < 32 {
                assert_ne!(cells, start, "generation {generation}");
            }
        }
        assert_eq!(cells, start);
    }

    #[test]
    fn newborn_takes_majority_colour_of_parents() {
        // Dead cell (1, 1) has 3 neighbours: two of colour 2, one of colour 1.
        let cells = board(5, 5, &[(0, 0, 2), (2, 0, 2), (1, 2, 1)]);
        assert_eq!(step(&cells, 5, 5)[1 * 5 + 1], 2);
    }

    #[test]
    fn survivor_keeps_its_colour() {
        let cells = board(6, 6, &[(2, 2, 1), (3, 2, 2), (2, 3, 2), (3, 3, 1)]);
        assert_eq!(step(&cells, 6, 6), cells);
    }

    #[test]
    fn colour_tie_goes_to_lower_colour() {
        assert_eq!(majority_colour(&[2, 1, 0, 0, 0, 0, 0, 0]), 1);
        assert_eq!(majority_colour(&[1, 2, 0, 0, 0, 0, 0, 0]), 1);
    }

    #[test]
    fn rule_masks_are_respected() {
        // HighLife (B36/S23): a dead cell with 6 neighbours is born.
        let cells = board(5, 5, &[(0, 0, 1), (1, 0, 1), (2, 0, 1), (0, 2, 1), (1, 2, 1), (2, 2, 1)]);
        let mut out = vec![0u8; 25];
        step_into(&cells, &mut out, 5, 5, (1 << 3) | (1 << 6), S23);
        assert_eq!(out[1 * 5 + 1], 1);
        step_into(&cells, &mut out, 5, 5, B3, S23);
        assert_eq!(out[1 * 5 + 1], 0);
    }
}
