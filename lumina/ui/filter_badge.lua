-- lumina/ui/filter_badge.lua — Lumina
-- How many filters are on, in a small black circle over the icon of Sort & Filter, the same on Home and in the Library: with no
-- names and no X, nothing of the row of the tabs moves when one is turned on. They are turned off where they were turned on.
--
--   FilterBadge.new(n)                 the circle, a widget
--   FilterBadge.over(icon, side, n, close)   that icon, `side` wide, with the circle at its top right corner, a little out of it: what
--                                      is around the icon does not move. n: 0 or nil gives back the icon. close: with a name right after
--                                      it, the circle goes less out of it
--   FilterBadge.count(...)             how many of those things are there (neither nil nor false)

local Device       = require("device")
local Geom         = require("ui/geometry")
local OverlapGroup = require("ui/widget/overlapgroup")
local Widget       = require("ui/widget/widget")
local CoverLabels  = require("lumina.ui.cover_labels")

local Screen = Device.screen
local function U(n) return Screen:scaleBySize(n) end

local FilterBadge = {}

local Badge = Widget:extend{ n = 0 }

function Badge:getSize()
    local pic = CoverLabels.number(self.n)
    return Geom:new{ w = pic and pic:getWidth() or 0, h = pic and pic:getHeight() or 0 }
end

function Badge:paintTo(bb, x, y)
    local pic = CoverLabels.number(self.n)
    if pic then bb:alphablitFrom(pic, x, y, 0, 0, pic:getWidth(), pic:getHeight()) end
end

function Badge:free() end      -- (the picture is not its own, see pictures.lua)

function FilterBadge.new(n) return Badge:new{ n = n } end

function FilterBadge.over(icon, side, n, close)
    if (n or 0) == 0 then return icon end
    local badge = FilterBadge.new(n)
    icon.overlap_offset = { 0, 0 }
    badge.overlap_offset = { side - U(close and 10 or 7), -U(close and 10 or 9) }
    return OverlapGroup:new{ dimen = Geom:new{ w = side, h = side }, icon, badge }
end

function FilterBadge.count(...)
    local n = 0
    for i = 1, select("#", ...) do
        if select(i, ...) then n = n + 1 end
    end
    return n
end

return FilterBadge
