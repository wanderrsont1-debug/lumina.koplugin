-- lumina/ui/home_streak.lua — Lumina
-- The "Streak and records" card: a view of the top of Home (Settings > Home > Top of Home), off by default. The days in a row
-- with reading, and how far the longest streak is. A wide card has the best day and the best month too. A tap opens the
-- records, in Statistics.
--
--   Days in a row
--   8                   Record
--                      38 days
--   ===o-----------------o
--                24 Jul – 30 Aug
--   30 days to your record
--
-- Nothing here counts the finished books: that goes over the whole library (LuminaStats.finished).
-- HomeStreak.build{ w, h, pager_w, edge, size } returns the widget; HomeStreak.line() is the one of the top of Home in one line.

local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan  = require("ui/widget/horizontalspan")
local Blitbuffer      = require("ffi/blitbuffer")
local _               = require("lumina.i18n")
local LuminaDates     = require("lumina.data.dates")
local LuminaStats     = require("lumina.data.stats")
local Card            = require("lumina.ui.home_card")
local Kit             = require("lumina.ui.home_kit")

local U = Kit.U
local floor, max, min = math.floor, math.max, math.min

local HomeStreak = {}

HomeStreak.signature = Kit.statsSignature

-- { current, longest, from, to }, or nil when nothing was ever read.
local function streaks()
    local run = LuminaStats.exists() and LuminaStats.streaks() or nil
    return run and (run.longest or 0) > 0 and run or nil
end

-- Is the streak that is running the record itself? (else it may be as long as an older one)
local function running(run)
    local t = os.date("*t")
    return run.to ~= nil and os.time{ year = t.year, month = t.month, day = t.day, hour = 12 } - run.to < 1.5 * 86400
end

local function about(run)
    local missing = run.longest - run.current
    if run.current == 0 then return _("Read today to start again") end
    if missing <= 0 then return running(run) and _("It is your longest streak") or _("As long as your record") end
    return string.format(missing == 1 and _("%d day to your record") or _("%d days to your record"), missing)
end

-- "24 Jul – 30 Aug", with the years when it was not in this one.
local function when(run)
    if not (run.from and run.to) then return nil end
    local year = os.date("%Y")
    local far = os.date("%Y", run.to) ~= year or os.date("%Y", run.from) ~= year
    local last = LuminaDates.short(run.to, far)
    return run.longest == 1 and last or LuminaDates.short(run.from, far) .. " – " .. last
end

-- From nothing to the record: what was done in black, a ring at the end until it gets there. y: its middle.
local function track(p, x, y, w, run)
    local r = U(7)
    p:picture(x, y - r, w, 2 * r, function(ink)
        local a, b, cy = r, ink.w - r, ink.h / 2
        local at = a + (b - a) * min(1, run.current / run.longest)
        ink:line(a, cy, b, cy, U(1.6), Card.SOFT)
        ink:disc(b, cy, r, Card.BLACK)
        ink:disc(b, cy, r - max(2, U(2)), 0xEE)
        if run.current > 0 then
            ink:line(a, cy, at, cy, U(2.6), Card.BLACK)
            ink:disc(at, cy, r, Card.BLACK)
        end
    end)
end

-- Beside another card.
local function half(o, run)
    local s = Card.sheet(o)
    local n, x = s.n, U(13)
    local right = s.w - x
    s:text(_("Days in a row"), 14, x, n(27), { max_w = right - x - (o.pager_w and o.pager_w + U(10) or 0), sizes = { 13, 12 } })
    s:text(_("Record"), 13, right, n(72), { align = "right", max_w = (right - x) / 2 })
    local taken = s:text(Kit.days(run.longest), 18, right, n(92), { bold = true, align = "right", max_w = (right - x) / 2, sizes = { 16, 14 } })
    s:text(tostring(run.current), 62, x - n(2), n(92), { title = true, max_w = right - x - taken - n(10), sizes = { 54, 46, 38, 30 } })
    track(s, x, n(121), right - x, run)
    local dates = when(run)
    if dates then s:text(dates, 13, right, n(147), { align = "right", max_w = right - x, sizes = { 12, 11 } }) end
    s:text(about(run), 14, x, s.h - n(14), { bold = true, max_w = right - x, sizes = { 13, 12, 11 } })
    return s:done()
end

-- With other two or three cards beside it.
local function little(o, run)
    local s = Card.sheet(o)
    local n, y, x = s.n, s.y, U(13)
    local right = s.w - x
    local w = right - x
    if o.size == "small" then
        local record = s:text(Kit.days(run.longest), 17, right, y(54), { bold = true, align = "right", max_w = w / 2, sizes = { 15, 13 } })
        s:text(_("Record"), 12, right, y(32), { align = "right", max_w = w / 2 })
        local at = x + s:text(tostring(run.current), 46, x - n(1), y(55), { title = true, max_w = w - record - n(76), sizes = { 38, 32, 26 } }) + n(7)
        local room = right - record - n(8) - at
        local days = Kit.days(run.current):gsub("^%d+%s*", "")
        s:text(days, 13, at, y(38), { max_w = room, sizes = { 12, 11 } })
        s:text(_("in a row"), 13, at, y(54), { max_w = room, sizes = { 12, 11 } })
        track(s, x, y(78), w, run)
        return s:done()
    end
    s:text(_("Days in a row"), 13, x, n(24), { max_w = w, sizes = { 12, 11, 10 } })
    s:text(tostring(run.current), 60, x - n(2), n(83), { title = true, max_w = w, sizes = { 50, 40, 30 } })
    track(s, x, n(108), w, run)
    s:text(_("Record"), 12, right, n(136), { align = "right", max_w = w })
    s:text(Kit.days(run.longest), 17, right, n(155), { bold = true, align = "right", max_w = w, sizes = { 15, 13 } })
    s:lines(about(run), 12, x, s.h - n(9), w, { bold = true, up = true })
    return s:done()
end

-- The best of all the reading, a line for each: { what, how much }.
local function records(run)
    local rows = { { _("Longest streak"), Kit.days(run.longest) } }
    local best = LuminaStats.records()
    if best then
        rows[2] = { _("Most in one day"), Kit.duration(best.day.seconds) }
        rows[3] = { _("Most in one month"), Kit.duration(best.month.seconds) }
    end
    return rows
end

function HomeStreak.build(o)
    local run = streaks()
    if not run then return Kit.message(o.w, o.h, _("Nothing to show yet.")) end
    if o.size then return little(o, run) end
    if not Card.broad(o) then return half(o, run) end
    local p = Card.page(o)
    local q = p:part(0, floor(o.w * 0.46))
    q:head(_("Days in a row"))
    if not q:foot(about(run), nil, true) then q.bottom = q.h end
    local r = U(7)
    local room = q.bottom - q.top - 2 * r - U(4)
    local big
    for size = 60, 20, -4 do
        if big then big:free() end
        big = Card.serif(tostring(run.current), size)
        -- (its line is a lot taller than the number)
        if big:getSize().h * 0.72 <= room and big:getSize().w <= q.w then break end
    end
    q:put(big, 0, q.top + (room - big:getSize().h) / 2)
    track(q, 0, q.bottom - r - U(2), q.w, run)
    local x, down = q.w + U(26), p.marks and U(20) or 0
    local side, rows = p:part(x, o.w - x), records(run)
    local each = (o.h - down) / #rows
    for i, row in ipairs(rows) do
        local value = Card.strong(row[2], 15, side.w)
        local label = Card.quiet(row[1], 14, max(U(20), side.w - value:getSize().w - U(10)))
        local cy = down + (i - 0.5) * each
        side:put(label, 0, cy - label:getSize().h / 2)
        side:right(value, side.w, cy - value:getSize().h / 2)
        if i < #rows then side:put(Kit.edge(side.w, max(1, U(0.7)), Blitbuffer.Color8(Card.SOFT)), 0, down + i * each) end
    end
    return p:done()
end

function HomeStreak.line()
    local run = streaks()
    return HorizontalGroup:new{
        align = "center", Kit.text(Kit.days(run and run.current or 0), 16, { bold = true }), HorizontalSpan:new{ width = U(8) },
        Kit.text(_("in a row"), 14, { secondary = true, color = Blitbuffer.Color8(0x44) }),
    }
end

return HomeStreak
