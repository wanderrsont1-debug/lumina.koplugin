-- lumina/ui/cover_badge.lua — Lumina
-- What is drawn on top of a book cover in grid view, in My Books (Library) and on Home, in its bottom right corner:
-- in selection mode a square; else the round seal of how far the book is, when that is chosen (cover_progress.lua).
-- (How far a book is goes under the cover, see progress_tag.lua, unless Settings say otherwise.)
--
--   CoverBadge.Overlay:new{ w, h, rect, more, more_size }
--                              put it over the cover in an OverlapGroup. rect: the cover inside the cell; more: the
--                              square or the seal, more_size px wide; nil: nothing
--   CoverBadge.inset()         from the edges of a cover to what is drawn on it

local Device         = require("device")
local Geom           = require("ui/geometry")
local Widget         = require("ui/widget/widget")

local Screen = Device.screen

local CoverBadge = {}

function CoverBadge.inset() return Screen:scaleBySize(5) end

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
