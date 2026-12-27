-- lumina/data/book_end.lua — Lumina
-- The day a book ends, for the "End of the book" card at the top of Home (ui/home_finish.lua): what is left of it, at the
-- pace it was read in the last days. A book that was only opened, or read for a few minutes, has no pace of its own yet: it
-- takes the one of the reader, all the books together. Builds no widgets.
--
--   BookEnd.plan(book)      book: CurrentBook.get(file). Returns { state, title, ... }:
--     "going"     date (os.time, noon), days (from today; 0 is today), left and pace (seconds; pace is by day), points
--     "done"      date (the last day it was read, nil when it is not known), days (with reading), spent (seconds)
--     "onhold"    date (the last day), left
--     "unknown"   nothing to tell it from yet
--   points: how much of the book was read, day by day: { { day = 0, part = 0.1 }, ... }, day counted from the first one,
--   the last one today; `total`: how many days from the first one to the end

local LuminaStats = require("lumina.data.stats")

local BookEnd = {}

local WEEK, MONTH = 7, 28      -- the days the pace comes from: the last ones, or more of them when nothing was read
local ENOUGH = 30 * 60         -- the reading (seconds) that a pace needs: with less, 47 seconds were "the pace of a day"
local SHOWN = 60               -- the drawing begins at most so many days ago
local FAR = 3650

local function noon(ts, days)
    local t = os.date("*t", ts)
    return os.time{ year = t.year, month = t.month, day = t.day + (days or 0), hour = 12 }
end

local function daysBetween(a, b) return math.floor((noon(b) - noon(a)) / 86400 + 0.5) end

-- Seconds a day over the last `count` days, from the first day of the book on, and all that was read in them. Today counts
-- when something was read: the day may not be over.
local function pace(days, count, now)
    local seconds, today = 0, false
    for _i, d in ipairs(days) do
        local ago = daysBetween(d.ts, now)
        if ago >= 0 and ago < count then
            seconds = seconds + d.seconds
            today = today or ago == 0
        end
    end
    local over = math.min(count, daysBetween(days[1].ts, now) + 1)
    if not today and over > 1 then over = over - 1 end
    return seconds / over, seconds
end

-- The pace of the book in the last week, or in the last month, whichever has enough reading to tell; else the one of the
-- reader. 0 when the book was not read in the month, or there is too little of everything.
local function usualPace(days, now)
    local a_day, read = pace(days, WEEK, now)
    if read >= ENOUGH then return a_day end
    a_day, read = pace(days, MONTH, now)
    if read >= ENOUGH then return a_day end
    local usual = read > 0 and LuminaStats.usualDay(MONTH)
    return usual and usual.total >= ENOUGH and usual.seconds or 0
end

function BookEnd.plan(book, now)
    now = now or os.time()
    local out = { state = "unknown", title = book.title }
    local days = book.md5 and LuminaStats.bookDays(book.md5) or {}
    if book.done then
        out.state, out.date, out.days, out.spent = "done", days[#days] and days[#days].ts, #days, 0
        for _i, d in ipairs(days) do out.spent = out.spent + d.seconds end
        return out
    end
    if book.onhold then
        out.state, out.date, out.left = "onhold", days[#days] and days[#days].ts, book.seconds_left
        return out
    end
    local left = tonumber(book.seconds_left)
    if not left or left <= 0 or #days == 0 then return out end
    local a_day = usualPace(days, now)
    if a_day <= 0 then return out end
    local last = days[#days]
    local rest = daysBetween(last.ts, now) == 0 and math.max(0, a_day - last.seconds) or a_day      -- (still to be read today)
    local n = left <= rest and 0 or math.ceil((left - rest) / a_day)
    if n > FAR then return out end
    out.state, out.left, out.pace, out.days, out.date = "going", left, a_day, n, noon(now, n)

    -- How far the book was at the end of each day, and is now. A page turned ahead and back again does not count, and
    -- neither does an older reading of the same book: from the end to the beginning, it never goes up.
    local way = {}
    for _i, d in ipairs(days) do
        local ago = daysBetween(d.ts, now)
        if d.part and ago > 0 then way[#way + 1] = { ago = ago, part = d.part } end
    end
    way[#way + 1] = { ago = 0, part = math.max(0, math.min(1, tonumber(book.pct) or 0)) }
    for i = #way - 1, 1, -1 do way[i].part = math.min(way[i].part, way[i + 1].part) end
    while way[2] and way[1].part >= way[2].part do table.remove(way, 1) end
    -- (a day counts when it is over: the first one starts at nothing)
    local from = { ago = way[1].ago + 1, part = 0 }
    while way[1].ago >= SHOWN do from = { ago = SHOWN, part = table.remove(way, 1).part } end
    out.points = { { day = 0, part = from.part } }
    for _i, w in ipairs(way) do out.points[#out.points + 1] = { day = from.ago - w.ago, part = w.part } end
    out.total = from.ago + math.max(n, 1)
    return out
end

return BookEnd
