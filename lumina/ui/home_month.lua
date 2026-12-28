-- lumina/ui/home_month.lua — Lumina
-- The "This month" card: a view of the top of Home (Settings > Home > Top of Home), off by default. How much was read this
-- month, added up day by day, and the month before in dots, so it is seen at once which one goes ahead (data/month_run.lua).
-- A tap opens the month in Statistics.
--
--   13 h 43 min         December
--                    +5 h 21 min
--            ___---o
--      __---- . . . .
--   All of November: 9 h 30 min
--
-- With nothing read the month before there are no dots and nothing is compared; with nothing in both, it is said.
-- HomeMonth.build{ w, h, pager_w, edge, size } returns the widget; HomeMonth.line() is the one of the top of Home in one line.

local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan  = require("ui/widget/horizontalspan")
local Blitbuffer      = require("ffi/blitbuffer")
local _               = require("lumina.i18n")
local LuminaDates     = require("lumina.data.dates")
local LuminaStats     = require("lumina.data.stats")
local MonthRun        = require("lumina.data.month_run")
local Card            = require("lumina.ui.home_card")
local Kit             = require("lumina.ui.home_kit")

local U = Kit.U
local floor, max, min = math.floor, math.max, math.min

local HomeMonth = {}

HomeMonth.signature = Kit.statsSignature

-- What MonthRun says, or nil when there are no statistics.
local function month()
    local map = LuminaStats.exists() and LuminaStats.heatmap(1) or nil
    return map and MonthRun.of(map.by_day) or nil
end

local function name(ts) return LuminaDates.format("%B", ts) end

-- "+5 h 21 min", or nil when it is less than a minute or there is nothing to compare with.
local function changed(m)
    if not m.change or math.abs(m.change) < 30 then return nil end
    return (m.change > 0 and "+" or "\u{2212}\u{200A}") .. Kit.duration(math.abs(m.change))
end

-- The line at the foot: the whole month before or, when nothing was read in it, the days of this one.
local function about(m)
    if m.whole > 0 then
        local pattern, before = _("All of %s: %s"), name(m.before_ts)
        -- (inside a sentence a month has no capital in Portuguese and Spanish)
        return string.format(pattern, pattern:match("^%%s") and before or LuminaDates.inline(before), Kit.duration(m.whole))
    end
    return string.format(m.read == 1 and _("%d day read") or _("%d days read"), m.read)
end

-- The two lines, and under them the room of half a dot. `bleed`: the picture is as wide as the block, so it starts at its
-- edge and the end is that far from the other one.
local function way(p, x, y, w, h, m, bleed)
    local r, thin = U(5), U(1.7)
    p:picture(x, y, w, h, function(ink)
        local left = bleed and 0 or r
        local wide, base = ink.w - left - (bleed or r), ink.h - r
        local n, top = max(m.days, m.before_days), max(m.seconds, m.whole, 1)
        local function px(d) return left + wide * d / n end
        local function py(seconds) return r + (base - r) * (1 - seconds / top) end
        for d = 1, m.today do
            local xa, xb, ya, yb = px(d - 1), px(d), py(m.run[d - 1]), py(m.run[d])
            ink:columns(xa, xb - floor(xa), base, Card.SOFT, function(cx) return ya + (yb - ya) * max(0, min(1, (cx - xa) / (xb - xa))) end)
        end
        ink:rect(0, base, ink.w, max(2, U(1)), 0x9C)
        if m.whole > 0 then
            local step, far = U(6), 0      -- (the dots are as far from each other where it goes up as where it does not)
            for d = 1, m.before_days do
                local xa, xb, ya, yb = px(d - 1), px(d), py(m.before[d - 1]), py(m.before[d])
                local long = math.sqrt((xb - xa) ^ 2 + (yb - ya) ^ 2)
                for at = -far % step, long - 0.01, step do
                    ink:disc(xa + (xb - xa) * at / long, ya + (yb - ya) * at / long, U(1.3), 0x55)
                end
                far = far + long
            end
        end
        if m.seconds <= 0 then return end
        for d = 1, m.today do ink:line(px(d - 1), py(m.run[d - 1]), px(d), py(m.run[d]), thin, Card.BLACK) end
        ink:disc(px(m.today), py(m.seconds), r, Card.BLACK)
    end)
end

-- Beside another card.
local function half(o, m)
    local s = Card.sheet(o)
    local n, x = s.n, U(13)
    local right = s.w - x
    local edge = right - (o.pager_w and o.pager_w + U(10) or 0)      -- (the marks of the views may be on the first line)
    local taken = s:text(name(m.ts), 13, edge, n(27), { align = "right", max_w = (right - x) / 2 }) + right - edge
    local change = changed(m)
    if change then taken = max(taken, s:text(change, 14, right, n(45), { bold = true, align = "right", max_w = (right - x) / 2 })) end
    s:figures(Kit.duration(m.seconds), 34, x, n(45), right - x - taken - n(10))
    local foot, top = s.h - n(14), n(58)
    way(s, 0, top, s.w, foot - n(12) - top, m, x)
    s:text(about(m), 13, x, foot, { max_w = right - x, sizes = { 12, 11 } })
    return s:done()
end

-- With other two or three cards beside it.
local function little(o, m)
    local s = Card.sheet(o)
    local n, x = s.n, U(13)
    local right, change = s.w - x, changed(m)
    if o.size == "small" then
        local half_w = (right - x) / 2
        local taken = s:text(name(m.ts), 12, right, n(19), { align = "right", max_w = half_w })
        if change then taken = max(taken, s:text(change, 13, right, n(36), { bold = true, align = "right", max_w = half_w, sizes = { 12, 11 } })) end
        way(s, 0, n(42), s.w, s.h - n(42) - n(6), m, x)
        s:figures(Kit.duration(m.seconds), 27, x, n(35), right - x - taken - n(8))
        return s:done()
    end
    s:text(name(m.ts), 12, x, n(24), { max_w = right - x })
    s:figures(Kit.duration(m.seconds), 28, x, n(54), right - x)
    if change then s:text(change, 13, x, n(74), { bold = true, max_w = right - x, sizes = { 12, 11 } }) end
    local foot, top = s.h - n(13), n(82)
    way(s, 0, top, s.w, foot - n(15) - top, m, x)
    s:text(about(m), 12, x, foot, { max_w = right - x, sizes = { 11, 10, 9 } })
    return s:done()
end

function HomeMonth.build(o)
    local m = month()
    if not m then return Kit.message(o.w, o.h, _("Nothing to show yet.")) end
    if m.seconds <= 0 and m.whole <= 0 then return Kit.message(o.w, o.h, _("No reading in this month.")) end
    if o.size then return little(o, m) end
    if not Card.broad(o) then return half(o, m) end
    local p = Card.page(o)
    local q = p:part(0, floor(o.w * 0.42))
    q:head(name(m.ts))
    q:foot(about(m))
    local big
    for size = 34, 18, -2 do
        if big then big:free() end
        big = Card.serif(Kit.duration(m.seconds), size, size == 18 and q.w or nil)
        if big:getSize().w <= q.w then break end
    end
    local change = changed(m)
    local lines = {}
    if change then
        lines[1] = Card.strong(change, 14, q.w)
        lines[2] = Card.quiet(string.format(_("compared with %s"), require("lumina.ui.home_clock").dateText(_("%B %e"), m.same_ts)), 14, q.w)
    end
    local room = q.bottom - q.top - big:getSize().h + U(4)
    while #lines > 0 and #lines * q.line > room + U(6) do table.remove(lines):free() end      -- (a low card)
    local y = q.top + max(-U(5), (room - #lines * q.line) / 2 - U(3))
    local _w, bh = q:put(big, 0, y)
    y = y + bh - U(4)
    for _i, line in ipairs(lines) do
        q:put(line, 0, y)
        y = y + q.line - U(1)
    end
    local x, down = q.w + U(20), p.marks and U(20) or 0
    way(p, x, down, o.w - x, o.h - down, m)
    return p:done()
end

function HomeMonth.line()
    local m = month()
    return HorizontalGroup:new{
        align = "center", Kit.text(m and Kit.duration(m.seconds) or "—", 16, { bold = true }), HorizontalSpan:new{ width = U(8) },
        Kit.text(_("this month"), 14, { secondary = true, color = Blitbuffer.Color8(0x44) }),
    }
end

return HomeMonth
