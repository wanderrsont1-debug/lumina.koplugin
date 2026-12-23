-- lumina/ui/progress_tag.lua — Lumina
-- How far a book is, told under its cover instead of over it: on the front of Home's
-- shelf boards, under the covers of "Your Books" and in the grid of the Library.
--
--   being read   a bar and the percentage     [=====-----] 62%
--   finished     a tick and "Read"
--   on hold      a pause mark and "On hold" (just the mark when it does not fit)
--   not started  nothing: ProgressTag.make returns nil
--                (with `next`, an arrow and "Up next": the next volume of a series)
--
-- ProgressTag.make{ w, h, pct, done, onhold, track, next } returns a w x h widget, its
-- content centred in the height. `track` is the grey of the empty part of the bar:
-- it depends on what is behind it.

local Blitbuffer    = require("ffi/blitbuffer")
local Device        = require("device")
local Geom          = require("ui/geometry")
local TextWidget    = require("ui/widget/textwidget")
local Widget        = require("ui/widget/widget")
local _             = require("lumina.i18n")
local LuminaWidgets = require("lumina.ui.widgets")

local Screen = Device.screen
local BLACK = Blitbuffer.COLOR_BLACK

local function U(n) return Screen:scaleBySize(n) end

local ProgressTag = Widget:extend{ w = 0, h = 0, pct = nil, mark = nil, label = nil, track = nil }

function ProgressTag:getSize() return Geom:new{ w = self.w, h = self.h } end

-- The tick and the pause mark are drawn here: they are smaller than an icon can be
-- and stay crisp.
local function paintTick(bb, x, y, size, t)
    local short = math.floor(size * 0.36)
    local long = size - short
    local base = y + size - t
    for i = 0, short do bb:paintRect(x + i, base - (short - i), t, t, BLACK) end
    for i = 0, long do bb:paintRect(x + short + i, base - i, t, t, BLACK) end
end

local function paintPause(bb, x, y, size)
    local bar = math.max(2, math.floor(size * 0.32))
    bb:paintRect(x, y, bar, size, BLACK)
    bb:paintRect(x + size - bar, y, bar, size, BLACK)
end

local function paintArrow(bb, x, y, size)
    local half = size / 2
    for i = 0, size - 1 do
        bb:paintRect(x, y + i, math.max(1, math.floor((half - math.abs(i + 0.5 - half)) * 1.7)), 1, BLACK)
    end
end

function ProgressTag:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self.w, h = self.h }
    local ts = self.label and self.label:getSize()
    local ty = ts and (y + math.floor((self.h - ts.h) / 2))
    if self.mark then
        local size = U(self.mark == "tick" and 10 or 9)
        local my = y + math.floor((self.h - size) / 2)
        if self.mark == "tick" then
            paintTick(bb, x, my, size, math.max(2, U(2)))
        elseif self.mark == "next" then
            paintArrow(bb, x, my, size)
        else
            paintPause(bb, x, my, size)
        end
        if self.label then self.label:paintTo(bb, x + size + U(6), ty) end
        return
    end
    local bar_h = math.max(3, U(6))
    local bar_w = self.w - ts.w - U(7)
    if bar_w >= U(16) then
        local by, r = y + math.floor((self.h - bar_h) / 2), math.floor(bar_h / 2)
        bb:paintRoundedRect(x, by, bar_w, bar_h, self.track, r)
        bb:paintRoundedRect(x, by, math.max(bar_h, math.floor(bar_w * self.pct)), bar_h, BLACK, r)
    end
    self.label:paintTo(bb, x + self.w - ts.w, ty)
end

function ProgressTag:free()
    if self.label then self.label:free() end
end

function ProgressTag.make(o)
    local function text(str)
        return TextWidget:new{ text = str, face = LuminaWidgets.face(12), bold = true, fgcolor = BLACK }
    end
    if o.onhold or o.done then
        local label = text(o.onhold and _("On hold") or _("Read"))
        if label:getSize().w + U(16) > o.w then
            label:free()
            label = nil
        end
        return ProgressTag:new{ w = o.w, h = o.h, mark = o.onhold and "pause" or "tick", label = label }
    end
    local pct = tonumber(o.pct)
    if not pct or pct <= 0 then
        if not o.next then return nil end
        local label = text(_("Up next"))
        if label:getSize().w + U(16) > o.w then
            label:free()
            label = nil
        end
        return ProgressTag:new{ w = o.w, h = o.h, mark = "next", label = label }
    end
    return ProgressTag:new{
        w = o.w, h = o.h, pct = math.min(1, pct), track = o.track or Blitbuffer.COLOR_LIGHT_GRAY,
        label = text(math.max(1, math.floor(pct * 100 + 0.5)) .. "%"),
    }
end

return ProgressTag
