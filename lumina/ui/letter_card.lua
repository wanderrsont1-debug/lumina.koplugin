-- lumina/ui/letter_card.lua — Lumina
-- The letters the names of a list start with, to go straight to one: the card of the "ABC" button of the Library. It has only
-- the letters there are, so every square goes somewhere. The ones in black are on the page that is open.
--
--   LetterCard.show{ letters = { "A", "B", ... }, here = { A = true }, anchor = rect, on_pick = function(letter) end }

local Device    = require("device")
local SmallCard = require("lumina.ui.small_card")

local Screen = Device.screen
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
local function U(n) return Screen:scaleBySize(n) end

local COLS, SIDE, LEAST, GAP, PAD = 7, 46, 32, 3, 10       -- dp, but the columns

local LetterCard = SmallCard:extend{ name = "lumina_letter_card", letters = nil, here = nil, on_pick = nil }

-- As square as it can be, with no line that is left with one letter: 26 are 4 lines of 7, 12 are 2 of 6. An alphabet with
-- hundreds of signs gets more columns, then smaller squares; and in the end one of every few letters.
function LetterCard:measure()
    local W, H = Screen:getWidth() - 2 * U(8), Screen:getHeight() - 2 * U(8)
    local rim = 2 * (U(2) + U(PAD))
    local list, side, gap = self.letters, U(SIDE), U(GAP)
    local function most(room) return max(1, floor((room - rim + gap) / (side + gap))) end
    local cols = min(COLS, most(W))
    while ceil(#list / cols) > most(H) do
        if cols < most(W) then
            cols = cols + 1
        elseif side > U(LEAST) then
            side = max(U(LEAST), side - U(4))
        else
            local step, few = ceil(#list / (cols * most(H))), {}
            for i = 1, #list, step do few[#few + 1] = list[i] end
            list = few
        end
    end
    local rows = max(1, ceil(#list / cols))
    self.shown, self.cols, self.side, self.gap = list, max(1, ceil(#list / rows)), side, gap
    return self.cols * (side + gap) - gap + rim, rows * (side + gap) - gap + rim
end

function LetterCard:build()
    local pad, step = U(PAD), self.side + self.gap
    for i, letter in ipairs(self.shown) do
        self:cell(pad + (i - 1) % self.cols * step, pad + floor((i - 1) / self.cols) * step, self.side, self.side,
            letter, 21, self.here and self.here[letter], function()
                self:onClose()
                self.on_pick(letter)
            end)
    end
end

function LetterCard.show(o) return LetterCard:open(o) end

return LetterCard
