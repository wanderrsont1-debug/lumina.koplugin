-- lumina/ui/home_thumb.lua — Lumina
-- The small drawings beside the choices of Settings > Home > Top of Home: a tiny Home with that top (Format,
-- Current book) or a tiny card (the buttons of the current book and the other views).
--
--   HomeThumb.of(id, w, h)   id: one of the words of CHOICES in data/prefs.lua

local Blitbuffer = require("ffi/blitbuffer")
local Device     = require("device")
local Geom       = require("ui/geometry")
local Widget     = require("ui/widget/widget")

local LuminaWidgets = require("lumina.ui.widgets")
local TextWidget = require("ui/widget/textwidget")

local Screen = Device.screen
local EDGE, PANEL = Blitbuffer.Color8(0x99), Blitbuffer.Color8(0xDD)
local MID, BLACK = Blitbuffer.Color8(0x88), Blitbuffer.COLOR_BLACK
local PALE, WHITE = Blitbuffer.Color8(0xBB), Blitbuffer.COLOR_WHITE

-- Each drawing is a list of boxes { x, y, w, h, color, round } in hundredths of its width and height.
-- What is left under `shelf` is filled with covers, this many across. `text`: in the middle of the height, around
-- `at` of the width; `path`: a line through these points.
local DRAWINGS = {
    one      = { { 8, 6, 84, 34, PANEL }, { 13, 11, 18, 24, MID }, { 37, 13, 48, 5, BLACK }, { 37, 27, 48, 6, BLACK, true }, shelf = 47, across = 4 },
    pair     = { { 8, 6, 40, 34, PANEL }, { 52, 6, 40, 34, PANEL }, { 12, 11, 15, 24, MID }, { 31, 16, 13, 5, BLACK }, { 31, 27, 13, 3, MID }, { 57, 14, 24, 18, BLACK, true }, { 62, 18, 14, 10, PANEL, true }, shelf = 47, across = 4 },
    strip    = { { 8, 6, 84, 11, PANEL }, { 12, 8, 6, 7, MID }, { 22, 10, 40, 3, BLACK }, { 80, 8, 9, 7, BLACK, true }, shelf = 24, across = 5 },
    cover    = { { 8, 6, 84, 34, PANEL }, { 13, 11, 18, 24, MID }, { 37, 13, 48, 5, BLACK }, { 37, 27, 48, 6, BLACK, true }, shelf = 47, across = 4 },
    compact  = { { 8, 6, 84, 21, PANEL }, { 12, 9, 12, 15, MID }, { 29, 11, 40, 4, BLACK }, { 29, 20, 40, 2, MID }, { 77, 12, 11, 9, BLACK, true }, shelf = 34, across = 4 },
    showcase = { { 8, 6, 84, 56, PANEL }, { 36, 10, 28, 31, MID }, { 30, 45, 40, 4, BLACK }, { 26, 53, 48, 6, BLACK, true }, shelf = 69, across = 4 },
    all      = { { 4, 10, 92, 80, PANEL }, { 10, 19, 24, 62, MID }, { 41, 22, 48, 10, BLACK }, { 41, 42, 48, 5, MID }, { 41, 62, 24, 17, BLACK, true }, { 68, 62, 10, 17, MID, true }, { 80, 62, 10, 17, MID, true } },
    read     = { { 4, 10, 92, 80, PANEL }, { 10, 19, 24, 62, MID }, { 41, 22, 48, 10, BLACK }, { 41, 42, 48, 5, MID }, { 41, 62, 48, 17, BLACK, true } },
    none     = { { 4, 10, 92, 80, PANEL }, { 10, 19, 24, 62, MID }, { 41, 34, 48, 10, BLACK }, { 41, 57, 48, 5, MID } },
    ring     = { { 4, 10, 92, 80, PANEL }, { 12, 24, 35, 52, BLACK, true }, { 18, 33, 23, 34, PANEL, true }, { 55, 33, 32, 10, BLACK }, { 55, 55, 24, 5, MID } },
    bar      = { { 4, 10, 92, 80, PANEL }, { 12, 24, 36, 10, BLACK }, { 12, 46, 76, 14, PALE, true }, { 12, 46, 58, 14, BLACK, true }, { 12, 72, 24, 5, MID } },
    number   = { { 4, 10, 92, 80, PANEL }, { 62, 36, 26, 8, BLACK }, { 62, 55, 20, 5, MID }, text = "25" },
    line     = { { 4, 10, 92, 80, PANEL }, path = { 13, 42, 26, 58, 38, 72, 50, 26, 62, 56, 74, 36, 87, 45 } },
    marks    = { { 4, 10, 92, 80, PANEL }, { 34, 30, 54, 8, BLACK }, { 34, 46, 46, 8, BLACK }, { 34, 66, 24, 5, MID }, text = "\u{201C}", at = 0.2 },
    beside   = { { 4, 10, 92, 80, PANEL }, { 10, 19, 24, 62, MID }, { 41, 30, 47, 8, BLACK }, { 41, 46, 40, 8, BLACK }, { 41, 66, 24, 5, MID } },
    black    = { { 4, 10, 92, 80, BLACK }, { 14, 30, 72, 8, WHITE }, { 14, 46, 60, 8, WHITE }, { 14, 66, 28, 5, MID } },
    digital  = { { 4, 10, 92, 80, PANEL }, text = "9:41", at = 0.5 },
    analog   = { { 4, 10, 92, 80, PANEL }, { 31, 21.5, 38, 57, BLACK, true }, { 34, 26, 32, 48, WHITE, true }, path = { 41, 38, 49, 49, 58, 41 } },
}
-- The ones with something for each day or week.
local function repeated(id, list)
    DRAWINGS[id] = { { 4, 10, 92, 80, PANEL } }
    for _i, box in ipairs(list) do table.insert(DRAWINGS[id], box) end
end
do
    local bars, circles, squares, month, weeks = {}, {}, {}, {}, {}
    for i, h in ipairs({ 38, 24, 5, 52, 20, 44, 34 }) do
        bars[i] = { 11 + (i - 1) * 11.6, 78 - h, 8, h, i == 7 and BLACK or MID, true }
    end
    for i, done in ipairs({ true, false, false, true, false, true, false }) do
        local x = 9 + (i - 1) * 12
        circles[#circles + 1] = { x, 42, 10, 15, done and BLACK or MID, true }
        if not done then circles[#circles + 1] = { x + 2, 45, 6, 9, PANEL, true } end
    end
    circles[#circles + 1] = { 10, 24, 34, 8, BLACK }
    circles[#circles + 1] = { 10, 68, 80, 4, PALE }
    local shades = { MID, PALE, BLACK, MID, WHITE, BLACK, PALE, MID, BLACK, WHITE, MID }
    for i = 0, 65 do      -- 11 weeks of 6 days
        squares[#squares + 1] = { 12 + math.floor(i / 6) * 7, 21 + i % 6 * 10, 5, 7.5, shades[(i * 7 + math.floor(i / 6) * 3) % #shades + 1] }
    end
    for i = 2, 26 do      -- a month of four weeks, that is not over
        month[#month + 1] = { 11 + i % 7 * 11.4, 19 + math.floor(i / 7) * 16, 9.5, 12, i > 22 and Blitbuffer.Color8(0xCC) or shades[i * 5 % #shades + 1] }
    end
    for i, h in ipairs({ 30, 44, 26, 52, 38, 34, 47, 28, 41, 55, 36, 43, 32 }) do
        weeks[i] = { 11 + (i - 1) * 6.1, 78 - h, 4, h, i == 13 and BLACK or MID }
    end
    repeated("bars", bars)
    repeated("circles", circles)
    repeated("squares", squares)
    repeated("month", month)
    repeated("weeks", weeks)
end

local HomeThumb = Widget:extend{ width = 0, height = 0, id = nil }

function HomeThumb:init() self.dimen = Geom:new{ w = self.width, h = self.height } end

function HomeThumb:getSize() return self.dimen end

function HomeThumb:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    local W, H = self.width, self.height
    local function box(bx, by, bw, bh, color, round)
        local w, h = math.max(1, math.floor(W * bw / 100 + 0.5)), math.max(1, math.floor(H * bh / 100 + 0.5))
        local radius = round and math.floor(math.min(w, h) / 2) or math.min(Screen:scaleBySize(2), math.floor(math.min(w, h) / 3))
        bb:paintRoundedRect(x + math.floor(W * bx / 100 + 0.5), y + math.floor(H * by / 100 + 0.5), w, h, color, radius)
    end
    local d = DRAWINGS[self.id]
    for _i, b in ipairs(d) do box(b[1], b[2], b[3], b[4], b[5], b[6]) end
    if d.path then
        local dot = Screen:scaleBySize(2)
        for i = 1, #d.path - 3, 2 do
            local x1, y1, x2, y2 = d.path[i] * W / 100, d.path[i + 1] * H / 100, d.path[i + 2] * W / 100, d.path[i + 3] * H / 100
            local steps = math.max(1, math.ceil(math.max(math.abs(x2 - x1), math.abs(y2 - y1))))
            for s = 0, steps do
                bb:paintRect(x + math.floor(x1 + (x2 - x1) * s / steps), y + math.floor(y1 + (y2 - y1) * s / steps), dot, dot, BLACK)
            end
        end
    end
    if d.text then
        local text = TextWidget:new{ text = d.text, face = LuminaWidgets.face(24), bold = true }
        local size = text:getSize()
        text:paintTo(bb, x + math.floor(W * (d.at or 0.34) - size.w / 2), y + math.floor((H - size.h) / 2))
        text:free()
    end
    if not d.shelf then return end
    -- the page and its covers, two to three (the width) to (the height)
    local gap = 4
    local cw = (84 - (d.across - 1) * gap) / d.across
    local ch = cw * 1.5 * W / H
    local top = d.shelf
    while top + ch <= 96 do
        for i = 0, d.across - 1 do box(8 + i * (cw + gap), top, cw, ch, EDGE) end
        top = top + ch + 5
    end
    bb:paintBorder(x, y, W, H, math.max(1, Screen:scaleBySize(1)), EDGE, Screen:scaleBySize(4))
end

function HomeThumb.of(id, w, h) return HomeThumb:new{ id = id, width = w, height = h } end

return HomeThumb
