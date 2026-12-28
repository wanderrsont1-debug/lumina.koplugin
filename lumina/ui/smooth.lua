-- lumina/ui/smooth.lua — Lumina
-- Drawings with smooth edges, for the cards at the top of Home: KOReader's own circles have steps.
--
--   Smooth.picture(w, h, draw, ground)   a widget; draw(ink) is called once, the first time it is painted, and what it drew is
--                                  kept in a picture of its own. ground: the grey under it, by default the one of the cards
--   ink:rect(x, y, w, h, grey, r)  a box with round corners
--   ink:disc(cx, cy, r, grey)      a full circle
--   ink:line(x1, y1, x2, y2, r, grey)            with round ends, r to each side
--   ink:ring(cx, cy, R, thick, frac, grey, track) a track and, over it, the part of the turn from the top, clockwise
--   ink:columns(x, w, bottom, grey, top)         from top(x) down to `bottom`, for each column

local ffi        = require("ffi")
local Blitbuffer = require("ffi/blitbuffer")
local Geom       = require("ui/geometry")
local Widget     = require("ui/widget/widget")

local floor, ceil, max, min, sqrt = math.floor, math.ceil, math.max, math.min, math.sqrt
local PANEL = 0xEE

local Ink = {}
Ink.__index = Ink

-- One row of the picture, as numbers from 0 (black) to 255.
function Ink:row(y) return self.data + y * self.stride end

-- Puts `grey` on a point, as much of it as the shape covers (0 to 1).
local function mix(row, x, grey, part)
    if part >= 1 then
        row[x] = grey
    elseif part > 0 then
        row[x] = floor(row[x] + (grey - row[x]) * part + 0.5)
    end
end

function Ink:rect(x, y, w, h, grey, r)
    x, y, w, h = floor(x + 0.5), floor(y + 0.5), floor(w + 0.5), floor(h + 0.5)
    r = min(r or 0, w / 2, h / 2)
    local corner = ceil(r)
    for j = max(0, -y), min(h, self.h - y) - 1 do
        local row = self:row(y + j)
        local dy = max(r - (j + 0.5), (j + 0.5) - (h - r), 0)
        local side = dy > 0 and corner or 0
        for i = 0, side - 1 do
            local dx = max(r - (i + 0.5), 0)
            local part = min(1, r + 0.5 - sqrt(dx * dx + dy * dy))
            local left, right = x + i, x + w - 1 - i
            if left >= 0 and left < self.w then mix(row, left, grey, part) end
            if right ~= left and right >= 0 and right < self.w then mix(row, right, grey, part) end
        end
        local from, to = max(0, x + side), min(self.w, x + w - side)
        if to > from then ffi.fill(row + from, to - from, grey) end
    end
end

function Ink:disc(cx, cy, r, grey) self:line(cx, cy, cx, cy, r, grey) end

function Ink:line(x1, y1, x2, y2, r, grey)
    local dx, dy = x2 - x1, y2 - y1
    local long = dx * dx + dy * dy
    for y = max(0, floor(min(y1, y2) - r - 1)), min(self.h - 1, ceil(max(y1, y2) + r)) do
        local row, py = self:row(y), y + 0.5
        for x = max(0, floor(min(x1, x2) - r - 1)), min(self.w - 1, ceil(max(x1, x2) + r)) do
            local px = x + 0.5
            -- how far the middle of the point is from the nearest one of the line
            local t = long > 0 and max(0, min(1, ((px - x1) * dx + (py - y1) * dy) / long)) or 0
            local ex, ey = px - x1 - t * dx, py - y1 - t * dy
            mix(row, x, grey, r + 0.5 - sqrt(ex * ex + ey * ey))
        end
    end
end

function Ink:ring(cx, cy, R, thick, frac, grey, track)
    frac = max(0, min(1, frac or 0))
    local inner, mid, half = R - thick, R - thick / 2, thick / 2
    local turn = 2 * math.pi * frac
    local ex, ey = math.sin(turn), -math.cos(turn)      -- where it ends, from the middle; it starts at 0, -1
    local function cap(px, py, ux, uy)
        local ax, ay = px - ux * mid, py - uy * mid
        return half + 0.5 - sqrt(ax * ax + ay * ay)
    end
    for y = max(0, floor(cy - R - 1)), min(self.h - 1, ceil(cy + R)) do
        local row, py = self:row(y), y + 0.5 - cy
        local reach = (R + 1) * (R + 1) - py * py
        if reach > 0 then
            reach = sqrt(reach)
            local hole = (inner - 1) * (inner - 1) - py * py
            hole = inner > 1 and hole > 0 and sqrt(hole) or 0
            for x = max(0, floor(cx - reach)), min(self.w - 1, ceil(cx + reach)) do
                local px = x + 0.5 - cx
                if px >= hole or px <= -hole then
                    local far = sqrt(px * px + py * py)
                    local part = min(R - far, far - inner) + 0.5
                    if part > 0 then
                        local on
                        if frac <= 0 then
                            on = 0
                        elseif frac >= 1 then
                            on = 1
                        else
                            -- is it past the start, and before the end?
                            local started, ended = px >= 0, ex * py - ey * px > 0
                            local inside
                            if frac <= 0.5 then inside = started and not ended else inside = started or not ended end
                            on = inside and 1 or max(0, min(1, max(cap(px, py, 0, -1), cap(px, py, ex, ey))))
                        end
                        mix(row, x, track + (grey - track) * on, part)
                    end
                end
            end
        end
    end
end

function Ink:columns(x, w, bottom, grey, top)
    for cx = max(0, floor(x)), min(self.w, floor(x + w)) - 1 do
        local from = top(cx + 0.5)
        local first = floor(from)
        for y = max(0, first), min(self.h, floor(bottom)) - 1 do
            mix(self:row(y), cx, grey, y == first and 1 - (from - first) or 1)
        end
    end
end

local Picture = Widget:extend{ width = 0, height = 0, draw = nil, ground = PANEL }

function Picture:getSize() return Geom:new{ w = self.width, h = self.height } end

function Picture:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self.width, h = self.height }
    if self.width < 1 or self.height < 1 then return end
    if not self.bb then
        self.bb = Blitbuffer.new(self.width, self.height, Blitbuffer.TYPE_BB8)
        self.bb:fill(Blitbuffer.Color8(self.ground))
        self.draw(setmetatable({
            w = self.width, h = self.height, data = ffi.cast("uint8_t *", self.bb.data), stride = tonumber(self.bb.stride),
        }, Ink))
    end
    bb:blitFrom(self.bb, x, y, 0, 0, self.width, self.height)
end

function Picture:free()
    if self.bb then self.bb:free() end
    self.bb = nil
end

local Smooth = { PANEL = PANEL }

function Smooth.picture(w, h, draw, ground)
    return Picture:new{ width = max(0, floor(w)), height = max(0, floor(h)), draw = draw, ground = ground }
end

return Smooth
