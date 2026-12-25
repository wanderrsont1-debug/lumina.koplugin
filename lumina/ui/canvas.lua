-- lumina/ui/canvas.lua — Lumina
-- A page where every thing is put at a place that was worked out before, instead of one after the other in groups:
--
--   local page = Canvas.of(w, h)
--   page:put(widget, x, y)                        -> its width and height
--   page:box(x, y, w, h, grey, radius)            a filled rectangle
--   page:heading(text, count, x, y, w)            "Folders  7 ————", w wide; Canvas.headingHeight() with its air under it.
--                                                 count: a number, or a few words in its place
--   Canvas.lineHeight(face, bold)
-- and `page` is a widget like any other.

local Blitbuffer    = require("ffi/blitbuffer")
local Device        = require("device")
local Geom          = require("ui/geometry")
local OverlapGroup  = require("ui/widget/overlapgroup")
local TextWidget    = require("ui/widget/textwidget")
local Widget        = require("ui/widget/widget")
local LuminaWidgets = require("lumina.ui.widgets")

local Screen = Device.screen
local floor, max = math.floor, math.max
local function U(n) return Screen:scaleBySize(n) end

local Box = Widget:extend{ w = 0, h = 0, color = nil, radius = 0 }
function Box:getSize() return Geom:new{ w = self.w, h = self.h } end
function Box:paintTo(bb, x, y) bb:paintRoundedRect(x, y, self.w, self.h, self.color, self.radius) end

local Canvas = OverlapGroup:extend{ allow_mirroring = false }

function Canvas.of(w, h) return Canvas:new{ dimen = Geom:new{ w = w, h = h } } end

function Canvas:put(widget, x, y)
    widget.overlap_offset = { floor(x), floor(y) }
    self[#self + 1] = widget
    local size = widget:getSize()
    return size.w, size.h
end

function Canvas:box(x, y, w, h, grey, radius)
    self:put(Box:new{ w = max(0, floor(w)), h = max(0, floor(h)), color = Blitbuffer.Color8(grey), radius = radius or 0 }, x, y)
end

function Canvas.lineHeight(face, bold)
    local t = TextWidget:new{ text = "Ag", face = face, bold = bold }
    local h = t:getSize().h
    t:free()
    return h
end

function Canvas.headingHeight() return Canvas.lineHeight(LuminaWidgets.face(15), true) + U(7) end

function Canvas:heading(text, count, x, y, w)
    local tw, th = self:put(TextWidget:new{ text = text, face = LuminaWidgets.face(15), bold = true, max_width = w }, x, y)
    local n = TextWidget:new{ text = tostring(count), face = LuminaWidgets.face(14), fgcolor = Blitbuffer.Color8(0x55) }
    local size = n:getSize()
    if tw + U(8) + size.w > w then      -- (over one narrow cover there is room only for the name)
        n:free()
        return
    end
    self:put(n, x + tw + U(8), y + (th - size.h) / 2)
    local from = tw + size.w + U(20)
    self:box(x + from, y + th / 2, w - from, max(1, U(1)), 0xBB)
end

return Canvas
