-- lumina/ui/cover_badge.lua — Lumina
-- What is drawn on top of a book cover in grid view, in My Books (Library) and on Home, in its bottom right corner:
-- in selection mode a square; else the round seal of how far the book is, when that is chosen (cover_progress.lua).
-- (How far a book is goes under the cover, see progress_tag.lua, unless Settings say otherwise.)
--
--   CoverBadge.Overlay:new{ w, h, rect, more, more_size }
--                              put it over the cover in an OverlapGroup. rect: the cover inside the cell; more: the
--                              square or the seal, more_size px wide; nil: nothing
--   CoverBadge.pill(text, min_w, max_w, start_size)
--                              a black pill with white bold text (the times of the most read books, in the
--                              statistics). Not narrower than min_w; its text shrinks until it fits max_w
--   CoverBadge.inset()         from the edges of a cover to what is drawn on it

local Blitbuffer     = require("ffi/blitbuffer")
local Device         = require("device")
local Geom           = require("ui/geometry")
local TextWidget     = require("ui/widget/textwidget")
local Widget         = require("ui/widget/widget")
local LuminaWidgets  = require("lumina.ui.widgets")

local Screen = Device.screen
local BLACK, WHITE = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE

local CoverBadge = {}

function CoverBadge.inset() return Screen:scaleBySize(5) end

-- ── The pill ────────────────────────────────────────────────────────────────
local Pill = Widget:extend{ label = nil, w = 0, h = 0 }

function Pill:getSize() return Geom:new{ w = self.w, h = self.h } end

function Pill:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self.w, h = self.h }
    bb:paintRoundedRect(x, y, self.w, self.h, BLACK, Screen:scaleBySize(5))
    local ts = self.label:getSize()
    self.label:paintTo(bb, x + math.floor((self.w - ts.w) / 2), y + math.floor((self.h - ts.h) / 2))
end

function Pill:free()
    if self.label then self.label:free() end
end

function CoverBadge.pill(text, min_w, max_w, start_size)
    local padx, pady = Screen:scaleBySize(8), Screen:scaleBySize(3)
    local label
    for size = start_size or 13, 9, -1 do
        if label then label:free() end
        label = TextWidget:new{
            text = text, face = LuminaWidgets.face(size), bold = true, fgcolor = WHITE,
        }
        if not max_w or label:getSize().w + 2 * padx <= max_w then break end
    end
    local ts = label:getSize()
    return Pill:new{
        label = label,
        w = math.max(ts.w + 2 * padx, min_w or 0),
        h = ts.h + 2 * pady,
    }
end

-- ── The layer over one cover ────────────────────────────────────────────────
CoverBadge.Overlay = Widget:extend{ w = 0, h = 0, rect = nil, more = nil, more_size = 0 }

function CoverBadge.Overlay:getSize() return Geom:new{ w = self.w, h = self.h } end

function CoverBadge.Overlay:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self.w, h = self.h }
    if not self.more then return end
    local r, s, inset = self.rect, self.more_size, CoverBadge.inset()
    self.more:paintTo(bb, x + r.x + r.w - s - inset, y + r.y + r.h - s - inset)
end

return CoverBadge
