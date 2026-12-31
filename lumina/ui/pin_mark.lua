-- lumina/ui/pin_mark.lua — Lumina
-- The pin that shows which folders, authors, series... were put at the start of their list (see data/pins.lua), on Home
-- and in the Library.
--
--   PinMark.icon(size)             the pin alone, `size` dp wide: for a card with room for it
--   PinMark.beside(widget, on)     what is at the end of a row (its arrow), with the pin before it when `on`
--   PinMark.room(on)               how much wider that makes it
--   PinMark.disc()                 the pin on a white disc, for a corner with a cover under it
--   PinMark.over(widget, w)        `widget` with the pin on a white disc, in the top right corner of its first w px: for a
--                                  cover or a card of the grid. widget.pin_inset: how far from the borders (dp), if not as usual

local Blitbuffer    = require("ffi/blitbuffer")
local Device        = require("device")
local Geom          = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local OverlapGroup  = require("ui/widget/overlapgroup")
local Widget        = require("ui/widget/widget")
local LuminaWidgets = require("lumina.ui.widgets")
local OptionSheet   = require("lumina.ui.option_sheet")

local Screen = Device.screen
local function U(n) return Screen:scaleBySize(n) end

local DISC, ICON, INSET = 24, 14, 5       -- dp
local ROW_ICON, ROW_GAP = 16, 8           -- dp

local PinMark = {}

function PinMark.icon(size) return OptionSheet.iconWidget("pin", U(size), Blitbuffer.COLOR_BLACK) end

function PinMark.room(on) return on and U(ROW_ICON) + U(ROW_GAP) or 0 end

function PinMark.beside(widget, on)
    if not on then return widget end
    return HorizontalGroup:new{ align = "center", PinMark.icon(ROW_ICON), HorizontalSpan:new{ width = U(ROW_GAP) }, widget }
end

local Disc = Widget:extend{ size = 0, icon = nil }

function Disc:init() self.icon = PinMark.icon(ICON) end
function Disc:getSize() return Geom:new{ w = self.size, h = self.size } end

function Disc:paintTo(bb, x, y)
    local r, line = math.floor(self.size / 2), math.max(1, U(1))
    self.dimen = Geom:new{ x = x, y = y, w = self.size, h = self.size }
    bb:paintRoundedRect(x, y, self.size, self.size, LuminaWidgets.outlineColor(), r)
    bb:paintRoundedRect(x + line, y + line, self.size - 2 * line, self.size - 2 * line, Blitbuffer.COLOR_WHITE, r - line)
    local side = self.icon:getSize()
    self.icon:paintTo(bb, x + math.floor((self.size - side.w) / 2), y + math.floor((self.size - side.h) / 2))
end

function Disc:free()
    if self.icon and self.icon.free then self.icon:free() end
end

function PinMark.disc() return Disc:new{ size = U(DISC) } end

function PinMark.over(widget, w)
    local size = widget:getSize()
    local disc = PinMark.disc()
    local inset = U(widget.pin_inset or INSET)
    disc.overlap_offset = { math.max(0, w - U(DISC) - inset), inset }
    return OverlapGroup:new{ dimen = Geom:new{ w = size.w, h = size.h }, widget, disc }
end

return PinMark
