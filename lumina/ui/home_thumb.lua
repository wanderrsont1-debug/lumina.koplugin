-- lumina/ui/home_thumb.lua — Lumina
-- The small drawings beside the choices of Settings > Home > Top of Home: a tiny Home with that top (Format,
-- Current book) or a tiny card (the buttons of the current book and the other views). And beside the ones of the
-- two bars (Settings > Bars and fonts): the top or the bottom of a tiny screen. And of the covers, their outline, their
-- corners and their progress, the pictures of the groups, the formats of the list, the state of a book in it and
-- the ways of showing the folders (Settings > Home, Library).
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

-- Each drawing is a list of boxes { x, y, w, h, color, round } in hundredths of its width and height; `round` can be
-- a radius, a part of the width.
-- What is left under `shelf` is filled with covers, this many across. `text`: in the middle of the height, around
-- `at` of the width; `path`: a line through these points.
local DRAWINGS = {
    one      = { { 8, 6, 84, 34, PANEL }, { 13, 11, 18, 24, MID }, { 37, 13, 48, 5, BLACK }, { 37, 27, 48, 6, BLACK, true }, shelf = 47, across = 4 },
    pair     = { { 8, 6, 40, 34, PANEL }, { 52, 6, 40, 34, PANEL }, { 12, 11, 15, 24, MID }, { 31, 16, 13, 5, BLACK }, { 31, 27, 13, 3, MID }, { 57, 14, 24, 18, BLACK, true }, { 62, 18, 14, 10, PANEL, true }, shelf = 47, across = 4 },
    lead     = { { 8, 6, 40, 34, PANEL }, { 52, 6, 40, 15.5, PANEL }, { 52, 24.5, 40, 15.5, PANEL }, { 12, 11, 15, 24, MID }, { 31, 16, 13, 5, BLACK }, { 31, 27, 13, 3, MID }, { 56, 9, 12, 9.5, BLACK, true }, { 72, 12, 16, 3.5, MID }, { 56, 30.5, 32, 3.5, BLACK }, shelf = 47, across = 4 },
    trio     = { { 8, 6, 26, 34, PANEL }, { 37, 6, 26, 34, PANEL }, { 66, 6, 26, 34, PANEL }, { 13, 10, 15, 18, MID }, { 13, 32, 16, 3, BLACK }, { 41, 11, 18, 15, BLACK, true }, { 45, 14, 10, 9, PANEL, true }, { 42, 32, 16, 3, MID }, { 70, 11, 18, 4, BLACK }, { 70, 26, 4, 9, MID }, { 77, 21, 4, 14, MID }, { 84, 18, 4, 17, BLACK }, shelf = 47, across = 4 },
    quad     = { { 8, 6, 40, 15.5, PANEL }, { 52, 6, 40, 15.5, PANEL }, { 8, 24.5, 40, 15.5, PANEL }, { 52, 24.5, 40, 15.5, PANEL }, { 11, 8, 8, 11.5, MID }, { 23, 12, 20, 3.5, BLACK }, { 56, 9, 12, 9.5, BLACK, true }, { 72, 12, 16, 3.5, MID }, { 12, 30.5, 32, 3.5, BLACK }, { 56, 27.5, 14, 9.5, MID }, { 74, 30.5, 14, 3.5, BLACK }, shelf = 47, across = 4 },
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
    -- how the cards are drawn: what matters large, with a line over it and one under it; or as each of them was
    fresh    = { { 4, 10, 92, 80, PANEL }, { 11, 19, 26, 5, MID }, { 73, 19, 16, 5, BLACK }, { 11, 34, 56, 24, BLACK }, { 11, 76, 24, 5, MID }, { 67, 76, 22, 5, MID } },
    classic  = { { 4, 10, 92, 80, PANEL }, { 12, 32, 24, 36, BLACK, true }, { 16.5, 38.5, 15, 23, PANEL, true }, { 47, 28, 24, 5, MID }, { 47, 40, 34, 9, BLACK }, { 47, 56, 20, 5, MID }, { 47, 67, 28, 5, MID } },
    -- covers on a board
    same     = { { 4, 10, 92, 80, PANEL }, { 10, 20, 24, 56, MID }, { 38, 20, 24, 56, EDGE }, { 66, 20, 24, 56, MID }, { 8, 77, 84, 5, BLACK } },
    even     = { { 4, 10, 92, 80, PANEL }, { 10, 20, 19, 56, MID }, { 33, 20, 32, 56, EDGE }, { 69, 20, 21, 56, MID }, { 8, 77, 84, 5, BLACK } },
    under    = { { 4, 10, 92, 80, PANEL }, { 38, 17, 24, 52, MID }, { 38, 74, 24, 7, WHITE, true }, { 38, 74, 15, 7, BLACK, true } },
    foot     = { { 4, 10, 92, 80, PANEL }, { 36, 17, 28, 64, MID }, { 38, 70, 24, 7, WHITE, true }, { 38, 70, 15, 7, BLACK, true } },
    seal     = { { 4, 10, 92, 80, PANEL }, { 36, 17, 28, 64, MID }, { 47, 53, 16, 24, BLACK, true }, { 49.5, 57, 11, 16, WHITE, true } },
    by_place = { { 4, 10, 92, 80, PANEL }, { 38, 16, 24, 46, MID }, { 38, 67, 24, 6, BLACK }, { 38, 77, 17, 5, MID } },
    title    = { { 4, 10, 92, 80, PANEL }, { 38, 16, 24, 46, MID }, { 38, 67, 24, 6, BLACK }, { 38, 76, 15, 6, BLACK } },
    author   = { { 4, 10, 92, 80, PANEL }, { 37, 16, 26, 52, MID }, { 37, 74, 20, 6, BLACK } },
    volume   = { { 4, 10, 92, 80, PANEL }, { 37, 16, 26, 52, MID }, { 37, 74, 9, 6, BLACK } },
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
-- the outline and the corners: one cover
do
    local board = { 4, 10, 92, 80, PANEL }
    DRAWINGS.thin  = { board, { 34, 15, 32, 70, EDGE }, { 35.2, 16.8, 29.6, 66.4, WHITE } }
    DRAWINGS.thick = { board, { 34, 15, 32, 70, BLACK }, { 37.6, 20.4, 24.8, 59.2, WHITE } }
    DRAWINGS.no_outline_look = { board, { 34, 15, 32, 70, WHITE } }
    DRAWINGS.no_corner_look = { board, { 34, 15, 32, 70, MID, 0 } }
    DRAWINGS.no_cover_name = { board, { 36, 17, 28, 64, MID } }
    DRAWINGS.no_progress_look = { board, { 36, 17, 28, 64, MID } }
    for id, r in pairs({ little = 0.015, middle = 0.05, much = 0.13 }) do DRAWINGS[id] = { board, { 34, 15, 32, 70, MID, r } } end
end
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
    bar("named", false, { { 14, 58, 35, 21, BLACK, true }, { 20, 63.5, 7, 10, WHITE }, { 30, 66, 13, 5, WHITE }, { 65, 62, 9, 12, MID } })
    bar("icons", false, { { 26, 60, 9, 12, BLACK }, { 25, 77, 11, 4, BLACK }, { 65, 60, 9, 12, MID } })
    bar("names", false, { { 26, 57, 9, 12, BLACK }, { 20, 75, 21, 5, BLACK }, { 65, 57, 9, 12, MID }, { 59, 75, 21, 5, MID } })
    bar("no_nav_look", false, {})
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
    -- how a book is, at the end of its row: a bar or a tag, a circle, a word
    local tags, signs, words = {}, {}, {}
    for i = 0, 2 do
        local y = 17 + i * 23.5
        for _i, list in ipairs({ tags, signs, words }) do
            add(list, { 10, y, 11, 20, MID }, { 26, y + 2, 32, 5, EDGE }, { 26, y + 12, 20, 4, PALE })
        end
        if i == 1 then
            add(tags, { 68, y + 7, 21, 6, PALE, true }, { 68, y + 7, 12, 6, BLACK, true })
            add(signs, { 78, y + 2, 11, 16, BLACK, true }, { 80.5, y + 5.5, 6, 9, PANEL, true })
        else
            add(tags, { 71, y + 4, 18, 12, PALE, true }, { 75, y + 8, 10, 4, BLACK })
            add(signs, { 78, y + 2, 11, 16, BLACK, true })
        end
        add(words, { i == 1 and 76 or 71, y + 7, i == 1 and 13 or 18, 5, BLACK })
    end
    repeated("tags", tags)
    repeated("signs", signs)
    repeated("words", words)
    -- the Home tab: cards with a cover and how far the book before it is; folders with their covers; covers alone; and the
    -- first of the queue, large, with the others beside it
    local volumes, folders, picks, queue, index = {}, {}, {}, {}, {}
    for i = 0, 3 do
        local x, y = 10 + i % 2 * 41, 17 + math.floor(i / 2) * 34
        add(volumes, { x, y, 38, 31, WHITE }, { x + 3, y + 3, 11, 19, MID }, { x + 17, y + 4, 17, 4, BLACK }, { x + 17, y + 12, 11, 3, PALE },
            { x + 3, y + 25, 32, 3, PALE, true }, { x + 3, y + 25, 24 - i * 6, 3, BLACK, true })
        add(index, { 12, 37 + i * 12, 18, 4, MID })
    end
    for i = 0, 5 do
        local x, y = 10 + i % 3 * 27.5, 17 + math.floor(i / 3) * 34
        add(folders, { x, y, 24.5, 31, WHITE }, { x + 11, y + 4, 9, 16, PALE }, { x + 7, y + 3.5, 9, 17, EDGE }, { x + 3, y + 3, 9.5, 18, MID },
            { x + 3, y + 24, 15, 4, BLACK })
        add(queue, { 41 + i % 3 * 17, y, 13, 26, i < 5 and MID or EDGE })
        add(index, { 47 + i % 3 * 15, 18 + math.floor(i / 3) * 34, 12, 30, i % 2 == 0 and MID or EDGE })
    end
    for i = 0, 9 do
        local x, y = 10 + i % 5 * 16.6, 17 + math.floor(i / 5) * 34
        add(picks, { x, y, 13, 23, i % 3 == 0 and BLACK or i % 3 == 1 and MID or EDGE }, { x, y + 26, 9, 3, BLACK })
    end
    add(queue, { 10, 17, 27, 50, BLACK }, { 10, 71, 20, 4, BLACK }, { 10, 79, 12, 3, MID })
    add(index, { 9, 18, 28, 13, BLACK, false }, { 12, 22.5, 16, 4, WHITE }, { 41, 17, 1, 66, EDGE })
    repeated("volumes", volumes)
    repeated("folders", folders)
    repeated("picks", picks)
    repeated("queue", queue)
    repeated("index", index)
    repeated("inside", { { 18, 18, 24, 12, MID }, { 18, 24, 64, 58, MID }, { 25, 36, 14, 34, WHITE }, { 43, 36, 14, 34, PALE }, { 61, 36, 14, 34, WHITE } })
end

local HomeThumb = Widget:extend{ width = 0, height = 0, id = nil }

function HomeThumb:init() self.dimen = Geom:new{ w = self.width, h = self.height } end

function HomeThumb:getSize() return self.dimen end

function HomeThumb:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    local W, H = self.width, self.height
    local function box(bx, by, bw, bh, color, round)
        local w, h = math.max(1, math.floor(W * bw / 100 + 0.5)), math.max(1, math.floor(H * bh / 100 + 0.5))
        local radius = type(round) == "number" and math.floor(W * round) or round and math.floor(math.min(w, h) / 2) or math.min(Screen:scaleBySize(2), math.floor(math.min(w, h) / 3))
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
