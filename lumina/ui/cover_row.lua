-- lumina/ui/cover_row.lua — Lumina
-- The covers of a row when they are all as tall and each one keeps its own width (Settings > Books and covers >
-- Covers > Same height): as many in a row as when they are all alike, and what the narrow ones leave goes between them.
--
--   CoverRow.width(file, h)                 how wide the cover of a book is when it is h tall
--   CoverRow.fit(widths, total, gap, full)  -> where each one starts and how wide it is ({ x, w } for each). full:
--                                              the row goes from one side to the other of `total`; else `gap` is
--                                              between them. Too wide for it, they all get a little narrower

local Device       = require("device")
local LuminaCovers = require("lumina.data.covers")

local Screen = Device.screen
local floor, max, min = math.floor, math.max, math.min

local CoverRow = {}

-- A very narrow or a very wide picture is cut to these (width / height); a book with no cover is two to three.
local NARROW, WIDE, USUAL = 0.55, 0.9, 1 / 1.5
local LEAST_GAP = 8                  -- dp

function CoverRow.width(file, h)
    local bb = file and LuminaCovers.get(file, h, h)
    local shape = bb and bb:getWidth() / bb:getHeight() or USUAL
    return floor(h * max(NARROW, min(WIDE, shape)) + 0.5)
end

function CoverRow.fit(widths, total, gap, full)
    local n, sum, k = #widths, 0, 1
    for _i, w in ipairs(widths) do sum = sum + w end
    if n > 1 and (full or sum + (n - 1) * gap > total) then
        local least = min(gap, Screen:scaleBySize(LEAST_GAP))
        gap = (total - sum) / (n - 1)
        if gap < least then
            gap = least
            k = (total - (n - 1) * gap) / sum
        end
    end
    local out, x = {}, 0
    for i, w in ipairs(widths) do
        out[i] = { x = floor(x + 0.5), w = floor(w * k) }
        x = x + w * k + gap
    end
    return out
end

return CoverRow
