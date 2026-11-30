local DIR = debug.getinfo(1, "S").source:sub(2):match("(.*[/\\])") or "./"

package.preload["gettext"] = function()
    return setmetatable({}, { __call = function(_, s) return s end })
end
package.path = DIR .. "common/?.lua;" .. DIR .. "?.lua;" .. package.path

describe("Kropki sudoku", function()
    local Mod, Board, LS

    setup(function()
        Mod = assert(loadfile(DIR .. "board.lua"))()
        Board = Mod.KropkiBoard
        LS = require("logic_solver")
    end)

    local function newBoard(level, seed, rule)
        math.randomseed(seed)
        local b = Board:new()
        b.rule = rule or "dots"
        b:generate(level, math.random)
        return b
    end

    it("every qualifying pair has its dot, and every dot is true", function()
        local b = newBoard("medium", 1)
        for r = 1, 9 do
            for c = 1, 9 do
                for _, dir in ipairs({ "right", "down" }) do
                    local r2, c2 = r + (dir == "down" and 1 or 0), c + (dir == "right" and 1 or 0)
                    if r2 <= 9 and c2 <= 9 then
                        local a, z = b.solution[r][c], b.solution[r2][c2]
                        local want = (math.abs(a - z) == 1) and "w"
                            or (a == 2 * z or z == 2 * a) and "b" or nil
                        assert.are.equal(want, b:getDot(r, c, dir))
                    else
                        assert.is_nil(b:getDot(r, c, dir))
                    end
                end
            end
        end
    end)

    it("the puzzle needs the dots: deducible with them, not without", function()
        for seed = 1, 4 do
            local b = newBoard("hard", seed)
            assert.is_true(LS.solve(b.puzzle, 9, 3, 3, nil, { cons = b:getConstraints() }).solved)
            assert.is_false(LS.solve(b.puzzle, 9, 3, 3, nil, {}).solved)
        end
    end)

    it("hints reason with the dots and fill the whole grid", function()
        local b = newBoard("expert", 2)
        local guard = 0
        while guard < 81 do
            local step = LS.nextPlacement(b:getWorkingGrid(), 9, 3, 3, nil, { cons = b:getConstraints() })
            if not step then break end
            local p = step.placements[1]
            assert.are.equal(b.solution[p.r][p.c], p.digit)
            b.user[p.r][p.c] = p.digit
            guard = guard + 1
        end
        assert.are.equal(0, b:getRemainingCells())
    end)

    it("flags two digits that break their dot", function()
        local b = newBoard("easy", 3)
        for r = 1, 9 do
            for c = 1, 8 do
                if b:getDot(r, c, "right") == "b" and b.puzzle[r][c] == 0 and b.puzzle[r][c + 1] == 0 then
                    b.user[r][c], b.user[r][c + 1] = 5, 6
                    b:recalcConflicts()
                    assert.is_true(b:isConflict(r, c))
                    assert.is_true(b:isConflict(r, c + 1))
                    return
                end
            end
        end
    end)

    it("round-trips the dots; refuses a save without them", function()
        local b = newBoard("easy", 4)
        local b2 = Board:new()
        assert.is_true(b2:load(b:serialize()))
        assert.are.equal(b.dots, b2.dots)
        local data = b:serialize()
        data.dots = "w"
        assert.is_false(Board:new():load(data))
    end)

    describe("rules where a missing dot is a clue", function()
        it("turns every side-by-side pair without a dot into a pair of the rule", function()
            for rule, rel in pairs({ full = "none", consecutive = "nonconsec" }) do
                local b = newBoard("easy", 5, rule)
                local dotted = 0
                for _, p in ipairs(b:getConstraints().pairs) do
                    if p.rel ~= rel then dotted = dotted + 1 end
                end
                assert.are.equal(144, #b:getConstraints().pairs)    -- 2 * 9 * 8 pairs
                b.rule = "dots"
                assert.are.equal(dotted, #b:getConstraints().pairs)
            end
        end)

        it("consecutive shows white dots only, on every consecutive pair", function()
            local b = newBoard("medium", 8, "consecutive")
            for r = 1, 9 do
                for c = 1, 9 do
                    for _, dir in ipairs({ "right", "down" }) do
                        local r2, c2 = r + (dir == "down" and 1 or 0), c + (dir == "right" and 1 or 0)
                        if r2 <= 9 and c2 <= 9 then
                            local want = math.abs(b.solution[r][c] - b.solution[r2][c2]) == 1 and "w" or nil
                            assert.are.equal(want, b:getDot(r, c, dir))
                        end
                    end
                end
            end
        end)

        it("needs the missing-dot rule: deducible with it, not without", function()
            for _, rule in ipairs({ "full", "consecutive" }) do
                for seed = 1, 2 do
                    local b = newBoard("hard", seed, rule)
                    assert.is_true(LS.solve(b.puzzle, 9, 3, 3, nil, { cons = b:getConstraints() }).solved)
                    b.rule = "dots"
                    assert.is_false(LS.solve(b.puzzle, 9, 3, 3, nil, { cons = b:getConstraints() }).solved)
                end
            end
        end)

        it("flags two side-by-side digits that should have had a dot", function()
            for rule, digits in pairs({ full = { 4, 8 }, consecutive = { 4, 5 } }) do
                local b = newBoard("easy", 6, rule)
                local found = false
                for r = 1, 9 do
                    for c = 1, 8 do
                        if not found and not b:getDot(r, c, "right") and b.puzzle[r][c] == 0 and b.puzzle[r][c + 1] == 0 then
                            b.user[r][c], b.user[r][c + 1] = digits[1], digits[2]
                            b:recalcConflicts()
                            assert.is_true(b:isConflict(r, c), rule)
                            assert.is_true(b:isConflict(r, c + 1), rule)
                            found = true
                        end
                    end
                end
                assert.is_true(found, rule)
            end
        end)

        it("round-trips the rule; a save without one loads as plain dots", function()
            local b = newBoard("easy", 7, "consecutive")
            local b2 = Board:new()
            assert.is_true(b2:load(b:serialize()))
            assert.are.equal("consecutive", b2.rule)
            local data = newBoard("easy", 7):serialize()
            data.rule = nil
            local b3 = Board:new()
            assert.is_true(b3:load(data))
            assert.are.equal("dots", b3.rule)
        end)
    end)
end)
