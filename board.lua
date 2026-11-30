local _dir = debug.getinfo(1, "S").source:sub(2):match("(.*[/\\])") or "./"
local function lrequire_common(name)
    local key = _dir .. "common/" .. name
    if not package.loaded[key] then
        package.loaded[key] = assert(loadfile(_dir .. "common/" .. name .. ".lua"))()
    end
    return package.loaded[key]
end

local grid_utils       = lrequire_common("sudoku_grid_utils")
local puzzle_generator = lrequire_common("puzzle_generator")
local BaseBoard        = lrequire_common("base_board")

local emptyGrid        = grid_utils.emptyGrid
local emptyNotes       = grid_utils.emptyNotes
local emptyMarkerGrid  = grid_utils.emptyMarkerGrid
local copyGrid         = grid_utils.copyGrid
local copyNotes        = grid_utils.copyNotes

local generateSolvedBoard = puzzle_generator.generateSolvedBoard
local createPuzzle        = puzzle_generator.createPuzzle

local DEFAULT_DIFFICULTY = "medium"
local N = 9

-- Kropki sudoku: classic 9x9 rules, and dots between side-by-side cells:
-- a white dot joins two consecutive digits, a black dot a digit and its
-- double (1 and 2 always get white). Where there is no dot, nothing is said
-- -- except under the other two rules (field `rule`, chosen from the menu
-- and kept with the grid):
--   "dots"        white and black dots; a missing dot says nothing;
--   "full"        the same dots, all shown: a missing dot says the two
--                 digits are neither consecutive nor a digit and its double
--                 (relation "none" for the solver);
--   "consecutive" white dots only, all shown: a missing dot says the two
--                 digits are not consecutive (relation "nonconsec").
-- The dots are read off the solution -- every pair that qualifies gets one --
-- and given to the generator as cell constraints (logic_solver.lua, "Cell
-- constraints"), so it digs out the clues the dots make unnecessary: the
-- puzzle needs them, and has a single solution only with them.

-- Three levels, each dug with one of sudoku-common's: with every dot shown,
-- the dot rule and the singles finish a grid until about 19 clues are left,
-- and Medium's floor (one step past the singles) was then reached about as
-- deep as Hard's (measured 2026-11-30: 18.8 against 17.2 clues on average).
-- So Easy is dug as Easy (about 37 clues), Medium as Hard (about 17, needs
-- locked candidates or more) and Hard as Expert (about 3). In full-dots mode
-- the same mapping keeps them apart: about 37, 11.5 and 1.9 clues (8 seeds,
-- measured 2026-11-30); Easy stays at its dig ratio.
-- Consecutive (white dots only, all shown): about 37, 18 and 4.5 clues
-- (8 seeds, measured 2026-11-30); its Hard is the slowest grid of the game,
-- 0.26 s at worst under LuaJIT on the Mac (some 6 s on a Kobo, behind the
-- progress bar).
local LEVELS    = { "easy", "medium", "hard" }
local RULES     = { "dots", "full", "consecutive" }
local NO_DOT    = { full = "none", consecutive = "nonconsec" }
local GEN_LEVEL = { easy = "easy", medium = "hard", hard = "expert", expert = "expert" }

-- Dots as a string of 2 * 81 characters: for each cell, row by row, the dot
-- to its right then the dot below it: "w" white, "b" black, "." none.
local function emptyDots()
    return string.rep(".", 2 * N * N)
end

local function dotsFrom(solution, rule)
    local out = {}
    for r = 1, N do
        for c = 1, N do
            for k, d in ipairs({ { 0, 1 }, { 1, 0 } }) do
                local r2, c2 = r + d[1], c + d[2]
                local ch = "."
                if r2 <= N and c2 <= N then
                    local a, b = solution[r][c], solution[r2][c2]
                    if a - b == 1 or b - a == 1 then ch = "w"
                    elseif rule ~= "consecutive" and (a == 2 * b or b == 2 * a) then ch = "b" end
                end
                out[((r - 1) * N + c - 1) * 2 + k] = ch
            end
        end
    end
    return table.concat(out)
end

local function validDots(s)
    return type(s) == "string" and #s == 2 * N * N and not s:find("[^wb%.]")
end

local KropkiBoard = setmetatable({}, { __index = BaseBoard })
KropkiBoard.__index = KropkiBoard

function KropkiBoard:new()
    local board = {
        n               = N,
        box_rows        = 3,
        box_cols        = 3,
        grid_id         = "9x9",
        dots            = emptyDots(),
        rule            = "dots",
        puzzle          = emptyGrid(N),
        solution        = emptyGrid(N),
        user            = emptyGrid(N),
        conflicts       = emptyGrid(N),
        notes           = emptyNotes(N),
        wrong_marks     = emptyMarkerGrid(N),
        selected        = { row = 1, col = 1 },
        difficulty      = DEFAULT_DIFFICULTY,
        reveal_solution = false,
        undo_stack      = {},
    }
    setmetatable(board, self)
    board:recalcConflicts()
    return board
end

-- The dot to the right of (row, col) (dir "right") or below it ("down"):
-- "w", "b" or nil.
function KropkiBoard:getDot(row, col, dir)
    local k = ((row - 1) * N + col - 1) * 2 + (dir == "down" and 2 or 1)
    local ch = self.dots:sub(k, k)
    if ch == "." then return nil end
    return ch
end

-- The dots as logic_solver cell constraints (cached per dots string and
-- rule). Under "full" and "consecutive", a pair without a dot gets the
-- rule's NO_DOT relation.
function KropkiBoard:getConstraints()
    local key = self.dots .. self.rule
    if self._cons_key ~= key then
        local none = NO_DOT[self.rule]
        local pairs_list = {}
        for r = 1, N do
            for c = 1, N do
                local a = (r - 1) * N + c
                local right, down = self:getDot(r, c, "right"), self:getDot(r, c, "down")
                local rel_r = right and (right == "w" and "white" or "black") or (c < N and none)
                local rel_d = down and (down == "w" and "white" or "black") or (r < N and none)
                if rel_r then pairs_list[#pairs_list + 1] = { a = a, b = a + 1, rel = rel_r } end
                if rel_d then pairs_list[#pairs_list + 1] = { a = a, b = a + N, rel = rel_d } end
            end
        end
        self._cons, self._cons_key = { pairs = pairs_list }, key
    end
    return self._cons
end

-- Classic conflicts, plus two filled cells whose dot they break (under
-- "full" and "consecutive", also two side-by-side cells without a dot that
-- should have one).
function KropkiBoard:recalcConflicts()
    BaseBoard.recalcConflicts(self)
    for r = 1, N do
        for c = 1, N do
            local a = self:getWorkingValue(r, c)
            for _, dir in ipairs({ "right", "down" }) do
                local dot = self:getDot(r, c, dir)
                local r2, c2 = r + (dir == "down" and 1 or 0), c + (dir == "right" and 1 or 0)
                if (dot or NO_DOT[self.rule]) and a ~= 0 and r2 <= N and c2 <= N then
                    local b = self:getWorkingValue(r2, c2)
                    if b ~= 0 then
                        local consec = (a - b == 1 or b - a == 1)
                        local double = (a == 2 * b or b == 2 * a)
                        local ok
                        if dot == "w" then ok = consec
                        elseif dot == "b" then ok = double
                        elseif self.rule == "consecutive" then ok = not consec
                        else ok = not (consec or double) end
                        if not ok then
                            self.conflicts[r][c] = true
                            self.conflicts[r2][c2] = true
                        end
                    end
                end
            end
        end
    end
end

function KropkiBoard:serialize()
    return {
        n               = N,
        box_rows        = self.box_rows,
        box_cols        = self.box_cols,
        grid_id         = self.grid_id,
        dots            = self.dots,
        rule            = self.rule,
        puzzle          = copyGrid(self.puzzle, N),
        solution        = copyGrid(self.solution, N),
        user            = copyGrid(self.user, N),
        notes           = copyNotes(self.notes, N),
        wrong_marks     = copyGrid(self.wrong_marks, N),
        selected        = { row = self.selected.row, col = self.selected.col },
        difficulty      = self.difficulty,
        reveal_solution = self.reveal_solution,
    }
end

function KropkiBoard:load(state)
    if not state or not state.puzzle or not state.solution or not state.user then
        return false
    end
    if not validDots(state.dots) then return false end
    self.n        = N
    self.box_rows = 3
    self.box_cols = 3
    self.grid_id  = "9x9"
    self.dots     = state.dots
    self.rule     = NO_DOT[state.rule] and state.rule or "dots"
    self.puzzle      = copyGrid(state.puzzle, N)
    self.solution    = copyGrid(state.solution, N)
    self.user        = copyGrid(state.user, N)
    self.notes       = copyNotes(state.notes, N)
    self.wrong_marks = state.wrong_marks and copyGrid(state.wrong_marks, N) or emptyMarkerGrid(N)
    self.conflicts   = emptyGrid(N)
    self.difficulty  = state.difficulty or DEFAULT_DIFFICULTY
    self.undo_stack  = {}
    if state.selected then
        self.selected = {
            row = math.max(1, math.min(N, state.selected.row or 1)),
            col = math.max(1, math.min(N, state.selected.col or 1)),
        }
    else
        self.selected = { row = 1, col = 1 }
    end
    self.reveal_solution = state.reveal_solution or false
    self:recalcConflicts()
    return true
end

function KropkiBoard:generate(difficulty, randInt, on_progress)
    randInt = randInt or math.random
    self.difficulty = difficulty or self.difficulty or DEFAULT_DIFFICULTY
    local solution = generateSolvedBoard(N, 3, 3, nil, randInt)
    self.dots = dotsFrom(solution, self.rule)
    local puzzle = createPuzzle(solution, GEN_LEVEL[self.difficulty] or "hard", N, 3, 3, nil, randInt,
                                on_progress, self:getConstraints())
    self.puzzle          = puzzle
    self.solution        = solution
    self.user            = emptyGrid(N)
    self.notes           = emptyNotes(N)
    self.wrong_marks     = emptyMarkerGrid(N)
    self.selected        = { row = 1, col = 1 }
    self.reveal_solution = false
    self.undo_stack      = {}
    self:recalcConflicts()
end

function KropkiBoard:isGiven(row, col)
    return self.puzzle[row][col] ~= 0
end

function KropkiBoard:getWorkingValue(row, col)
    local given = self.puzzle[row][col]
    if given ~= 0 then return given end
    return self.user[row][col]
end

function KropkiBoard:getDisplayValue(row, col)
    if self.reveal_solution then
        return self.solution[row][col], self:isGiven(row, col)
    end
    if self:isGiven(row, col) then
        return self.puzzle[row][col], true
    end
    local value = self.user[row][col]
    if value == 0 then return nil end
    return value, false
end

function KropkiBoard:clearUndoHistory()
    self.undo_stack = {}
end

function KropkiBoard:isConflict(row, col)
    return self.conflicts[row][col]
end

return {
    KropkiBoard       = KropkiBoard,
    DEFAULT_DIFFICULTY = DEFAULT_DIFFICULTY,
    LEVELS             = LEVELS,
    GEN_LEVEL          = GEN_LEVEL,
    RULES              = RULES,
}
