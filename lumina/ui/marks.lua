-- lumina/ui/marks.lua — Lumina
-- The small marks that tell how a book is (read, on hold, up next) and the circles of the round seal, drawn
-- with smooth edges. The greys are 0 (black) to 255. They are drawn over what is there already, on the screen
-- or on a picture of its own (see pictures.lua), and never outside it.
--
--   Marks.tick(bb, cx, cy, size, line, grey)      cx, cy: the middle of it (they can have a fraction)
--   Marks.pause(bb, cx, cy, size, grey)
--   Marks.arrow(bb, cx, cy, size, grey)
--   Marks.state(bb, cx, cy, size, line, state, grey)
--                                                 the one of a state (see cover_progress.lua); false when it has none
--   Marks.disc(bb, cx, cy, r, grey, r_in)         a circle; with r_in, only the ring from there to r
--   Marks.arc(bb, cx, cy, r, r_in, part, grey)    that part (0 to 1) of a ring, from the top to the right
--   Marks.cut(bb)                                 a copy of a square picture with nothing (transparent) around its circle

local Blitbuffer = require("ffi/blitbuffer")

local floor, ceil, max, min, sqrt = math.floor, math.ceil, math.max, math.min, math.sqrt

local Marks = {}

-- Paints every pixel of a box with `grey`, as much as cover(x, y) says (0 to 1; x, y: the middle of the pixel).
local function blend(bb, x1, y1, x2, y2, grey, cover)
    for y = max(0, floor(y1)), min(bb:getHeight() - 1, ceil(y2)) do
        for x = max(0, floor(x1)), min(bb:getWidth() - 1, ceil(x2)) do
            local part = cover(x + 0.5, y + 0.5)
            if part >= 1 then
                bb:setPixel(x, y, Blitbuffer.Color8(grey))
            elseif part > 0 then
                local under = bb:getPixel(x, y):getColor8().a
                bb:setPixel(x, y, Blitbuffer.Color8(floor(under + (grey - under) * part + 0.5)))
            end
        end
    end
end

-- A straight line with round ends.
local function stroke(bb, x1, y1, x2, y2, line, grey)
    local dx, dy = x2 - x1, y2 - y1
    local long = dx * dx + dy * dy
    blend(bb, min(x1, x2) - line, min(y1, y2) - line, max(x1, x2) + line, max(y1, y2) + line, grey, function(x, y)
        local px, py = x - x1, y - y1
        local k = max(0, min(1, (px * dx + py * dy) / long))
        px, py = px - k * dx, py - k * dy
        return line / 2 - sqrt(px * px + py * py) + 0.5
    end)
end

function Marks.tick(bb, cx, cy, size, line, grey)
    local x, y = cx - size * 0.12, cy + size * 0.32
    stroke(bb, cx - size * 0.42, cy + size * 0.02, x, y, line, grey)
    stroke(bb, x, y, cx + size * 0.44, cy - size * 0.30, line, grey)
end

function Marks.pause(bb, cx, cy, size, grey)
    size = floor(size)
    local bar = max(2, floor(size * 0.3))
    local x, y = floor(cx - size / 2 + 0.5), floor(cy - size / 2 + 0.5)
    bb:paintRect(x, y, bar, size, Blitbuffer.Color8(grey))
    bb:paintRect(x + size - bar, y, bar, size, Blitbuffer.Color8(grey))
end

function Marks.arrow(bb, cx, cy, size, grey)
    size = floor(size)
    local x, y, half = floor(cx - size * 0.38 + 0.5), floor(cy - size / 2 + 0.5), size / 2
    for i = 0, size - 1 do
        bb:paintRect(x, y + i, max(1, floor((half - math.abs(i + 0.5 - half)) * 1.7)), 1, Blitbuffer.Color8(grey))
    end
end

function Marks.state(bb, cx, cy, size, line, state, grey)
    if state.done then
        Marks.tick(bb, cx, cy, size * 1.25, line, grey)
    elseif state.onhold then
        Marks.pause(bb, cx, cy, size, grey)
    elseif state.next then
        Marks.arrow(bb, cx, cy, size, grey)
    else
        return false
    end
    return true
end

function Marks.disc(bb, cx, cy, r, grey, r_in)
    blend(bb, cx - r - 1, cy - r - 1, cx + r + 1, cy + r + 1, grey, function(x, y)
        local d = sqrt((x - cx) * (x - cx) + (y - cy) * (y - cy))
        return min(r - d + 0.5, r_in and d - r_in + 0.5 or 1)
    end)
end

function Marks.arc(bb, cx, cy, r, r_in, part, grey)
    blend(bb, cx - r - 1, cy - r - 1, cx + r + 1, cy + r + 1, grey, function(x, y)
        local dx, dy = x - cx, y - cy
        if (math.atan2(dx, -dy) / (2 * math.pi)) % 1 > part then return 0 end
        local d = sqrt(dx * dx + dy * dy)
        return min(r - d + 0.5, d - r_in + 0.5)
    end)
end

function Marks.cut(bb)
    local side = bb:getWidth()
    local r = side / 2
    local round = Blitbuffer.new(side, side, Blitbuffer.TYPE_BB8A)
    for y = 0, side - 1 do
        for x = 0, side - 1 do
            local dx, dy = x + 0.5 - r, y + 0.5 - r
            local part = max(0, min(1, r - sqrt(dx * dx + dy * dy) + 0.5))
            round:setPixel(x, y, Blitbuffer.Color8A(bb:getPixel(x, y):getColor8().a, floor(part * 255 + 0.5)))
        end
    end
    return round
end

return Marks
