-- Run from the plugin folder: luajit tests/stats_cards_test.lua
-- The pages of Statistics (ui/stats_cards.lua): what can be tapped is on the page, nothing is drawn out of it, and a tap
-- on a day or a month changes only a few small parts (what makes an e-ink panel not flash as a whole).
package.path = "./?.lua;" .. package.path
local function U(n) return math.floor(n * 2 + 0.5) end
package.preload["ffi/blitbuffer"] = function() return { Color8 = function(n) return n end, COLOR_WHITE = 255, COLOR_BLACK = 0 } end
package.preload["ui/geometry"] = function()
    local G = {}
    G.__index = G
    G.__eq = function(a, b) return a.x == b.x and a.y == b.y and a.w == b.w and a.h == b.h end
    function G:new(o) return setmetatable(o, self) end
    return G
end
package.preload["lumina.i18n"] = function() return function(s) return s end end
local function text(str, size, o)
    local w, h = math.ceil(#tostring(str) * size * 1.05), math.ceil(size * 2.7)
    if o and o.max_width then w = math.min(w, math.floor(o.max_width)) end
    return { text = str, getSize = function() return { w = w, h = h } end, getBaseline = function() return math.floor(h * 0.8) end, free = function() end }
end
local function box(w, h) return { getSize = function() return { w = math.floor(w), h = math.floor(h) } end, free = function() end } end
package.preload["lumina.ui.home_kit"] = function() return { U = U, text = text, icon = function(_, size) return box(size, size) end,
    days = function(n) return n .. " days" end,
    fit = function(str, sizes, w, o) for _, s in ipairs(sizes) do local t = text(str, s, o) if t:getSize().w <= w then return t end end return text(str, sizes[#sizes], { max_width = w }) end } end
package.preload["lumina.ui.home_card"] = function() return { SOFT = 0xBE,
    quiet = function(str, size, w) return text(str, size, { max_width = w }) end, strong = function(str, size, w) return text(str, size, { max_width = w }) end,
    serif = function(str, size, w) return text(str, size, { max_width = w }) end } end
package.preload["lumina.ui.widgets"] = function() local icon = function(size) return box(size, size) end
    return { chevronLeft = icon, chevronRight = icon, titleFace = function(n) return n end, faded = function(w) return w end, inverted = function(w) return w end, secondaryFace = function(n) return n end, face = function(n) return n end } end
local texts
local dials, bars, at, drawn = 0, {}, {}, nil
package.preload["lumina.ui.canvas"] = function() return { lineHeight = function(size) return math.ceil(size * 2.7) end, of = function(w, h)
    local c = box(w, h)
    function c:put(item, x, y)
        local s = item:getSize()
        assert(x >= -1 and y >= -U(8) and x + s.w <= w + 1 and y + s.h <= h + U(8), ("out of its block: %s at %d,%d (%dx%d) in %dx%d"):format(tostring(item.text), x, y, s.w, s.h, w, h))
        if item.text then texts[#texts + 1], at[item.text] = item.text, { x = x, y = y, h = s.h } end
        return s.w, s.h
    end
    function c:box(x, y, bw, bh) assert(x >= 0 and y >= 0 and x + bw <= w + 1 and y + bh <= h + 1, "a box out of its block") end
    return c
end } end
package.preload["lumina.ui.volume_title"] = function() return { line = function(title) return "cut: " .. title end } end
package.preload["lumina.ui.smooth"] = function() return { picture = function(w, h) return box(w, h) end } end
package.preload["lumina.ui.charts"] = function() return {
    bars = function(w, h, o) return box(w, h), w / #o.items, o.goal and h / 2 or nil end,
    line = function(w, h, o) drawn = "line" return box(w, h), w / #o.items, o.goal and h / 2 or nil end,
    growing = function(w, h) drawn = "growing" return box(w, h) end,
    year = function(w, h, o)
        drawn = "year"
        assert(#o.months == 12 and o.by_day and o.year == 2026)
        return box(w, h), function(m) return (m - 1) % 6 * w / 6, math.floor((m - 1) / 6) * h / 2, w / 6, h / 2 end
    end,
    month = function(w, h, o) drawn = o.minutes and "minutes" or "month" return box(w, h), o.minutes and -U(10) or 0 end, dial = function(size) dials = dials + 1 return box(size, size) end, bar = function(w, h, part) bars[#bars + 1] = { w = w, part = part } return box(w, h) end } end
local prefs = { goal_daily_min = 30, goal_year_books = 12, stats_week = "bars", stats_month = "month", stats_year = "bars" }
package.preload["lumina.data.prefs"] = function() return { get = function(k) return prefs[k] end, choice = function(k) return assert(prefs[k], k) end } end
package.preload["lumina.data.stats"] = function() return { streaks = function() return { current = 3, longest = 21 } end,
    heatmap = function() return { by_day = { ["2026-02-03"] = 1800, ["2026-02-04"] = 60, ["2026-02-05"] = 9000, ["2025-02-05"] = 9000 } } end } end
package.preload["lumina.data.library"] = function() return { getDocInfoCached = function() return { percent = 0.4, authors = "Jane Austen\nAnother" } end } end
package.preload["lumina.ui.home_clock"] = function() return { dateText = function(pattern, ts) return os.date(pattern, ts) end } end
G_reader_settings = { readSetting = function() return "pt_BR" end }
local Cards = require("lumina.ui.stats_cards")

local function noon(y, m, d) return os.time{ year = y, month = m, day = d, hour = 12 } end
local function books(n) local out = {} for i = 1, n do out[i] = { title = "A book with a long name " .. i, seconds = 9000 - i, file = i ~= 2 and "/b.epub" or nil, pages = 20 } end return out end
local empty = false
local function screen(tab)
    local s = { tab = tab, month_back = 0, year_back = 0 }
    function s:cover(_, w, h) return box(w, h), w, h end
    function s:rangeData(range)
        local n = range == "week" and 7 or range == "month" and 31 or 12
        local d = { seconds = empty and 0 or 43500, prev_seconds = 40000, days = empty and 0 or 22, pages = 651, books = 3, finished = 1, elapsed_days = 27, best_streak = 7,
            best_day_ts = noon(2026, 12, 26), best_day_secs = 3480, year = 2026, min_year = 2025, current_year = 2026, month_year = 2026, month_ts = noon(2026, 12, 15),
            month_ym = "2026-12", min_month_ym = "2025-08", first_wday = 3, finished_books = {}, buckets = {} }
        for i = 1, n do
            local ts = range == "year" and noon(2026, i, 15) or noon(2026, 12, range == "week" and 20 + i or i)
            d.buckets[i] = { key = os.date(range == "year" and "%Y-%m" or "%Y-%m-%d", ts), label = "S", ts = ts, seconds = empty and 0 or (i % 4) * 900, current = i == 7, future = range == "month" and i > 27, day = i, pages = 12 }
        end
        return d
    end
    function s:books(range) return { list = empty and {} or books(6), by = { [range == "year" and "2026-05" or "2026-12-22"] = books(1) } } end
    function s:life() return { seconds = 702000, pages = 10645, days = 372, first = noon(2025, 8, 9) } end
    function s:records() return { day = { ts = noon(2026, 10, 1), seconds = 7500 }, month = { ts = noon(2025, 9, 15), seconds = 65000 },
        streak = { days = 21, from = noon(2025, 9, 28), to = noon(2025, 10, 18) }, books = not empty and { ts = noon(2025, 10, 15), n = 3 } or nil } end
    function s:library() return { total = 28, finished = 23, reading = 2, onhold = 0, unread = 3 } end
    function s:authors() return empty and {} or { { name = "Patrick Rothfuss", seconds = 144000, books = 2 }, { name = "Jane Austen", seconds = 14400, books = 1 } } end
    function s:goalData() return { week = self:rangeData("week"), year = self:rangeData("year") } end
    return s
end
local W, H, X, Y = U(580), U(642), 40, 300
local function build(s, w, h) texts = {} return Cards.build(s, w or W, h or H, X, Y) end
local function said(what) for _i, t in ipairs(texts) do if t == what then return true end end return false end

-- Every tab, in the sizes of a phone, of an e-reader, of one held sideways and of a big one, with reading and without
for _i, size in ipairs({ { 330, 560 }, { 520, 620 }, { 580, 642 }, { 640, 720 }, { 740, 440 }, { 860, 720 } }) do
    for _j, tab in ipairs({ "week", "month", "year", "all", "goals" }) do
        for _k, none in ipairs({ false, true }) do
            empty = none
            local s, w, h = screen(tab), U(size[1]), U(size[2])
            build(s, w, h)
            local function on(r) return r.x >= X - 1 and r.y >= Y - U(8) and r.x + r.w <= X + w + U(10) and r.y + r.h <= Y + h + U(8) end
            for i, r in pairs(s.marks) do assert(on(r), tab .. ": the mark " .. i .. " is out of the page") end
            for name, z in pairs(s.zones) do assert(on(z.rect), tab .. ": the part " .. name .. " is out of the page") end
        end
    end
end
empty = false

-- The other drawings (Settings > Reading a book): in every size, and a tap on them still changes only a little
for _i, c in ipairs({ { "week", "line", "line" }, { "month", "minutes", "minutes" }, { "month", "growing", "growing" }, { "year", "line", "line" }, { "year", "days", "year" } }) do
    local tab, usual = c[1], prefs["stats_" .. c[1]]
    prefs["stats_" .. tab] = c[2]
    for _j, size in ipairs({ { 330, 560 }, { 520, 620 }, { 580, 642 }, { 740, 440 }, { 860, 720 } }) do
        for _k, none in ipairs({ false, true }) do
            empty = none
            local s, w, h = screen(tab), U(size[1]), U(size[2])
            build(s, w, h)
            assert(drawn == c[3], tab .. ": " .. tostring(drawn) .. " in place of " .. c[3])
            assert(#s.marks == (tab == "week" and 7 or tab == "month" and 27 or 12), "what can be tapped")
            for i, r in pairs(s.marks) do assert(r.x >= X - 1 and r.x + r.w <= X + w + U(10) and r.y + r.h <= Y + h + U(8), tab .. ": the mark " .. i .. " is out of the page") end
        end
    end
    empty = false
    local s = screen(tab)
    build(s)
    local before, area = s.zones, 0
    s.sel = 5
    build(s)
    for _j, r in ipairs(assert(Cards.changed(before, s.zones))) do area = area + r.w * r.h end
    assert(area / (W * H) < 0.35, tab .. " " .. c[2] .. ": a tap changes " .. area / (W * H))
    prefs["stats_" .. tab] = usual
end
prefs.stats_year = "days"
build(screen("year"))
assert(said("Goal reached") and said("2 days"), "in how many days of that year the goal was reached")
prefs.goal_daily_min = 0
build(screen("year"))
assert(not said("Goal reached"), "without a goal nothing is said about it")
prefs.goal_daily_min, prefs.stats_year = 30, "bars"

-- A tap: which parts are not the same any more, and how much of the page they are
local function after(tab, change)
    local s = screen(tab)
    build(s)
    local before = s.zones
    assert(#Cards.changed(before, before) == 0)
    change(s)
    build(s)
    local rects, area = Cards.changed(before, s.zones), 0
    assert(rects, "a tap does not draw the whole page again")
    for _i, r in ipairs(rects) do area = area + r.w * r.h end
    return s, #rects, area / (W * H)
end
local s, n, area = after("month", function(m) m.sel = 9 end)
assert(n == 2 and area < 0.06, "a day of the month: the first line and that day")
assert(said("Wednesday, december 9"), "which day it is, with a capital only at the start")
s, n, area = after("week", function(m) m.sel = 2 end)
assert(area < 0.35 and said("1 book"), "a day of the week: two bars, the first line and its books")
s, n, area = after("year", function(m) m.sel = 5 end)
assert(area < 0.35, "a month of the year")
assert(#s.marks == 12)

-- Only the days that were can be tapped, and the arrows are there only when there is where to go
s = screen("month")
build(s)
assert(s.marks[27] and not s.marks[28], "tomorrow is not to be tapped")
assert(s.prev_rect and not s.next_rect, "nothing after this month")
s.month_back = 1
build(s)
assert(s.next_rect)

-- Without a daily goal nothing is said about it
prefs.goal_daily_min = 0
build(screen("month"))
assert(not said("Goal reached") and not said("Read a little"))
prefs.goal_daily_min = 30
build(screen("month"))
assert(said("Goal reached") and said("Read a little"))

-- All time: the records, and nothing to tap
s = screen("all")
build(s)
assert(said("Your records") and said("Best day") and said("Most books in a month") and said("3 books"))
assert(next(s.marks) == nil)

-- Goals: the shelf has a place for each book up to the goal; when they are too many, pages
s = screen("goals")
build(s)
assert(s.goal_day_rect and s.goal_books_rect and s.shelf.pages == 1)
prefs.goal_year_books, s.shelf_page = 52, 99
build(s)
assert(s.shelf.pages > 1 and s.shelf.page == s.shelf.pages and s.shelf_page == s.shelf.pages, "never past the last page")

assert(dials > 0, "the goal of the day is the dial of Home")

-- One book alone in its block is large, with a bar for how far it is: beside its text, or over it where the block is tall. Two or
-- three have high rows there; the others, and a low block, are as they were
local function covers(n, w, h, tab)
    local s2 = screen(tab or "week")
    s2.sel = nil
    function s2:books() return { list = books(n) } end
    local list = {}
    function s2:cover(_, cw, ch) list[#list + 1] = { w = cw, h = ch } return box(cw, ch), cw, ch end
    bars = {}
    build(s2, U(w), U(h))
    return list
end
local low, tall = covers(1, 580, 642), covers(1, 860, 500)
assert(#low == 1 and low[1].h > U(95) and #bars == 1 and bars[1].part == 0.4 and said("cut: A book with a long name 1") and said("40% read"), "beside its text")
assert(#tall == 1 and tall[1].h > U(200) and #bars == 1, "over it")
for _i, n in ipairs({ 2, 3 }) do
    local list = covers(n, 860, 500)
    assert(#list == n and list[1].h > U(90) and #bars == 0, n .. " books in a tall block: " .. list[1].h)
    local title, time = at["A book with a long name " .. n], at["2 h 30 min"]      -- (the last one: they all took the same)
    assert(time.x == title.x and time.y >= title.y + title.h, "the title has the whole width, and the time is under it")
end
assert(covers(2, 580, 642)[1].h < U(60) and covers(4, 860, 500)[1].h < U(60) and #covers(4, 580, 642) == 4, "no room for more, or too many")
low = covers(1, 580, 642, "all")
assert(#low == 1 and low[1].h > U(80) and #bars == 1 and said("Patrick Rothfuss"), "in Total the authors stay beside it")
assert(#covers(0, 860, 500) == 0 and said("No reading in this period."))

-- How it compares: with the whole range before, or up to a day of it, which is told; and nothing when one has no reading
local function note(tab, o, w)
    local s3, usual = screen(tab), nil
    usual = s3.rangeData
    function s3:rangeData(range)
        local d = usual(self, range)
        if range ~= "month" then d.month_ts = nil end
        for k, v in pairs(o) do d[k] = v end
        return d
    end
    build(s3, U(w or 860), U(720))
    for _i, t in ipairs(texts) do if tostring(t):find("%% vs") then return t end end
end
local nov, last = noon(2026, 11, 15), noon(2025, 12, 15)
assert(note("month", { seconds = 1500, prev_seconds = 1000, prev_last = nov }) == "+50% vs november, up to day 15")
assert(note("month", { seconds = 1500, prev_seconds = 1000 }) == "+50% vs the previous month", "a month that is over")
local seen = {}
for w = 560, 150, -5 do
    local ok, t = pcall(note, "month", { seconds = 1500, prev_seconds = 1000, prev_last = nov }, w)
    t = ok and t or "none"
    if t ~= seen[#seen] then seen[#seen + 1] = t end
end
assert(seen[1] == "+50% vs november, up to day 15" and seen[2] == "+50% vs the previous month", "no room for the day: the short words, not only the number")
assert(note("year", { seconds = 500, prev_seconds = 1000, prev_last = last }) == "−50% vs 2025, up to " .. os.date("%B %e", last))
assert(note("year", { seconds = 500, prev_seconds = 1000 }) == "−50% vs last year")
assert(note("week", { seconds = 500, prev_seconds = 1000 }) == "−50% vs the previous 7 days")
for _i, tab in ipairs({ "week", "month", "year" }) do
    assert(note(tab, { seconds = 0, prev_seconds = 1000, prev_last = nov }) == nil, tab .. ": nothing read yet is not -100%")
    assert(note(tab, { seconds = 1000, prev_seconds = 0, prev_last = nov }) == nil, tab .. ": nothing before")
end

-- When a part appears or goes away, all of it is drawn
assert(Cards.changed(nil, {}) == nil and Cards.changed({}, nil) == nil)
assert(Cards.changed({ a = { key = "1", rect = 1 } }, {}) == nil and Cards.changed({}, { a = { key = "1", rect = 1 } }) == nil)
Cards.forget(s)
assert(s.zones == nil and s.shelf == nil and s.goal_day_rect == nil and next(s.marks) == nil)
print("ok")
