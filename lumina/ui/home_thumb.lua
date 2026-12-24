-- lumina/ui/home_thumb.lua — Lumina
-- The small drawings beside the choices of Settings > Home > Top of Home: a tiny Home with that top (Format,
-- Current book) or a tiny card with those buttons (Buttons).
--
--   HomeThumb.of(id, w, h)   id: "one", "pair", "strip"; "cover", "compact", "showcase"; "all", "read", "none"

local Blitbuffer = require("ffi/blitbuffer")
local Device     = require("device")
local Geom       = require("ui/geometry")
local Widget     = require("ui/widget/widget")

local Screen = Device.screen
local EDGE, PANEL = Blitbuffer.Color8(0x99), Blitbuffer.Color8(0xDD)
local MID, BLACK = Blitbuffer.Color8(0x88), Blitbuffer.COLOR_BLACK

-- Each drawing is a list of boxes { x, y, w, h, color, round } in hundredths of its width and height.
-- What is left under `shelf` is filled with covers, this many across.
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
}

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
