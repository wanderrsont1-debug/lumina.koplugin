-- lumina/ui/cover_labels.lua — Lumina
-- The small labels inside a cover of the grids, on Home and in the Library. Each one has its switch in Settings > Books and covers:
--
--   volume      "Vol. 2", white, in the top left corner
--   favorite    a white ribbon that hangs from the top, at the left or right after the volume
--   percent     "62%", white on black, in the top right corner
--   pages       "336 p.", white on black as the percentage, in the bottom left corner, or right over the title
--   title       the title of the book, on a strip at the foot (cover_title.lua)
--
-- On a cover with no room for all of them, "Vol. 2" becomes "2"; the ribbon goes next.
--
--   CoverLabels.wrap(cover, o)   the cover with its labels, or the same cover when it has none. It goes inside Rounded.wrap, which
--                                cuts the corners of the two together. o: { volume = 2, favorite = true, percent = "62%",
--                                pages = 336, title = "Dune" }, each of them nil or false when it is not there
--   CoverLabels.shown(name)      whether that switch is on
--   CoverLabels.number(n)        a number, white in a black circle with nothing around it: a Blitbuffer (see filter_badge.lua)

local Blitbuffer    = require("ffi/blitbuffer")
local Device        = require("device")
local TextWidget    = require("ui/widget/textwidget")
local Widget        = require("ui/widget/widget")
local _             = require("lumina.i18n")
local LuminaPrefs   = require("lumina.data.prefs")
local LuminaWidgets = require("lumina.ui.widgets")
local CoverTitle    = require("lumina.ui.cover_title")
local Pictures      = require("lumina.ui.pictures")
local Rounded       = require("lumina.ui.rounded")

local Screen = Device.screen
local BLACK, WHITE = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE
local floor, max, min, sqrt = math.floor, math.max, math.min, math.sqrt
local function U(n) return Screen:scaleBySize(n) end

-- dp
local TEXT = 12                                 -- the size of the letters, the same in all of them
local TAB_H, TAB_PAD, TAB_R = 16, 6, 7          -- the ones in the corners
local RIBBON_W, RIBBON_H, RIBBON_NOTCH = 13, 26, 5
local RIBBON_IN, GAP = 6, 4                     -- from the edge to a ribbon that is alone, and between two labels
local NUMBER = 16                               -- the circle of a number, inside its white line

local CoverLabels = {}

function CoverLabels.shown(name) return LuminaPrefs.get("cover_" .. name) ~= false end

local function edge() return max(1, floor(U(12) / 10)) end

-- ── The shapes ──
-- A picture with `text` in a shape and nothing (transparent) around it. far(x, y): how far a point is inside the edge of the
-- shape, which has a line of the grey `rim`; the rest of it is `fill`. left: where the text starts; down: how much lower it is.
local function shape(w, h, far, line, rim, fill, text, left, down)
    local flat = Blitbuffer.new(w, h, Blitbuffer.TYPE_BB8)
    flat:paintRect(0, 0, w, h, Blitbuffer.Color8(fill))
    if text then
        -- (what goes in the middle are the numbers, not the line of text, which has room for accents over them)
        text:paintTo(flat, left, floor((h - line + 0.72 * text.face.size) / 2 - text:getBaseline() + 0.5) + (down or 0))
        text:free()
    end
    local pic = Blitbuffer.new(w, h, Blitbuffer.TYPE_BB8A)
    for y = 0, h - 1 do
        for x = 0, w - 1 do
            local d = far(x + 0.5, y + 0.5)
            local all, inner = max(0, min(1, d + 0.5)), max(0, min(1, d - line + 0.5))
            local grey = rim + (flat:getPixel(x, y):getColor8().a - rim) * inner
            pic:setPixel(x, y, Blitbuffer.Color8A(floor(grey + 0.5), floor(all * 255 + 0.5)))
        end
    end
    flat:free()
    return pic
end

-- How far a point is inside a corner of that radius, from how far it is from its two sides.
local function inCorner(dx, dy, r)
    if dx >= r or dy >= r then return min(dx, dy) end
    return r - sqrt((r - dx) * (r - dx) + (r - dy) * (r - dy))
end

local function label(text, dark)
    return TextWidget:new{ text = text, face = LuminaWidgets.face(TEXT), bold = true,
        fgcolor = dark and WHITE or BLACK, bgcolor = dark and BLACK or WHITE }
end

-- How far from the side of the cover something at its top is clear of its round corner: `least`, or more when it is very round.
local function clear(round, least)
    local from = U(4)      -- (where the letters start)
    if round <= from then return least end
    return max(least, floor(round - sqrt(round * round - (round - from) * (round - from)) + 0.5) + U(1))
end

-- One of the corners of the cover: white at the top left, black at the top right or, low, at the bottom left. round: the radius of the
-- corners of the cover. It has a line only at its two sides that are over the picture; a white one on a cover with no outline (bare)
-- has it at the four of them, or it would be a hole in the cover.
local function tab(text, dark, round, bare, low)
    bare = bare and not dark
    local at_right = dark and not low
    local pad, outer = U(TAB_PAD), clear(round, U(TAB_PAD))
    return Pictures.get(table.concat({ "tab", low and "low" or dark and "dark" or "light", U(100), outer, bare and round or "", text }, " "), nil, function()
        local t, line, r = label(text, dark), edge(), U(TAB_R)
        local w, h = t:getSize().w + outer + pad + line, U(TAB_H)
        return shape(w, h, function(x, y)
            local d = inCorner(at_right and x or w - x, low and y or h - y, r)
            return bare and min(d, inCorner(x, y, round)) or d
        end, line, dark and 0xFF or 0, dark and 0 or 0xFF, t, at_right and pad + line or outer, low and line or 0)
    end)
end

local function ribbon()
    return Pictures.get("ribbon " .. U(100), nil, function()
        local w, h, notch = U(RIBBON_W), U(RIBBON_H), U(RIBBON_NOTCH)
        local half = w / 2
        local slope = half / sqrt(half * half + notch * notch)
        return shape(w, h, function(x, y)
            local foot = h - notch * (1 - math.abs(x - half) / half)
            return min(x, w - x, (foot - y) * slope)
        end, edge(), 0, 0xFF)
    end)
end

-- ── On the cover ──
local function put(bb, pic, x, y)
    if pic then bb:alphablitFrom(pic, x, y, 0, 0, pic:getWidth(), pic:getHeight()) end
end

local Labels = Widget:extend{ child = nil, o = nil }

function Labels:getSize() return self.child:getSize() end

function Labels:free()
    if self.child.free then self.child:free() end
end

function Labels:paintTo(bb, x, y)
    self.child:paintTo(bb, x, y)
    local o, size = self.o, self.child:getSize()
    -- (inside the outline, which goes on around them)
    local line = LuminaWidgets.outlineWidth(nil, size.w)
    local left, top, room = x + line, y + line, size.w - 2 * line
    local gap = U(GAP)
    local round = Rounded.enabled() and Rounded.radiusFor(size.w, size.h) or 0
    local strip = o.title and CoverTitle.picture(o.title, size.w - 2 * line, size.h - 2 * line)
    local foot = y + size.h - line
    if strip then
        foot = foot - strip:getHeight()
        bb:blitFrom(strip, left, foot, 0, 0, strip:getWidth(), strip:getHeight())
    end
    local pages = o.pages and tab(string.format(_("%d p."), o.pages), true, strip and 0 or round, false, true)
    if pages and pages:getWidth() <= room then put(bb, pages, left, foot - pages:getHeight()) end
    local percent = o.percent and tab(o.percent, true, round)
    if percent and percent:getWidth() <= room then
        put(bb, percent, left + room - percent:getWidth(), top)
        room = room - percent:getWidth() - gap
    end
    local mark = o.favorite and ribbon()
    local number = o.volume and ("%g"):format(o.volume)
    local volume = number and tab(string.format(_("Vol. %s"), number), false, round, line == 0)
    local function taken() return (volume and volume:getWidth() or 0) + (mark and mark:getWidth() + (volume and gap or 0) or 0) end
    if taken() > room and volume then volume = tab(number, false, round, line == 0) end
    if taken() > room and volume then mark = nil end
    if taken() > room then return end
    if volume then
        put(bb, volume, left, top)
        left = left + volume:getWidth() + gap
    else
        left = left + min(clear(round, U(RIBBON_IN)), max(0, room - taken()))
    end
    if mark then put(bb, mark, left, top) end
end

function CoverLabels.wrap(cover, o)
    if not (o and (o.volume or o.favorite or o.percent or o.pages or o.title)) then return cover end
    return Labels:new{ child = cover, o = o }
end

-- ── Outside the covers of the books ──
function CoverLabels.number(n)
    local line = U(2)
    local d = U(NUMBER) + 2 * line
    return Pictures.get(table.concat({ "number", d, n }, " "), nil, function()
        local t = label(tostring(n), true)
        return shape(d, d, function(x, y) return d / 2 - sqrt((x - d / 2) ^ 2 + (y - d / 2) ^ 2) end, line, 0xFF, 0,
            t, floor((d - t:getSize().w) / 2 + 0.5))
    end)
end

return CoverLabels
