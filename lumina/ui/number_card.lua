-- lumina/ui/number_card.lua — Lumina
-- A number to choose: big, with a button at each side to make it smaller or bigger, and the usual ones under it. The card of
-- the two goals (Statistics > Goals).
--
--   NumberCard.show{ title = "Daily goal", value = 30, min = 1, max = 720, step = 5, usual = { 5, 10, ... },
--                    unit = function(n) return "minutes a day" end, note = function(n) return "3 h 30 min a week" end,
--                    anchor = rect, near = x, on_pick = function(n) end, on_other = function(n) end }
--
-- A usual number is chosen with one tap, which closes the card. − and + leave it open, and what they made is chosen when it
-- closes, however it does; so on_pick runs once, and only for another number than the one there was.
-- step      how much − and + change it, always to a multiple of it (from 22, by 5: 20 or 25)
-- unit      what is counted, under the number; note: what it comes to, at the right of the title
-- on_other  "Other…": the card closes and this asks for the number with a keyboard

local Blitbuffer    = require("ffi/blitbuffer")
local Device        = require("device")
local TextWidget    = require("ui/widget/textwidget")
local _             = require("lumina.i18n")
local LuminaWidgets = require("lumina.ui.widgets")
local OptionSheet   = require("lumina.ui.option_sheet")
local SmallCard     = require("lumina.ui.small_card")

local Screen = Device.screen
local ceil, floor, max, min = math.ceil, math.floor, math.max, math.min
local function U(n) return Screen:scaleBySize(n) end

local COLS, GAP, PAD = 4, 8, 18                                        -- dp, but the columns
local USUAL = { title = 48, number = 84, cell = 44, other = 50 }       -- dp: how high each part is,
local LEAST = { title = 38, number = 70, cell = 34, other = 40 }       -- and on a screen where that would not fit

local NumberCard = SmallCard:extend{ name = "lumina_number_card", framed = true }

function NumberCard:measure()
    self.first = self.value
    self.inside = min(U(330), Screen:getWidth() - 2 * U(8)) - 2 * U(2)
    self.lines_of = ceil(#self.usual / COLS)
    for _i, sizes in ipairs{ USUAL, LEAST } do
        self.sizes = sizes
        self.usual_y = U(sizes.title) + U(sizes.number)
        self.other_y = self.usual_y + self.lines_of * (U(sizes.cell) + U(GAP)) + U(6)
        self.tall = self.other_y + U(sizes.other) + 2 * U(2)
        if self.tall <= Screen:getHeight() - 2 * U(8) then break end
    end
    local w, a = self.inside + 2 * U(2), self.anchor
    -- (under the finger, but not wider to a side than what it belongs to)
    if a and self.near and a.w > w then self.near = max(a.x + w / 2, min(self.near, a.x + a.w - w / 2)) end
    return w, self.tall
end

function NumberCard:build()
    local pad, w, sizes = U(PAD), self.inside, self.sizes
    local function middle(widget, top, height) return top + (height - widget:getSize().h) / 2 end

    local title = TextWidget:new{ text = self.title, face = LuminaWidgets.titleFace(18), bold = true, max_width = w - 2 * pad }
    local used = self:put(title, pad, middle(title, U(4), U(sizes.title) - U(4))).w
    local note = self.note and self.note(self.value)
    if note and w - 2 * pad - used > U(70) then
        local t = TextWidget:new{ text = note, face = LuminaWidgets.face(14), max_width = w - 2 * pad - used - U(14) }
        self:put(t, w - pad - t:getSize().w, middle(t, U(4), U(sizes.title) - U(4)))
    end

    -- the number, between its two buttons
    local top, side = U(sizes.title), U(56)
    local number = TextWidget:new{ text = tostring(self.value), face = LuminaWidgets.titleFace(sizes == LEAST and 34 or 42), bold = true }
    local unit = TextWidget:new{ text = self.unit(self.value), face = LuminaWidgets.face(14), max_width = w - 2 * pad - 2 * side - 2 * U(8) }
    local n, u = number:getSize(), unit:getSize()
    local y = top + (U(sizes.number) - U(10) - n.h - u.h + U(8)) / 2
    self:put(number, (w - n.w) / 2, y)
    self:put(unit, (w - u.w) / 2, y + n.h - U(8))
    for _i, b in ipairs{ { "minus", pad, -1 }, { "plus", w - pad - side, 1 } } do
        local by = top + (U(sizes.number) - U(10) - side) / 2
        self:cell(b[2], by, side, side, "", 18, false, function() self:step_by(b[3]) end)
        self.hits[#self.hits].text = b[1]
        self:put(OptionSheet.iconWidget(b[1], U(26), Blitbuffer.COLOR_BLACK), b[2] + (side - U(26)) / 2, by + (side - U(26)) / 2)
    end

    -- the usual ones
    local cell_w, cell_h = (w - 2 * pad - (COLS - 1) * U(GAP)) / COLS, U(sizes.cell)
    for i, value in ipairs(self.usual) do
        self:cell(pad + (i - 1) % COLS * (cell_w + U(GAP)), self.usual_y + floor((i - 1) / COLS) * (cell_h + U(GAP)),
            cell_w, cell_h, tostring(value), 17, value == self.value, function()
                self.value = value
                self:onClose()
            end)
    end

    self:line(self.other_y)
    local other_h, icon = U(sizes.other), U(22)
    local label = TextWidget:new{ text = _("Other…"), face = LuminaWidgets.face(18) }
    self:put(OptionSheet.iconWidget("keyboard", icon, Blitbuffer.COLOR_BLACK), pad, self.other_y + (other_h - icon) / 2)
    self:put(label, pad + icon + U(16), middle(label, self.other_y, other_h))
    self:spot(0, self.other_y, w, other_h, "other", function()
        self.other = true
        self:onClose()
    end)
end

function NumberCard:step_by(way)
    local step = self.step or 1
    local n = way > 0 and (floor(self.value / step) + 1) * step or (ceil(self.value / step) - 1) * step
    n = max(self.min, min(self.max, n))
    if n == self.value then return end
    local before = self.value
    self.value = n
    -- The number and what it comes to; and the usual ones only when another of them is the one in black.
    local marked = false
    for _i, value in ipairs(self.usual) do marked = marked or value == n or value == before end
    local area = self.box:copy()
    area.h = self.border + (marked and self.other_y or self.usual_y - U(4))
    self:change(area)
end

function NumberCard:done()
    if self.other then return self.on_other(self.value) end
    if self.value ~= self.first then self.on_pick(self.value) end
end

function NumberCard.show(o) return NumberCard:open(o) end

return NumberCard
