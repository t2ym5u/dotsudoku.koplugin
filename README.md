# dotsudoku.koplugin

A Dot Sudoku (Kropki Sudoku) plugin for [KOReader](https://github.com/koreader/koreader).

## Screenshot

![Screenshot](images/dotsudoku.png)

## Rules

Classic 9×9 Sudoku rules, and dots between side-by-side cells: a white dot
joins two consecutive digits, a black dot a digit and its double (between 1
and 2 the dot is white). Where there is no dot, nothing is said, unless
another rule is chosen (menu): under **Full dots** every dot is shown, so two
side-by-side cells without a dot are neither consecutive nor a digit and its
double; under **Consecutive** only white dots are used, all shown, so two
cells without a dot are not consecutive. The dots are
part of the puzzle: far fewer digits are given than in a classic Sudoku, and
the grid has a single solution only with them.

## Features

- **Three difficulty levels** — about 37, 17 and 3 given digits; every
  puzzle is solved by reasoning alone, the dots included (sudoku-common's
  logic solver reads them), never by guessing
- **Rule** menu — *Dots* (a missing dot says nothing), *Full dots* (every
  dot shown, so a missing dot is a clue too: the full Kropki rule, about
  37, 12 and 2 given digits) or *Consecutive* (white dots only, all shown:
  about 37, 18 and 4.5 given digits); always solved by reasoning alone
- **Hint** — names the row, column or box that is about to give, then the
  technique, then fills the cell
- **Check** flags two digits that break their dot
- **Notes**, **Undo**, **Show solution**, **auto-save**

## Installation

1. Download `dotsudoku.koplugin.zip` from the [latest release](../../releases/latest).
2. Extract it into KOReader's `plugins/` directory.
3. Restart KOReader.
4. Open the menu → **Tools** → **Games** → **Sudoku** → **Dot Sudoku**.
