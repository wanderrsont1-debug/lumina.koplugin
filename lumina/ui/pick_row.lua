-- lumina/ui/pick_row.lua — Lumina
-- A row of Settings with its few choices in it, so that none of them needs a page of its own: a tap on one chooses it.
--
--   ◫  Chart of the week          ( Bars | Line )      one of them: the chosen one is black
--   ◫  Show on the cover     (%) (Pages) (Volume)      `several`: each one is a switch, black when it is on
--
-- When they do not fit beside the name they go under it, and the row is taller.
--
--   PickRow.height(item, w, usual)     how tall it is, in a page w wide whose rows are `usual`
--   PickRow.build(item, w, h, icon)    (the same w) -> the widget, and where each choice is ({ option, x, y, w, h }, the ones that can be tapped)
--
-- item: { text, options = { { id, name, off = true (grey, cannot be tapped) } }, get = function() the id, or, with several, get(id)
--         whether it is on, several, disabled, why = a small line under the name }

local Blitbuffer      = require("ffi/blitbuffer")
local Device          = require("device")
local Geom            = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan  = require("ui/widget/horizontalspan")
local LeftContainer   = require("ui/widget/container/leftcontainer")
local OverlapGroup    = require("ui/widget/overlapgroup")
local TextWidget      = require("ui/widget/textwidget")
local VerticalGroup   = require("ui/widget/verticalgroup")
local Widget          = require("ui/widget/widget")
local LuminaWidgets   = require("lumina.ui.widgets")

local Screen = Device.screen
local BLACK, WHITE, GREY = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE, Blitbuffer.COLOR_DARK_GRAY
local floor, max = math.floor, math.max
local function U(n) return Screen:scaleBySize(n) end

local ICON, ICON_GAP = 26, 18               -- dp, as in the other rows
local TALL, SIDE, GAP = 36, 13, 8           -- dp: a choice, the sides of its name, and between two switches
local NAME_GAP = 16                         -- dp: from the name of the row to the first choice
local NAME_ROW, BELOW = 50, 92              -- dp: with the choices under it, the line of the name and all of it
local LETTERS = { 15, 14, 13, 12 }

local PickRow = {}

local function wide(text, face, bold)
    local t = TextWidget:new{ text = text, face = face, bold = bold }
    local w = t:getSize().w
    t:free()
    return w
end

-- How wide each choice is and all of them, in the letters of that size.
local function widths(item, size)
    local each, total = {}, item.several and (#item.options - 1) * U(GAP) or 0
    for i, o in ipairs(item.options) do
        each[i] = wide(o[2], LuminaWidgets.face(size), true) + 2 * U(SIDE)
        total = total + each[i]
    end
    return each, total
end

-- Whether they are under the name, the size of their letters, and their widths.
local function measure(item, w)
    local lead = U(ICON) + U(ICON_GAP)
    local each, total = widths(item, LETTERS[1])
    local name = wide(item.text, LuminaWidgets.face(18))
    if item.why then name = max(name, wide(item.why, LuminaWidgets.secondaryFace(14))) end
    if lead + name + U(NAME_GAP) + total <= w then return false, LETTERS[1], each, total end
    for i, size in ipairs(LETTERS) do
        if i > 1 then each, total = widths(item, size) end
        if total <= w - lead or i == #LETTERS then return true, size, each, total end
    end
end

function PickRow.height(item, w, usual) return measure(item, w) and U(BELOW) or usual end

local Choices = Widget:extend{ item = nil, each = nil, size = nil, w = 0, h = 0 }

function Choices:getSize() return Geom:new{ w = self.w, h = self.h } end

function Choices:paintTo(bb, x, y)
    local item, r, line = self.item, floor(self.h / 2), max(2, U(1.5))
    local now = not item.several and item.get()
    if not item.several then bb:paintBorder(x, y, self.w, self.h, line, item.disabled and Blitbuffer.COLOR_GRAY or GREY, r) end
    for i, o in ipairs(item.options) do
        local w, off = self.each[i], item.disabled or o.off
        local on = now == o[1]
        if item.several then
            on = item.get(o[1])
            if not on then bb:paintBorder(x, y, w, self.h, line, off and Blitbuffer.COLOR_GRAY or GREY, r) end
        end
        local ground = on and (off and GREY or BLACK) or WHITE
        if on then bb:paintRoundedRect(x, y, w, self.h, ground, r) end
        local t = TextWidget:new{
            text = o[2], face = LuminaWidgets.face(self.size), bold = on, fgcolor = on and WHITE or off and GREY or BLACK, bgcolor = ground,
        }
        local size = t:getSize()
        t:paintTo(bb, x + floor((w - size.w) / 2), y + floor((self.h - size.h) / 2))
        t:free()
        x = x + w + (item.several and U(GAP) or 0)
    end
end

function PickRow.build(item, w, h, icon)
    local below, size, each, total = measure(item, w)
    local lead, tall = U(ICON) + U(ICON_GAP), U(TALL)
    local color = item.disabled and GREY or BLACK
    local choices = Choices:new{ item = item, each = each, size = size, w = total, h = tall }
    local left = below and lead or w - total
    local top = below and U(NAME_ROW) - U(2) or floor((h - tall) / 2)
    choices.overlap_offset = { left, top }
    local text_w = below and w - lead or w - lead - total - U(NAME_GAP)
    local name = TextWidget:new{ text = item.text, face = LuminaWidgets.face(18), fgcolor = color, max_width = text_w }
    if item.why then
        name = VerticalGroup:new{ align = "left", name, TextWidget:new{
            text = item.why, face = LuminaWidgets.secondaryFace(14), fgcolor = LuminaWidgets.subtitleColor(), max_width = text_w,
        } }
    end
    local row = OverlapGroup:new{
        dimen = Geom:new{ w = w, h = h },
        LeftContainer:new{ dimen = Geom:new{ w = w, h = below and U(NAME_ROW) or h }, HorizontalGroup:new{
            icon or HorizontalSpan:new{ width = U(ICON) }, HorizontalSpan:new{ width = U(ICON_GAP) }, name,
        } },
        choices,
    }
    -- (a finger has all the height of the row)
    local zones, x, y = {}, left, below and top - U(6) or 0
    for i, o in ipairs(item.options) do
        if not (item.disabled or o.off) then zones[#zones + 1] = { option = o, x = x, y = y, w = each[i], h = h - y } end
        x = x + each[i] + (item.several and U(GAP) or 0)
    end
    return LuminaWidgets.fixed(w, h, row), zones
end

return PickRow
