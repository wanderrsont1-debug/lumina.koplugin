-- lumina/ui/home_thumb.lua — Lumina
-- The small drawings beside the choices of Settings > Home > Top of Home: a tiny Home with that top (Format,
-- Current book) or a tiny card (the buttons of the current book and the other views). And beside the ones of the
-- two bars (Settings > General): the top or the bottom of a tiny screen. And of the covers, their progress, the
-- pictures of the groups and the formats of the list (Settings > Appearance).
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
    -- covers on a board
    same     = { { 4, 10, 92, 80, PANEL }, { 10, 20, 24, 56, MID }, { 38, 20, 24, 56, EDGE }, { 66, 20, 24, 56, MID }, { 8, 77, 84, 5, BLACK } },
    even     = { { 4, 10, 92, 80, PANEL }, { 10, 20, 19, 56, MID }, { 33, 20, 32, 56, EDGE }, { 69, 20, 21, 56, MID }, { 8, 77, 84, 5, BLACK } },
    under    = { { 4, 10, 92, 80, PANEL }, { 38, 17, 24, 52, MID }, { 38, 74, 24, 7, WHITE, true }, { 38, 74, 15, 7, BLACK, true } },
    foot     = { { 4, 10, 92, 80, PANEL }, { 36, 17, 28, 64, MID }, { 36, 71, 28, 10, WHITE }, { 36, 71, 17, 10, BLACK } },
    seal     = { { 4, 10, 92, 80, PANEL }, { 36, 17, 28, 64, MID }, { 47, 53, 16, 24, BLACK, true }, { 49.5, 57, 11, 16, WHITE, true } },
    -- groups of books (auto: a card and a mosaic, the ones of Home and of the Library)
    auto     = { { 4, 10, 92, 80, PANEL }, { 16, 17, 27, 66, MID }, { 16, 62, 27, 21, WHITE }, { 19, 67, 16, 4, BLACK }, { 19, 75, 9, 4, MID }, { 57, 17, 16, 66, MID }, { 74.5, 17, 9.5, 32, PALE }, { 74.5, 51, 9.5, 32, EDGE } },
    sheets   = { { 4, 10, 92, 80, PANEL }, { 38, 15, 24, 8, EDGE }, { 36, 18, 28, 8, MID }, { 34, 22, 32, 60, EDGE }, { 34, 61, 32, 21, WHITE }, { 37, 66, 18, 4, BLACK }, { 37, 74, 10, 4, MID } },
    fan      = { { 4, 10, 92, 80, PANEL }, { 22, 25, 22, 46, EDGE }, { 56, 25, 22, 46, EDGE }, { 27, 21, 22, 50, PALE }, { 51, 21, 22, 50, PALE }, { 37, 17, 26, 54, MID }, { 32, 77, 36, 5, BLACK } },
    plain    = { { 4, 10, 92, 80, PANEL }, { 37, 17, 26, 54, MID }, { 37, 77, 26, 5, BLACK } },
    mosaic   = { { 4, 10, 92, 80, PANEL }, { 34, 17, 19, 66, MID }, { 54.5, 17, 11.5, 32, PALE }, { 54.5, 51, 11.5, 32, EDGE } },
    pile     = { { 4, 10, 92, 80, PANEL }, { 44, 16, 24, 54, EDGE }, { 39, 21, 25.5, 55, PANEL }, { 39, 23, 24, 54, PALE }, { 34, 28, 25.5, 55, PANEL }, { 34, 30, 24, 54, MID } },
    four     = { { 4, 10, 92, 80, PANEL }, { 34, 17, 15, 32, MID }, { 51, 17, 15, 32, PALE }, { 34, 51, 15, 32, EDGE }, { 51, 51, 15, 32, MID } },
    box      = { { 4, 10, 92, 80, PANEL }, { 25, 17, 50, 54, WHITE }, { 27.5, 21, 45, 46, BLACK }, { 29, 25, 9.5, 42, PALE }, { 39.7, 25, 9.5, 42, MID }, { 50.4, 25, 9.5, 42, WHITE }, { 61.1, 25, 9.5, 42, EDGE }, { 25, 77, 32, 5, BLACK } },
}
-- The two bars: the edge of a screen, with the card that is under the status bar or the covers that are over the
-- bottom one, and what goes in the bar.
local function bar(id, at_top, list)
    local d = { { 4, 10, 92, 80, EDGE }, { 5.5, 12.5, 89, 75, WHITE } }
    if at_top then
        d[3] = { 11, 46, 78, 41.5, PANEL }
    else
        for i = 0, 3 do d[#d + 1] = { 11 + i * 20.5, 12.5, 16.5, 36, i % 2 == 0 and MID or PALE } end
    end
    for _i, box in ipairs(list) do d[#d + 1] = box end
    DRAWINGS[id] = d
end
do
    local function dots(from) return { from, 24, 6, 9, MID, true }, { from + 10, 24, 6, 9, MID, true }, { from + 20, 24, 6, 9, MID, true } end
    bar("left", true, { { 11, 24, 22, 9, BLACK }, dots(63) })
    bar("center", true, { { 34, 24, 22, 9, BLACK }, dots(63) })
    bar("each", true, { { 11, 24, 18, 9, MID }, { 52, 22, 8, 12, BLACK, true }, { 65, 22, 8, 12, BLACK, true }, { 78, 22, 8, 12, BLACK, true } })
    bar("button", true, { { 11, 24, 18, 9, MID }, { 63, 24, 10, 9, MID } })
    DRAWINGS.button.path = { 79, 24, 83, 31, 87, 24 }
    bar("icons", false, { { 26, 60, 9, 12, BLACK }, { 25, 77, 11, 4, BLACK }, { 65, 60, 9, 12, MID } })
    bar("names", false, { { 26, 57, 9, 12, BLACK }, { 20, 75, 21, 5, BLACK }, { 65, 57, 9, 12, MID }, { 59, 75, 21, 5, MID } })
    bar("pill", false, { { 21, 56, 58, 25, BLACK, true }, { 23, 59, 54, 19, WHITE, true }, { 25, 61.5, 22, 14, BLACK, true }, { 60, 63, 8, 11, MID } })
end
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
    local spines = { { 8, 77, 84, 5, BLACK } }
    for i, h in ipairs({ 52, 56, 50, 54, 56, 52, 50, 56, 54 }) do
        spines[i + 1] = { 10.5 + (i - 1) * 8.9, 77 - h, 7.4, h, ({ MID, EDGE, WHITE, MID, PALE })[i % 5 + 1] }
    end
    repeated("spines", spines)
    -- the same shelf with spines of other widths, and the two finishes
    local function row(id, n, wide, step)
        local list = { { 8, 77, 84, 5, BLACK } }
        for i = 1, n do
            local h = ({ 52, 56, 50, 54 })[i % 4 + 1]
            list[i + 1] = { 10.5 + (i - 1) * step, 77 - h, wide, h, ({ MID, EDGE, WHITE, MID, PALE })[i % 5 + 1] }
        end
        repeated(id, list)
    end
    row("slim", 13, 5, 6.15)
    row("usual", 9, 7.4, 8.9)
    row("wide", 6, 11.6, 13.3)
    repeated("smooth", { { 8, 80, 84, 5, BLACK }, { 38, 17, 24, 63, MID }, { 38, 22, 24, 2, BLACK }, { 38, 27, 24, 2, BLACK },
        { 38, 69, 24, 2, BLACK }, { 38, 74, 24, 2, BLACK }, { 47, 34, 6, 30, BLACK } })
    repeated("bound", { { 8, 80, 84, 5, BLACK }, { 38, 17, 24, 63, MID }, { 41, 17, 18, 5, WHITE }, { 41, 27, 18, 11, BLACK },
        { 48, 30, 4, 5, WHITE }, { 38, 42, 24, 3, PALE }, { 47, 49, 6, 19, BLACK }, { 38, 72, 24, 3, PALE } })
    -- a page of a list: covers with the title and the author beside them
    local rows, dense, roomy = {}, {}, {}
    local function add(list, ...) for _i, b in ipairs({ ... }) do list[#list + 1] = b end end
    for i = 0, 2 do
        local y = 17 + i * 23.5
        add(rows, { 10, y, 11, 20, MID }, { 26, y + 2, 40, 5, BLACK }, { 26, y + 12, 26, 4, MID })
    end
    for i = 0, 4 do
        local y = 15 + i * 14.5
        add(dense, { 10, y, 7, 12, MID }, { 21, y + 2, 38, 4, BLACK }, { 21, y + 8, 22, 3, EDGE }, { 76, y + 3, 13, 6, PALE, true })
    end
    for i = 0, 1 do
        local y = 16 + i * 36
        add(roomy, { 10, y, 18, 32, MID }, { 33, y + 2, 38, 5, BLACK }, { 33, y + 13, 55, 3, MID }, { 33, y + 20, 50, 3, MID }, { 33, y + 27, 36, 3, MID })
    end
    repeated("rows", rows)
    repeated("dense", dense)
    repeated("roomy", roomy)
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
