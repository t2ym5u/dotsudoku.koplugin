# Changelog

All notable changes to this project will be documented in this file.

## [1.0.3] - 2026-12-09

### Changed
- Picks up sudoku-common 1.17.0: in the board zoom several short drags add
  up.

## [1.0.2] - 2026-12-09

### Changed
- Picks up sudoku-common 1.16.0: on small cells (16×16, and 12×12 on a
  6-inch reader) a zoom shows part of the grid magnified; board refreshes go
  through the screen.

## [1.0.1] - 2026-12-09

### Changed
- Picks up sudoku-common 1.15.0: a Records screen (puzzles solved, best
  times, streaks), Daily Challenge solves counted, and the shared Display
  setting (larger digits, thicker lines, controls on the left in landscape).

## [1.0.0] - 2026-11-30

### Added
- First release: Dot Sudoku, 9×9 Sudoku with Kropki dots (white: consecutive, black:
  double) on every pair of side-by-side cells that qualifies. The dots are
  cell constraints of sudoku-common's solver, so the generator digs out the
  clues they make unnecessary. Three levels (about 37, 17 and 3 given
  digits), dug as the family's Easy, Hard and Expert: with every dot shown,
  a Medium dug as such came out as deep as Hard. Hint, notes, undo, check
  (broken dots flagged), show solution, auto-save.
- Rule menu (kept with the grid): Dots; Full dots, where every dot is
  shown and a missing dot is a clue too (about 37, 12 and 2 given digits);
  Consecutive, white dots only, all shown (about 37, 18 and 4.5). Check
  flags a pair that should have had a dot. Needs sudoku-common 1.14.0.
