-- lumina/ui/home_series.lua — Lumina
-- The "Series and next book" card: a view of the top of Home (Settings > Home > Top of Home), off by default. One of two
-- things about the series the reader is in (data/home_picks.lua), as chosen under its name in Settings (series_card):
--
--   "volumes"   the covers in order, each with how far it was read under it, and what is left of all of them
--
--               Foundation
--               [ ][ ][ ]
--               === =-- ---
--               Volume 2 of 3      14 h left
--
--               With more volumes than fit, the ones around the one that is being read. A tap on a cover opens that book; anywhere
--               else, the one that is being read or, between two of them, the one that comes next
--   "next"      only the volume that comes next (home_next.lua), which a tap opens. In the last one there is none: the covers
--
-- With no series being read the view is left out (home.lua).
--
--   HomeSeries.pick(lib)                  lib: HomePicks.open(). What HomePicks.running gives, with `file` (the book of the card),
--                                         `seconds` (what is left) and `only_next` (which of the two it is)
--   HomeSeries.build{ w, h, clear, pager_w, edge, size, pick }
--                                         -> the card, nil, where the covers are: { { file, x, y, w, h } } from its corner
--   HomeSeries.line(pick, h, w)           the one of the top of Home in one line

local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan  = require("ui/widget/horizontalspan")
local VerticalGroup   = require("ui/widget/verticalgroup")
local logger          = require("logger")
local _               = require("lumina.i18n")
local HomePicks       = require("lumina.data.home_picks")
local LuminaPrefs     = require("lumina.data.prefs")
local ReadingTime     = require("lumina.data.reading_time")
local GroupProgress   = require("lumina.ui.group_progress")
local HomeNext        = require("lumina.ui.home_next")
local Rounded         = require("lumina.ui.rounded")
local Card            = require("lumina.ui.home_card")
local Kit             = require("lumina.ui.home_kit")

local U = Kit.U
local floor, max, min = math.floor, math.max, math.min

local MEASURE = 0.4      -- seconds: the length of a book is measured once and kept, so the rest goes in the next visit

local HomeSeries = {}

function HomeSeries.signature() return "" end      -- (home.lua keeps the pick, and knows when it is another)

function HomeSeries.pick(lib)
    local ok, pick = pcall(function()
        local run = HomePicks.running(lib)
        if not run then return nil end
        run.only_next = LuminaPrefs.choice("series_card") == "next" and run.next ~= nil
        if run.only_next then
            HomePicks.time(lib, { run.next })
            run.file, run.seconds = run.next.file, run.next.seconds
        else
            run.file, run.seconds = run.book.file, HomePicks.toRead(lib, run, MEASURE)
        end
        return run
    end)
    if not ok then logger.warn("Lumina: the series of Home failed:", tostring(pick)) end
    return ok and pick or nil
end

-- "Volume 2 of 3", and only "Volume 2" when the numbers of the ones that are here do not go from 1 to the last.
local function place(pick)
    local n = #pick.volumes
    local index = ("%g"):format(pick.book.series_index)
    for i, b in ipairs(pick.volumes) do
        if b.series_index ~= i then return string.format(_("Volume %s"), index) end
    end
    return string.format(_("Volume %s of %d"), index, n)
end

-- What is left to read or, when it cannot be told (comics), how many of them were read.
local function rest(pick)
    local time = ReadingTime.text(pick.seconds)
    if time then return string.format(_("%s left"), time) end
    return GroupProgress.words({ read = pick.read }, #pick.volumes)
end

-- How much of a volume was read, 0 to 1.
local function part(b)
    if b.status == "finished" then return 1 end
    return b.status ~= "unread" and max(0, min(1, tonumber(b.percent) or 0)) or 0
end

local BAR, UNDER = 5, 6      -- dp: the bar under a cover, and the space over it

-- The covers in a box of `p` (a page or a sheet): the biggest ones with room for all of them, or for `most`. Returns where a
-- finger finds each one: with its bar, and half of the space to the next.
local function covers(p, pick, x, y, w, h, gap, most, right)
    local n, at = #pick.volumes, pick.at
    local least = min(most, max(3, n))
    local under = U(UNDER) + U(BAR)
    local cw = floor(max(U(12), min((h - under) / 1.5, (w - (least - 1) * gap) / least)))
    local ch = floor(cw * 1.5)
    local fit = max(1, floor((w + gap) / (cw + gap)))
    local first = 1
    if n > fit then first = max(1, min(n - fit + 1, at - floor(fit / 2))) end
    local shown = min(n - first + 1, fit)
    -- (from one side to the other, unless that leaves them far from each other)
    local spread = shown > 1 and floor((w - shown * cw) / (shown - 1)) or gap
    if spread <= 2 * gap then gap = max(gap, spread) end
    if right then x = x + w - shown * cw - (shown - 1) * gap end
    y = y + max(0, floor((h - ch - under) / 2))
    local spots = {}
    for i = first, first + shown - 1 do
        local b = pick.volumes[i]
        local cx, done, bar = x + (i - first) * (cw + gap), part(b), U(BAR)
        p:put(Rounded.cover(b.file, cw, ch, { fill = true }), cx, y)
        p:picture(cx, y + ch + U(UNDER), cw, bar, function(ink)
            ink:rect(0, 0, ink.w, bar, Card.SOFT, bar / 2)
            if done > 0 then ink:rect(0, 0, max(bar, ink.w * done), bar, Card.BLACK, bar / 2) end
        end)
        spots[#spots + 1] = { file = b.file, x = cx - floor(gap / 2), y = y, w = cw + gap, h = ch + under }
    end
    return spots
end

-- Beside another card, and in one as tall as a big cover: the covers have the whole width.
local function half(o, pick)
    local s = Card.sheet(o)
    local n, x = s.n, U(13)
    local right = s.w - x
    s:text(pick.name, 19, x, n(29), { title = true, max_w = right - x - (o.pager_w and o.pager_w + U(10) or 0), sizes = { 17, 16, 15 } })
    local foot = s.h - n(13)
    local top = n(41)
    local spots = covers(s, pick, x, top, right - x, foot - n(18) - top, n(9), 4)
    for _i, spot in ipairs(spots) do spot.x, spot.y = spot.x - s.edge.x, spot.y - s.edge.y end
    local left = s:text(place(pick), 14, x, foot, { bold = true, max_w = right - x, sizes = { 13 } })
    local room = right - x - left - n(8)
    if room > n(50) then s:text(rest(pick), 13, right, foot, { align = "right", max_w = room, sizes = { 12, 11 } }) end
    return s:done(), nil, spots
end

-- With other two or three cards beside it: three covers, at the right on a small card and under the name on a tall one.
local function little(o, pick)
    local s = Card.sheet(o)
    local n, y, small = s.n, s.y, o.size == "small"
    local x = n(13)
    local w = small and n(98) or s.w - 2 * x
    local foot = s.h - n(13)
    local spots
    if small then
        spots = covers(s, pick, x + w + n(9), n(9), s.w - x - w - n(9) - n(12), s.h - n(18), n(7), 3, true)
    else
        spots = covers(s, pick, x, n(48), w, foot - n(36) - n(48), n(7), 3)
    end
    for _i, spot in ipairs(spots) do spot.x, spot.y = spot.x - s.edge.x, spot.y - s.edge.y end
    s:title(pick.name, { 18, 17, 16, 15, 14 }, x, small and y(7) or n(7), w, n(small and 45 or 41))
    s:text(place(pick), 13, x, small and y(69) or foot - n(18), { bold = true, max_w = w, sizes = { 12, 11 } })
    s:text(rest(pick), 12, x, small and y(87) or foot, { max_w = w, sizes = { 11, 10 } })
    return s:done(), nil, spots
end

function HomeSeries.build(o)
    local pick = o.pick
    if pick.only_next then
        return HomeNext.build{ w = o.w, h = o.h, clear = o.clear, edge = o.edge, size = o.size, file = pick.file, seconds = pick.seconds }
    end
    if o.size then return little(o, pick) end
    if not Card.broad(o) or o.h > 0.5 * o.w then return half(o, pick) end
    local p = Card.page(o)
    local q = p:part(0, floor(o.w * 0.34))
    q:head(_("Series being read"))
    q:foot((rest(pick):gsub("^%l", string.upper)))
    local where = Card.strong(place(pick), 15, q.w)
    local wh = where:getSize().h
    local title = Card.title(pick.name, { 26, 24, 22, 20, 18, 16 }, q.w, max(U(20), q.bottom - q.top - wh - U(2)))
    local _w, th = q:put(title, 0, q.top)
    q:put(where, 0, q.top + th + U(2))
    local x, down = q.w + U(20), p.marks and U(20) or 0
    local spots = covers(p, pick, x, down, o.w - x, o.h - down, U(10), 5, true)
    return p:done(), nil, spots
end

function HomeSeries.line(pick, h, w)
    if pick.only_next then return HomeNext.line(pick.file, h, w) end
    local ch = h - 2 * U(7)
    local row = HorizontalGroup:new{ align = "center", Rounded.cover(pick.book.file, floor(ch / 1.5), ch), HorizontalSpan:new{ width = U(12) } }
    row[3] = VerticalGroup:new{
        align = "left", Card.quiet(place(pick), 13), Kit.titleLine(pick.name, { 18, 17, 16, 15 }, w - row[1]:getSize().w - U(12)),
    }
    row[4] = HorizontalSpan:new{ width = max(0, w - row:getSize().w) }
    row:resetLayout()
    return row
end

return HomeSeries
