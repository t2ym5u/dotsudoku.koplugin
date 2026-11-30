local _dir = debug.getinfo(1, "S").source:sub(2):match("(.*[/\\])") or "./"
local function lrequire(name)
    local key = _dir .. name
    if not package.loaded[key] then
        package.loaded[key] = assert(loadfile(_dir .. name .. ".lua"))()
    end
    return package.loaded[key]
end
local function lrequire_common(name)
    local key = _dir .. "common/" .. name
    if not package.loaded[key] then
        package.loaded[key] = assert(loadfile(_dir .. "common/" .. name .. ".lua"))()
    end
    return package.loaded[key]
end

local Device          = require("device")
local Menu            = require("ui/widget/menu")
local UIManager       = require("ui/uimanager")
local _               = require("i18n")
local T               = require("ffi/util").template

local KropkiBoardWidget = lrequire("board_widget")

local common          = lrequire_common("base_screen")
local BaseScreen      = common.BaseScreen
-- Three levels (see board.lua), not the family's four.
local DIFFICULTY_ORDER  = lrequire("board").LEVELS
local DIFFICULTY_LABELS = common.DIFFICULTY_LABELS
local generateWithProgress = common.generateWithProgress

local DeviceScreen = Device.screen

local GAME_RULES_EN = _([[
Dot Sudoku — Rules

(Also known as Kropki Sudoku.)

Classic Sudoku rules apply:
• Fill the 9×9 grid with 1–9; each row, column and 3×3 box contains each digit exactly once.

Dots between two side-by-side cells:
• a white dot: the two digits are consecutive (3 and 4, 8 and 7…);
• a black dot: one digit is double the other (2 and 4, 3 and 6, 4 and 8); between 1 and 2 the dot is white.

Where there is no dot, nothing is said, unless another rule is chosen (menu: Rule):
• Full dots: every dot is shown, so two side-by-side cells without a dot are neither consecutive nor a digit and its double;
• Consecutive: only white dots, all of them shown, so two side-by-side cells without a dot are not consecutive.

The dots are part of the puzzle: there are far fewer given digits than in a classic Sudoku, and the grid has a single solution only with them. It is always found by reasoning alone.]])

local GAME_RULES_FR = [[
Sudoku à points — Règles

(Aussi appelé Sudoku Kropki.)

Les règles du Sudoku classique s'appliquent :
• Remplissez la grille 9×9 avec les chiffres 1 à 9 ; chaque ligne, colonne et carré 3×3 contient chaque chiffre exactement une fois.

Points entre deux cases voisines :
• un point blanc : les deux chiffres se suivent (3 et 4, 8 et 7…) ;
• un point noir : l'un est le double de l'autre (2 et 4, 3 et 6, 4 et 8) ; entre 1 et 2, le point est blanc.

Là où il n'y a pas de point, rien n'est dit, sauf si une autre règle est choisie (menu : Règle) :
• Points complets : tous les points sont affichés, donc deux cases voisines sans point ne se suivent pas et ne sont pas l'une le double de l'autre ;
• Consécutifs : seulement des points blancs, tous affichés, donc deux cases voisines sans point ne se suivent pas.

Les points font partie de l'énigme : il y a bien moins de chiffres donnés que dans un Sudoku classique, et la grille n'a une seule solution qu'avec eux. Elle se trouve toujours par le raisonnement seul.
]]

local RULE_LABELS = {
    dots        = _("Dots"),
    full        = _("Full dots"),
    consecutive = _("Consecutive"),
}

local KropkiScreen = BaseScreen:extend{}

function KropkiScreen:buildLayout()
    local title_bar = self:buildTitleBar(_("Dot Sudoku"), function()
        return {
            { text = _("New game"),                  callback = function() self:onNewGame() end },
            { text = self:getDifficultyButtonText(), callback = function() self:openDifficultyMenu() end },
            { text = T(_("Rule: %1"), RULE_LABELS[self.board.rule]),
              callback = function() self:openRuleMenu() end },
            { text = self.board:isShowingSolution() and _("Hide solution") or _("Show solution"),
              callback = function() self:toggleSolution() end },
            self:makeRulesButtonConfig(GAME_RULES_EN, GAME_RULES_FR),
        }
    end)
    local controls = self:buildKeypadControls()
    self.board_widget = KropkiBoardWidget:new{
        board              = self.board,
        max_size           = self:getBoardMaxSize(title_bar, controls),
        onSelectionChanged = function() self:updateStatus() end,
    }
    self:placeBoard(title_bar, self.board_widget, controls)
    self:ensureShowButtonState()
    self:updateNoteButton()
    self:updateUndoButton()
    self:updateDigitButtons()
    self:updateDifficultyButton()
    self:updateStatus()
end

function KropkiScreen:getDifficultyButtonText()
    local label = DIFFICULTY_LABELS[self.board.difficulty] or self.board.difficulty
    return T(_("Difficulty: %1"), label)
end

-- Said on the status line when it is not plain dots: a missing dot means
-- something then.
function KropkiScreen:getStatusExtra()
    if self.board.rule == "dots" then return nil end
    return RULE_LABELS[self.board.rule]
end

-- A rule changes what the dots mean, so it takes a new grid, at the same
-- level.
function KropkiScreen:setRule(rule)
    self.board.rule = rule
    generateWithProgress(self.board, self.board.difficulty)
    self.board:resetHintsUsed()
    self.hint_cell = nil
    self.plugin:saveState()
    self.board_widget:refresh()
    self:ensureShowButtonState()
    self:updateUndoButton()
    self:updateDigitButtons()
    self:updateDifficultyButton()
    self:updateStatus(rule == "dots" and _("A missing dot says nothing.")
        or _("A missing dot is a clue too."))
end

function KropkiScreen:openRuleMenu()
    local menu
    local items = {}
    for _, rule in ipairs(lrequire("board").RULES) do
        items[#items + 1] = {
            text     = RULE_LABELS[rule],
            checked  = (rule == self.board.rule),
            callback = function()
                if menu then UIManager:close(menu) end
                if rule ~= self.board.rule then self:setRule(rule) end
                return true
            end,
        }
    end
    menu = Menu:new{
        title      = _("Rule"),
        item_table = items,
        width      = math.floor(DeviceScreen:getWidth() * 0.7),
        height     = math.floor(DeviceScreen:getHeight() * 0.9),
        disable_footer_padding = true,
        show_parent = self,
    }
    UIManager:show(menu)
end

function KropkiScreen:openDifficultyMenu()
    local menu
    local function selectDifficulty(level)
        if level ~= self.board.difficulty then
            generateWithProgress(self.board, level)
            self.plugin:saveState()
            self.board_widget:refresh()
            self:ensureShowButtonState()
            self:updateDigitButtons()
            self:updateStatus(T(_("Started a %1 game."), DIFFICULTY_LABELS[level] or level))
        else
            self:updateStatus()
        end
        self:updateDifficultyButton()
        if menu then UIManager:close(menu) end
        return true
    end
    local items = {}
    for _, level in ipairs(DIFFICULTY_ORDER) do
        items[#items + 1] = {
            text    = DIFFICULTY_LABELS[level] or level,
            checked = (level == self.board.difficulty),
            callback = function() return selectDifficulty(level) end,
        }
    end
    menu = Menu:new{
        title    = _("Select difficulty"),
        item_table = items,
        width    = math.floor(DeviceScreen:getWidth() * 0.7),
        height   = math.floor(DeviceScreen:getHeight() * 0.9),
        disable_footer_padding = true,
        show_parent = self,
    }
    UIManager:show(menu)
end

return KropkiScreen
