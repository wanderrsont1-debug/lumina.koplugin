-- lumina/ui/tab_pill.lua — Lumina
-- The tabs along the top of Home's shelf and of the Library, the same in both: grey names, and the one in use in white on a
-- black pill, with a thin ring around it and a little larger.
--
--   TabPill.fit(labels, room, most, least)   the size of the names and the space between two of them, for all of them in one
--                                            row `room` wide; nil when they do not fit. It is worked out for the name that
--                                            grows the most, so opening another tab moves neither the size nor the row
--   TabPill:new{ text, selected, size, height, pad_l, pad_r }
--                                            one tab, `height` tall: the pill has all of it, and its ring goes RING dp over
--                                            and under it. pad_l and pad_r are half the space to the next one, so the finger
--                                            has that too. Its `width` is there as soon as it is made

local Blitbuffer    = require("ffi/blitbuffer")
local Device        = require("device")
local Geom          = require("ui/geometry")
local TextWidget    = require("ui/widget/textwidget")
local Widget        = require("ui/widget/widget")
local LuminaFonts   = require("lumina.data.fonts")
local LuminaWidgets = require("lumina.ui.widgets")
local Smooth        = require("lumina.ui.smooth")

local Screen = Device.screen
local BLACK, WHITE, QUIET = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE, Blitbuffer.Color8(0x55)
local floor, max, min = math.floor, math.max, math.min
local function U(n) return Screen:scaleBySize(n) end

local LARGEST, SMALLEST = 16, 13      -- of the names

local TabPill = Widget:extend{ text = "", selected = false, size = LARGEST, height = 0, pad_l = 0, pad_r = 0 }
TabPill.SMALLEST = SMALLEST

-- The ring is a white line and a black one, as wide as each other.
local function ring() return max(1, U(1.5)) end

-- The name of the tab in use, and the room at each side of it, inside the pill.
local function chosenSize(size) return size + (size > 14 and 2 or 1) end
local function inside(size) return U(size > 14 and 10 or 7) end

local function label(text, size, selected)
    return TextWidget:new{
        text = text, face = LuminaWidgets.face(selected and chosenSize(size) or size), bold = selected,
        fgcolor = selected and WHITE or QUIET, bgcolor = selected and BLACK or nil,
    }
end

-- (measured once for each name, size and font)
local widths = {}
local function textWidth(text, size, selected)
    local key = table.concat({ LuminaFonts.signature(), size, tostring(selected), U(100), text }, "|")
    if not widths[key] then
        local t = label(text, size, selected)
        widths[key] = t:getSize().w
        t:free()
    end
    return widths[key]
end

function TabPill.fit(labels, room, most, least)
    for size = LARGEST, SMALLEST, -1 do
        local sum, grown = 0, 0
        for _i, text in ipairs(labels) do
            local w = textWidth(text, size, false)
            sum, grown = sum + w, max(grown, textWidth(text, size, true) - w)
        end
        local space = most
        local left = room - sum - grown - 2 * (inside(size) + 2 * ring())
        if #labels > 1 then space = min(most, floor(left / (#labels - 1))) end
        if left >= 0 and space >= (size == SMALLEST and least or U(11)) then return size, space end
    end
end

function TabPill:init()
    self.label = label(self.text, self.size, self.selected)
    self.air = self.selected and inside(self.size) + 2 * ring() or 0
    local w = self.label:getSize().w + 2 * self.air
    self.width = self.pad_l + w + self.pad_r
    if not self.selected then return end
    local line = ring()
    self.pill = Smooth.picture(w, self.height + 4 * line, function(ink)
        for i, grey in ipairs({ 0x00, 0xFF, 0x00 }) do      -- the ring, the white in it, and the pill
            local d = (i - 1) * line
            ink:rect(d, d, ink.w - 2 * d, ink.h - 2 * d, grey, ink.h / 2 - d)
        end
    end, 0xFF)
end

function TabPill:getSize() return Geom:new{ w = self.width, h = self.height } end

function TabPill:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self.width, h = self.height }
    if self.pill then self.pill:paintTo(bb, x + self.pad_l, y - 2 * ring()) end
    self.label:paintTo(bb, x + self.pad_l + self.air, y + floor((self.height - self.label:getSize().h) / 2))
end

function TabPill:free()
    self.label:free()
    if self.pill then self.pill:free() end
end

return TabPill
