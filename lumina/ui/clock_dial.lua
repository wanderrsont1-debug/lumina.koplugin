-- lumina/ui/clock_dial.lua — Lumina
-- A clock with hands, for the Clock card of the top of Home (home_clock.lua): a white dial with a black edge
-- and its numbers, with no hand for the seconds, since the card is drawn again once a minute.
--
--   ClockDial:new{ size = pixels, now = time }
--
-- It is drawn once, into a picture of its own: painting Home again only copies it.

local Blitbuffer    = require("ffi/blitbuffer")
local Device        = require("device")
local Geom          = require("ui/geometry")
local TextWidget    = require("ui/widget/textwidget")
local Widget        = require("ui/widget/widget")
local LuminaWidgets = require("lumina.ui.widgets")

local Screen = Device.screen
local BLACK, WHITE = 0x00, 0xFF

local ClockDial = Widget:extend{ size = 0, now = 0 }

function ClockDial:getSize() return Geom:new{ w = self.size, h = self.size } end

-- A line from one point to another with round ends, `r` to each side of it, and smooth edges. From a point to
-- itself it is a disc.
local function stroke(bb, x1, y1, x2, y2, r, shade)
    local dx, dy = x2 - x1, y2 - y1
    local long = dx * dx + dy * dy
    for y = math.floor(math.min(y1, y2) - r), math.ceil(math.max(y1, y2) + r) do
        for x = math.floor(math.min(x1, x2) - r), math.ceil(math.max(x1, x2) + r) do
            -- how far the middle of the pixel is from the nearest point of the line
            local t = long > 0 and math.max(0, math.min(1, ((x - x1) * dx + (y - y1) * dy) / long)) or 0
            local ex, ey = x - x1 - t * dx, y - y1 - t * dy
            local inside = math.min(1, r + 0.5 - math.sqrt(ex * ex + ey * ey))
            if inside > 0 then
                local under = bb:getPixel(x, y).a
                bb:setPixel(x, y, Blitbuffer.Color8(math.floor(under + (shade - under) * inside + 0.5)))
            end
        end
    end
end

local function draw(size, now)
    local bb = Blitbuffer.new(size, size, Blitbuffer.TYPE_BB8)
    bb:fill(Blitbuffer.COLOR_GRAY_E or Blitbuffer.COLOR_LIGHT_GRAY)      -- the grey of the card, around it
    local c = (size - 1) / 2
    local R = c - 0.5
    -- where something is: how much of a turn from the 12, and how far from the middle
    local function at(turn, far)
        local a = 2 * math.pi * turn
        return c + math.sin(a) * far * R, c - math.cos(a) * far * R
    end
    stroke(bb, c, c, c, c, R, BLACK)
    stroke(bb, c, c, c, c, R - math.max(2, R * 0.045), WHITE)
    -- (a small dial has only four numbers, larger)
    local step = R < Screen:scaleBySize(45) and 3 or 1
    local face = LuminaWidgets.titleFace(math.floor(R / Screen:scaleBySize(100) * (step == 3 and 30 or 23)))
    for n = step, 12, step do
        local text = TextWidget:new{ text = tostring(n), face = face }
        local s = text:getSize()
        local x, y = at(n / 12, 0.77)
        text:paintTo(bb, math.floor(x - s.w / 2 + 0.5), math.floor(y - s.h * 0.52 + 0.5))
        text:free()
    end
    local t = os.date("*t", now)
    local hx, hy = at((t.hour + t.min / 60) / 12, 0.40)
    local mx, my = at(t.min / 60, 0.60)
    stroke(bb, c, c, hx, hy, R * 0.05, BLACK)
    stroke(bb, c, c, mx, my, R * 0.03, BLACK)
    stroke(bb, c, c, c, c, R * 0.08, BLACK)
    return bb
end

function ClockDial:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self.size, h = self.size }
    self.picture = self.picture or draw(self.size, self.now)
    bb:blitFrom(self.picture, x, y, 0, 0, self.size, self.size)
end

function ClockDial:free()
    if self.picture then self.picture:free() end
    self.picture = nil
end

return ClockDial
