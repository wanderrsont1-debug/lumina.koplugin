-- Run from the plugin folder: luajit tests/home_reading_cards_test.lua
-- The cards "Series being read", "This month" and "Streak and records" of the top of Home: with all their numbers, with none
-- and with a part of them, in the three languages, at every size and at night. Nothing is drawn out of the card, no two texts
-- are over each other, only the name of a series can be cut, and what is not known is not written. The other cards of the top,
-- the same, in the sizes they have with two or three beside them.
package.path = "./?.lua;" .. package.path
local function U(n) return math.ceil(n * 2) end
local class = { extend = function(self, o) o.__index = o return setmetatable(o, { __index = self }) end, new = function(self, o) return setmetatable(o or {}, { __index = self }) end }
package.preload["ffi/blitbuffer"] = function() return { Color8 = function(n) return n end, COLOR_WHITE = 255, COLOR_BLACK = 0, COLOR_GRAY_E = 0xEE } end
package.preload["ui/geometry"] = function() return { new = function(_, o) return o end } end
package.preload["logger"] = function() return { warn = function(...) error(table.concat({ ... }, " ")) end } end
package.preload["gettext"] = function() return setmetatable({}, { __call = function(_, s) return s end }) end

-- KOReader's names of the months, in the three languages
local language = "en"
G_reader_settings = { readSetting = function(_, key) return key == "language" and language or nil end }
local MONTHS = { pt_BR = { November = "Novembro", December = "Dezembro", Jul = "Jul", Aug = "Ago" }, es = { November = "Noviembre", December = "Diciembre", Jul = "Jul", Aug = "Ago" }, en = {} }
local names = setmetatable({}, { __index = function(_, name) return MONTHS[language][name] end })
package.preload["datetime"] = function() return { longMonthTranslation = names, shortMonthTranslation = names } end

-- ── A screen that only writes down what is put on it ──
local night, card, seen = false, nil, nil
local function letters(s) return select(2, s:gsub("[^\128-\191]", "")) end
local function text(str, size, o)
    o = o or {}
    local w, h = math.ceil(letters(str) * size * 1.02), math.ceil(size * 2.7)
    local cut = o.max_width and w > o.max_width
    if cut then w = math.floor(o.max_width) end
    assert(size >= 9 and w >= 0, "a text that cannot be read: " .. str)
    return { text = str, size = size, cut = cut, color = o.color, getSize = function() return { w = w, h = h } end,
        getBaseline = function() return math.floor(h * 0.78) end, free = function() end }
end
local function box(w, h, more)
    local b = more or {}
    b.getSize, b.free = function() return { w = math.floor(w), h = math.floor(h) } end, function() end
    return b
end
package.preload["ui/widget/textwidget"] = function() return { new = function(_, o) return text(o.text, o.face, { max_width = o.max_width, color = o.fgcolor }) end } end
package.preload["ui/widget/textboxwidget"] = function() return { new = function(_, o)
    local lines = math.max(1, math.ceil(letters(o.text) * o.face * 1.05 / o.width))
    return box(o.width, o.height or lines * o.face * 2.6, { text = o.text, vertical_string_list = {}, has_split_inside_word = false, getLineHeight = function() return o.face * 2.6 end, size = o.face })
end } end
local function group(across)
    return { new = function(_, o)
        o.getSize = function(self)
            local w, h = 0, 0
            for _i, c in ipairs(self) do
                local s = c:getSize()
                if across then w, h = w + s.w, math.max(h, s.h) else w, h = math.max(w, s.w), h + s.h end
            end
            return { w = w, h = h }
        end
        o.resetLayout, o.free = function() end, function() end
        return o
    end }
end
package.preload["ui/widget/horizontalgroup"] = function() return group(true) end
package.preload["ui/widget/verticalgroup"] = function() return group(false) end
package.preload["ui/widget/horizontalspan"] = function() return { new = function(_, o) return box(o.width, 0) end } end
package.preload["ui/widget/verticalspan"] = function() return { new = function(_, o) return box(0, o.width) end } end
package.preload["ui/widget/widget"] = function() return class end
package.preload["ui/widget/overlapgroup"] = function() return { new = function(_, o) o.getSize = function() return o.dimen end return o end } end
package.preload["device"] = function() return { screen = setmetatable({ scaleBySize = function(_, n) return U(n) end }, { __index = function(_, k) return k == "night_mode" and night or nil end }) } end
package.preload["lumina.ui.widgets"] = function() local function face(n) return n end return { face = face, secondaryFace = face, titleFace = face, subtitleColor = function() return 0x44 end, coverBox = function(_, w, h) return w, h end,
    makeCover = function(file, w, h) assert(file and w > 0 and h > 0, "a cover with no room") return box(w, h, { cover = file }) end, outlineWidth = function() return 2 end } end
package.preload["lumina.ui.rounded"] = function() return { shadow = function(w, h) return box(w, h) end, cover = function(file, w, h) assert(file and w > 0 and h > w, "a cover with no room") return box(w, h, { cover = file }) end } end
package.preload["lumina.ui.canvas"] = function() return { of = function(w, h)
    local c = box(w, h, { page = true })
    function c:put(item, x, y)
        local s, e = item:getSize(), card.edge or { x = 0, y = 0, w = w, h = h }
        -- (the line of a text is taller than its letters: a little of it may be out)
        local air = item.text and U(9) or item.cover and 0 or U(4)
        assert(x >= -e.x - U(3) and x + s.w <= e.w - e.x + 1 and y >= -e.y - air and y + s.h <= e.h - e.y + air,
            ("out of the card: %s at %d,%d (%dx%d) in %dx%d"):format(tostring(item.text or item.cover or "a drawing"), x, y, s.w, s.h, w, h))
        seen[#seen + 1] = { item = item, x = x, y = y, w = s.w, h = s.h }
        return s.w, s.h
    end
    return c
end } end
package.preload["lumina.ui.smooth"] = function() return { picture = function(w, h, draw)
    -- (what is not a number, or is out of its picture, is found here)
    local function spot(x, y, r) assert(x == x and y == y and x >= -r - 1 and x <= w + r + 1 and y >= -1 and y <= h + 1, ("a line out of its picture: %s,%s in %dx%d"):format(x, y, w, h)) end
    local ink = { w = math.floor(w), h = math.floor(h) }
    function ink:rect(x, y, rw, rh) spot(x, y, 0) spot(x + rw, y + rh, 1) end
    function ink:disc(x, y, r) spot(x, y, r) end
    function ink:line(x1, y1, x2, y2, r) spot(x1, y1, r) spot(x2, y2, r) end
    function ink:ring(x, y, r) spot(x, y, r) end
    function ink:columns(x, cw, bottom, _grey, top) spot(x, bottom, 1) spot(x + cw, top(x + cw / 2), 1) end
    assert(ink.w > 0 and ink.h > 0, "a picture with no room")
    draw(ink)
    return box(w, h)
end } end
local Dates = require("lumina.data.dates")
local _ = require("lumina.i18n")
package.preload["lumina.ui.home_kit"] = function()
    local Kit = { U = U, PANEL = 0xEE, TRACK_GREY = 0xC4, duration = Dates.duration, statsSignature = function() return "x" end }
    function Kit.text(str, size, o) return text(str, size, { max_width = o and o.max_width, color = o and o.color }) end
    function Kit.fit(str, sizes, w) for _i, s in ipairs(sizes) do local t = text(str, s) if t:getSize().w <= w then return t end end return text(str, sizes[#sizes], { max_width = w }) end
    function Kit.titleLine(str, sizes, w) return Kit.fit(str, sizes, w) end
    function Kit.title(str, tries, w) return box(w, tries[1][2] * tries[1][1] * 2.6, { text = str, size = tries[1][1] }) end
    function Kit.days(n) return string.format(n == 1 and _("%d day") or _("%d days"), n) end
    function Kit.nothing(w, h) return Kit.message(w, h, "Nothing to show yet.") end
    function Kit.message(w, h, message) seen[#seen + 1] = { item = text(message, 14), x = 0, y = 0, w = 0, h = 0 } return box(w, h, { message = message }) end
    function Kit.edge(w, h) return box(w, h) end
    function Kit.icon(_name, size) return box(size, size) end
    return Kit
end
package.preload["lumina.ui.home_clock"] = function() return { dateText = function(pattern, ts) return (Dates.format(pattern, ts):gsub("%s+", " "):gsub(" de (%u)", function(c) return " de " .. c:lower() end)) end } end
package.preload["lumina.ui.group_progress"] = function() return { words = function(p, n) return string.format(_("%d of %d read"), p.read, n) end } end
package.preload["lumina.data.reading_time"] = function() return { text = function(s) return s and Dates.duration(s) end } end
package.preload["lumina.data.home_picks"] = function() return {
    running = function(lib) return lib.run end, toRead = function(lib) return lib.left end,
    time = function(lib, books) for _i, b in ipairs(books) do b.seconds = lib.next_left end end,
} end
local metas = {}
package.preload["lumina.ui.library_shelf"] = function() return { bookMeta = function(file) return metas[file] end } end
local series_card = "volumes"
package.preload["lumina.data.prefs"] = function() return { choice = function(name) assert(name == "series_card") return series_card end, cornerLook = function() return "small" end } end

local stats = {}
package.preload["lumina.data.stats"] = function() return {
    exists = function() return stats.none ~= true end, heatmap = function() return stats.by_day and { by_day = stats.by_day } or nil end,
    streaks = function() return stats.streak end, records = function() return stats.records end,
} end
local NOW = os.time{ year = 2026, month = 12, day = 28, hour = 20 }
local real_time, real_date = os.time, os.date
os.time = function(t) return t and real_time(t) or NOW end
os.date = function(f, t) return real_date(f, t or NOW) end
local function noon(y, m, d) return real_time{ year = y, month = m, day = d, hour = 12 } end

local Series, Month, Streak = require("lumina.ui.home_series"), require("lumina.ui.home_month"), require("lumina.ui.home_streak")

-- ── The sizes: beside another card, alone, a low one, a tall one, a pair on a screen lying down, and with the marks inside ──
local function shape(w, h, more)
    local o = { w = U(w - 28), h = U(h - 28), edge = { x = U(14), y = U(14), w = U(w), h = U(h) } }
    for k, v in pairs(more or {}) do o[k] = v end
    return o
end
local SIZES = { half = shape(265, 198), wide = shape(544, 198), low = shape(544, 128), tall = shape(544, 390), lying = shape(388, 206),
    small = shape(222, 168), marks = shape(265, 198, { pager_w = U(45) }), marks_wide = shape(544, 198, { pager_w = U(45) }), narrow = shape(400, 128),
    -- (with two or three other cards beside it, standing and lying down, on a large and on a small screen)
    quarter = shape(265, 94, { size = "small" }), quarter_marks = shape(265, 100, { size = "small" }), quarter_lying = shape(388, 98, { size = "small" }), quarter_low = shape(222, 80, { size = "small" }),
    third = shape(173, 198, { size = "tall" }), third_marks = shape(173, 211, { size = "tall" }), third_lying = shape(254, 206, { size = "tall" }), third_low = shape(145, 168, { size = "tall" }) }

local said
local function build(Card, size, pick)
    card, seen = {}, {}
    for k, v in pairs(SIZES[size]) do card[k] = v end
    card.pick = pick
    local widget, _pending, spots = Card.build(card)
    assert(widget, "no card")
    said = {}
    for _i, p in ipairs(seen) do
        local str = p.item.text
        if str then
            said[#said + 1] = str
            for _j, bad in ipairs(str:find("^%d*%%$") and {} or { "nan", "inf", "nil", "%%", "%-%d", "  " }) do assert(not str:lower():find(bad) or str:find("infin") or bad == "  " and str:find("  ·  ", 1, true), size .. ": " .. str) end
            assert(not p.item.cut or pick and str:find(pick.name, 1, true) or size == "narrow", size .. ", " .. language .. ": cut: " .. str)
            -- (dark letters on the light grey of the card: at night the whole screen is turned round, and it is as much)
            assert((p.item.color or 0) <= 0x55, "letters too light: " .. str)
        end
    end
    for i, a in ipairs(seen) do
        for j = i + 1, #seen do
            local b = seen[j]
            if a.item.getBaseline and b.item.getBaseline then
                local ya, yb = a.y + a.item:getBaseline(), b.y + b.item:getBaseline()
                -- (from the line they stand on up to the top of a capital letter)
                assert(ya <= yb - 1.4 * b.item.size or yb <= ya - 1.4 * a.item.size or a.x + a.w <= b.x or b.x + b.w <= a.x,
                    size .. ": one over the other: " .. a.item.text .. " and " .. b.item.text)
            end
        end
    end
    return widget, spots
end
local function has(...)
    local all = "|" .. table.concat(said, "|") .. "|"
    for _i, s in ipairs({ ... }) do assert(all:find("|" .. s .. "|", 1, true), s .. " is not in " .. all) end
end
local function hasnt(part) local all = table.concat(said, "|") assert(not all:find(part, 1, true), part .. " is in " .. all) end
local function covers() local out = {} for _i, p in ipairs(seen) do if p.item.cover then out[#out + 1] = p.item.cover end end return table.concat(out, " ") end
local function everywhere(what)
    for _i, lang in ipairs({ "en", "pt_BR", "es" }) do
        for _j, dark in ipairs({ false, true }) do
            language, night = lang, dark
            for size in pairs(SIZES) do what(size) end
        end
    end
    language, night = "en", false
end

-- ── This month ──
local function month(this, before)
    local by = {}
    for d = 1, 28 do by[("2026-12-%02d"):format(d)] = this end
    for d = 1, 30 do by[("2026-11-%02d"):format(d)] = before end
    stats = { by_day = by }
end
month(1800, 1200)
everywhere(function(size) build(Month, size) end)
build(Month, "half") has("December", "+4 h 40 min", "All of November: 10 h", "14", "h")
build(Month, "wide") has("December", "14 h", "+4 h 40 min", "compared with November 28", "All of November: 10 h")
language = "pt_BR" build(Month, "wide") has("Dezembro", "14 h", "do que em 28 de novembro", "Novembro inteiro: 10 h")
build(Month, "half") has("Dezembro", "Novembro inteiro: 10 h")
language = "es" build(Month, "wide") has("Diciembre", "que el 28 de noviembre", "Todo noviembre: 10 h")
language = "en"
month(24600, 15000) everywhere(function(size) build(Month, size) end)      -- as wide as the hours get
month(1200, 1800) everywhere(function(size) build(Month, size) end)
build(Month, "wide") has("\u{2212}\u{200A}4 h 40 min")
month(1800, nil) everywhere(function(size) build(Month, size) end)      -- nothing the month before: nothing is compared
build(Month, "wide") has("14 h", "28 days read") hasnt("+") hasnt("compared") hasnt("November")
build(Month, "half") has("28 days read") hasnt("+")
month(nil, 1800) everywhere(function(size) build(Month, size) end)      -- nothing this month yet
build(Month, "wide") has("0 min", "All of November: 15 h") hasnt("\u{2212}")
month(1800, 1800) build(Month, "wide") hasnt("+") hasnt("compared")      -- the same in both
stats = { by_day = { ["2026-12-28"] = 40 } } build(Month, "wide") has("< 1 min", "1 day read")
stats = { by_day = { ["2026-12-01"] = 3600 * 700, ["2026-11-01"] = 60 } } everywhere(function(size) build(Month, size) end)
stats = { by_day = { ["2025-12-05"] = 5000 } } assert(build(Month, "half").message == "No reading in this month.")      -- only long ago
stats = { by_day = {} } assert(build(Month, "wide").message == "No reading in this month.")
for _i, none in ipairs({ { none = true }, {} }) do stats = none assert(build(Month, "wide").message == "Nothing to show yet.") assert(Month.line()) end

-- ── Streak and records ──
local BEST = { day = { ts = NOW, seconds = 5220 }, month = { ts = NOW, seconds = 72480 }, streak = {} }
local function streak(current, longest, from, to, records) stats = { streak = { current = current, longest = longest, from = from, to = to }, records = records or BEST } end
streak(8, 38, noon(2026, 7, 24), noon(2026, 8, 30))
everywhere(function(size) build(Streak, size) end)
build(Streak, "half") has("Days in a row", "8", "Record", "38 days", "24 Jul – 30 Aug", "30 days to your record")
build(Streak, "wide") has("8", "Longest streak", "38 days", "Most in one day", "1 h 27 min", "Most in one month", "20 h 8 min")
language = "pt_BR" build(Streak, "half") has("Dias seguidos de leitura", "Recorde", "38 dias", "24 jul – 30 ago", "Faltam 30 dias para o recorde")
build(Streak, "wide") has("Dia com mais leitura", "Mês com mais leitura", "Maior sequência")
language = "es" build(Streak, "half") has("Días seguidos de lectura", "Récord", "38 días", "24 jul – 30 ago", "Faltan 30 días para el récord")
language = "en"
streak(37, 38, noon(2026, 7, 24), noon(2026, 8, 30)) build(Streak, "half") has("1 day to your record")
streak(0, 38, noon(2026, 7, 24), noon(2026, 8, 30)) everywhere(function(size) build(Streak, size) end)      -- none is running
build(Streak, "half") has("0", "38 days", "Read today to start again") hasnt("to your record")
streak(28, 28, noon(2026, 12, 1), noon(2026, 12, 28)) build(Streak, "half") has("It is your longest streak")
streak(27, 27, noon(2026, 12, 1), noon(2026, 12, 27)) build(Streak, "half") has("It is your longest streak")      -- (not read today yet)
streak(5, 5, noon(2026, 3, 1), noon(2026, 3, 5)) build(Streak, "half") has("As long as your record")
streak(1, 1, noon(2026, 12, 28), noon(2026, 12, 28)) build(Streak, "half") has("1 day", "28 Dec", "It is your longest streak")
streak(123, 1365, noon(2021, 11, 24), noon(2025, 8, 19)) everywhere(function(size) build(Streak, size) end)
build(Streak, "half") has("24 Nov 2021 – 19 Aug 2025")      -- (the years, when it was not in this one)
stats = { streak = { current = 2, longest = 4 } } everywhere(function(size) build(Streak, size) end)      -- no dates, and no other records
build(Streak, "half") has("2 days to your record") hasnt("–")
build(Streak, "wide") has("Longest streak") hasnt("Most in one")
for _i, none in ipairs({ { none = true }, {}, { streak = { current = 0, longest = 0 } } }) do
    stats = none
    assert(build(Streak, "half").message == "Nothing to show yet.") assert(Streak.line())
end

-- ── Series being read ──
local function series(n, at, o)
    o = o or {}
    local v = {}
    for i = 1, n do v[i] = { file = "v" .. i, status = i < at and "finished" or i == at and not o.next and "reading" or "unread", percent = i == at and 0.35 or nil, series_index = o.index and o.index(i) or i } end
    return Series.pick({ run = { name = o.name or "Foundation", volumes = v, at = at, read = at - 1, book = v[at], percent = not o.next and 0.35 or nil,
        next = v[o.next and at or at + 1] }, left = o.left, next_left = o.next_left })
end
local pick = series(3, 2, { left = 21600 })
everywhere(function(size) build(Series, size, pick) end)
build(Series, "half", pick) has("Foundation", "Volume 2 of 3", "6 h left") assert(covers() == "v1 v2 v3", covers())
build(Series, "wide", pick) has("Series being read", "Foundation", "Volume 2 of 3", "6 h left")
language = "pt_BR" build(Series, "wide", pick) has("Série em andamento", "Volume 2 de 3", "Faltam 6 h")
build(Series, "half", pick) has("faltam 6 h")
language = "es" build(Series, "wide", pick) has("Serie en curso", "Volumen 2 de 3", "Quedan 6 h")
language = "en"
for n = 2, 14 do      -- any number of volumes, at any of them: the one that is being read always shows
    for at = 1, n do
        local p = series(n, at)
        for _i, size in ipairs({ "half", "wide", "low", "tall", "lying", "small" }) do
            build(Series, size, p)
            assert((" " .. covers() .. " "):find(" v" .. at .. " ", 1, true), size .. ": " .. at .. " of " .. n .. " is not in " .. covers())
        end
    end
end
build(Series, "half", series(3, 2)) has("Volume 2 of 3", "1 of 3 read") hasnt("left")      -- it cannot be told how long it takes
build(Series, "half", series(3, 2, { next = true, left = 7200 })) has("Volume 2 of 3", "2 h left")      -- between two volumes
build(Series, "half", series(3, 2, { index = function(i) return i + 0.5 end })) has("Volume 2.5")      -- volumes that are not here
hasnt(" of 3|")
pick = series(4, 2, { name = "The Chronicles of the Slayer of Kings and Other Stories of the Four Corners of Civilization", left = 360000 })
everywhere(function(size) build(Series, size, pick) end)
assert(Series.pick({}) == nil, "with no series there is no card")

-- Each cover is a place of its own for the finger, over that cover and nothing of another one; the rest is of the whole card.
for n = 2, 9 do
    for size in pairs(SIZES) do
        local p = series(n, math.ceil(n / 2))
        local _card, spots = build(Series, size, p)
        assert(p.file == p.book.file and p.only_next == false)
        local drawn = {}
        for _i, s in ipairs(seen) do if s.item.cover then drawn[#drawn + 1] = s end end
        assert(#spots == #drawn, size .. ": a place for each cover")
        for i, spot in ipairs(spots) do
            local c = drawn[i]
            assert(spot.file == c.item.cover and spot.x <= c.x and spot.y <= c.y and spot.x + spot.w >= c.x + c.w and spot.y + spot.h >= c.y + c.h, size .. ": the place of " .. spot.file)
            assert(i == 1 or spots[i - 1].x + spots[i - 1].w <= spot.x + 1, size .. ": one over the other")
        end
    end
end

-- ── The other switch: only the volume that comes next ──
series_card = "next"
metas.v3 = { title = "Second Foundation", authors = { "Isaac Asimov" }, series = "Foundation", series_index = 3 }
pick = series(4, 2, { left = 21600, next_left = 7200 })
assert(pick.only_next and pick.file == "v3" and pick.seconds == 7200, "the one after the one that is being read, and its own time")
everywhere(function(size)
    local _card, spots = build(Series, size, pick)
    assert(spots == nil and covers() == "v3", size .. ": its cover alone, and not " .. covers())
end)
build(Series, "half", pick) has("Read next", "Second Foundation", "volume 3", "2 h") hasnt("1 of")
build(Series, "wide", pick) has("Read next", "Second Foundation")
language = "pt_BR" build(Series, "half", pick) has("A seguir", "volume 3") language = "es" build(Series, "half", pick) has("A continuación") language = "en"
build(Series, "half", series(4, 2)) hasnt("min") has("Second Foundation")      -- nobody knows how long it takes
pick = series(3, 3, { next = true }) assert(pick.only_next and pick.file == "v3")      -- between two volumes: the one that waits
pick = series(3, 3, { left = 600 }) assert(not pick.only_next and pick.file == "v3" and pick.next == nil)      -- the last one: the covers
build(Series, "half", pick) has("Volume 3 of 3") assert(covers() == "v1 v2 v3")
pick = series(3, 1) assert(pick.file == "v2")      -- (a file that says nothing about itself: its name)
build(Series, "half", pick) has("Read next")
assert(Series.pick({}) == nil, "with no series there is no card")
seen = {} assert(Series.line(series(4, 2), U(58), U(300)):getSize().w <= U(300) + 1)
series_card, pick = "volumes", series(4, 2)

-- ── The other cards, with two or three beside them ──
local days
package.preload["lumina.ui.charts"] = function() return {
    dial = function(size) return box(size, size) end, bars = function(w, h) return box(w, h) end,
    days = function(w, h, m) days = m return box(w, h) end,
} end
local plan, year, how
package.preload["lumina.data.clock"] = function() return { expand = Dates.format, timeText = function() return "20:34" end } end
package.preload["lumina.data.current_book"] = function() return { get = function() return {} end } end
package.preload["lumina.data.book_end"] = function() return { plan = function() return plan end } end
package.preload["lumina.ui.home_goal"] = function() return { booksThisYear = function() return year end } end
package.preload["lumina.ui.home_current"] = function() return { state = function() return how end, pageText = function(_o, words) return string.format(words, 764, 1234) end } end
local Fresh, Finish, Year = require("lumina.ui.home_fresh"), require("lumina.ui.home_finish"), require("lumina.ui.home_year")
local LITTLE = { "quarter", "quarter_marks", "quarter_lying", "quarter_low", "third", "third_marks", "third_lying", "third_low" }
-- (a book has a name as long as it wants: that one can be cut, and so can what goes with it on a line)
local LONG = "The Strange Case of Doctor Jekyll and Mister Hyde and Other Extraordinary Stories"
local function little(what, more)
    for _i, lang in ipairs({ "es", "pt_BR", "en" }) do
        language = lang
        for _j, size in ipairs(LITTLE) do build({ build = function(o) o.x, o.y = o.edge.x, o.edge.y for k, v in pairs(more or {}) do o[k] = v end return what(o) end }, size, { name = LONG }) end
    end
end
local function goal(seconds, run) return function(o) return Fresh.goal(o, { seconds = seconds, goal = 3600, streak = run }) end end
little(goal(0, 8)) has("Still to go", "1 h", "8")
little(goal(2280, 0)) has("22 min") hasnt("0 days")      -- no days in a row: nothing about them
little(goal(3600, 1234)) has("Goal reached", "1234") hasnt("+")
little(goal(9000, 8)) has("Goal reached", "+1 h 30 min")
local function week(seconds, before)
    local wk = { seconds = seconds, prev_seconds = before, buckets = {} }
    for i = 1, 7 do wk.buckets[i] = { seconds = seconds / 7, label = "M", current = i == 7 } end
    return function(o) return Fresh.week(o, wk, 3600) end
end
little(week(13620, 10680)) has("Last 7 days", "3", "h", "47", "min")
little(week(0, 0)) little(week(3600 * 140, 60))
local function calendar(o) return Fresh.calendar(o, 1800) end
month(1800, 1200) little(calendar) has("28 days")
build({ build = calendar }, "quarter") has("28", "days read", "in December", "S", "M")
-- (two weeks, the last one with today in it, and the days of the month after it when they are over)
assert(#days.days == 14 and days.days[1].number == 20 and days.days[9].today and days.days[9].number == 28 and days.days[14].number == 2
    and days.days[10].future and not days.days[9].future and days.days[1].seconds == 1800 and days.shift == 0, "this week and the one before")
stats = {} little(calendar) stats = { by_day = { ["2026-12-01"] = 60 } } build({ build = calendar }, "quarter") has("1", "day read")
metas.q = { title = "Dom Casmurro", authors = { "Machado de Assis" } }
local function quote(words) return function(o) o.highlight = { file = "q", text = words } return Fresh.quote(o) end end
little(quote("Eyes like the tide.")) has("Dom Casmurro", "Machado de Assis")
metas.q = { title = LONG } little(quote("One word.")) metas.q = { title = "Dom Casmurro" } little(quote("One word.")) has("Dom Casmurro")
little(Fresh.clock) has("20:34", "Monday", "December 28") build({ build = Fresh.clock }, "quarter") has("20:34", "Monday, December 28")
local function going(n, title) return { state = "going", days = n, date = NOW + n * 86400, left = 18960, title = title or "Dracula", pace = 2280,
    points = { { day = 0, part = 0 }, { day = 5, part = 0.2 }, { day = 9, part = 0.62 } }, total = 9 + math.max(n, 1) } end
for _i, n in ipairs({ 0, 1, 8, 330 }) do
    for _j, title in ipairs({ "Dracula", LONG }) do
        plan = going(n, title)
        little(Finish.build) has("5 h 16 min left", n == 0 and "today" or n == 1 and "tomorrow" or n == 8 and "January 5" or "November 23 2027")
        language = "es" build(Finish, "third_low") if n == 330 then has("dentro de 330 días") end language = "en"      -- (the day of the week has no room)
        build(Finish, "third")
        if title == LONG then hasnt(LONG) end      -- (it has no room for it: "You finish on")
        build(Finish, "quarter") if n > 1 then has(("in %d days"):format(n)) end
    end
end
plan = { state = "done", date = NOW - 9 * 86400, spent = 32400, days = 14, title = "Dracula" }
little(Finish.build) has("December 19", "Saturday", "9 h of reading") build(Finish, "quarter") has("You finished Dracula on", "December 19", "Saturday")
plan = { state = "onhold", date = NOW - 9 * 86400, left = 18960, title = LONG } little(Finish.build) has("On hold", "Last read on December 19", "5 h 16 min left")
plan = { state = "done", spent = 0, days = 1, title = "Dracula" } little(Finish.build) has("Finished", "Dracula")      -- (nobody knows when)
for _i, c in ipairs({ { 0, 12, "12 books to go" }, { 11, 12, "1 book to go" }, { 12, 12, "Goal reached" }, { 115, 100, "Goal reached" }, { 3, 4, "1 book to go" } }) do
    year = { year = 2026, goal = c[2], list = {} }
    for i = 1, c[1] do year.list[i] = { file = "b" .. i, last = NOW } end
    little(Year.build) build(Year, "quarter") has(c[3], "books in 2026", tostring(c[2]))
    assert(covers() == (c[1] == 0 and "" or c[1] == 1 and "b1" or "b2 b1"), "the last two: " .. covers())
    build(Year, "third") has("books in 2026") assert(select(2, covers():gsub("b", "")) == math.min(6, c[1]), covers())
end
for _i, c in ipairs({ { "62%", { pct = 0.62, seconds_left = 18960 } }, { "62%", { pct = 0.62 } }, { "Not read", { pct = 0 } }, { "On hold", { pct = 0.62, onhold = true } },
    { "Read", { pct = 1, done = true } }, { "Read", { pct = 1, done = true, next_title = LONG } } }) do
    how = c[1]
    for _j, title in ipairs({ "Dracula", LONG }) do
        c[2].file, c[2].title = "v1", title
        little(Fresh.book, c[2])
        assert(covers() == "v1")
        for _k, size in ipairs(LITTLE) do      -- the finger on the cover finds it where it is drawn
            build({ build = function(o) o.x, o.y = o.edge.x, o.edge.y for k, v in pairs(c[2]) do o[k] = v end local w, at = Fresh.book(o) o.at = at return w end }, size, { name = LONG })
            local cover for _l, s in ipairs(seen) do if s.item.cover then cover = s end end
            local at = card.at.cover
            assert(card.at.whole and at.x == card.x + cover.x and at.y == card.y + cover.y and at.w == cover.w and at.h == cover.h, size .. ": the cover for the finger")
        end
    end
end

-- ── The two books opened before it, on the card of the current book ──
local Recent = require("lumina.ui.home_recent")
local EVERY = { "half", "small", "marks", "lying" } for _i, size in ipairs(LITTLE) do EVERY[#EVERY + 1] = size end
local function withOthers(make, size, book, n)
    local o = {}
    for k, v in pairs(book) do o[k] = v end
    o.others = { { file = "b1", part = 0.35 }, n == 2 and { file = "b2", part = 0 } or nil }
    build({ build = function(c) c.x, c.y = c.edge.x, c.edge.y for k, v in pairs(o) do c[k] = v end local w, hits = make(c) c.at = hits return w end }, size, { name = LONG })
    local drawn, at = {}, card.at
    for _i, s in ipairs(seen) do if s.item.cover then drawn[s.item.cover] = s end end
    local main = drawn.v1
    assert(main and #at.others == n, size .. ": " .. n .. " books and the one that is being read")
    local of_main = { x = card.x + main.x, y = card.y + main.y, w = main.w, h = main.h }
    for i, other in ipairs(at.others) do
        local c, r = drawn["b" .. i], other.rect
        assert(other.file == "b" .. i and c.w < main.w, size .. ": in their order, and smaller than it")
        assert(c.w >= U(20), size .. ": a cover that can be seen: " .. c.w)
        assert(r.x <= card.x + c.x and r.y <= card.y + c.y and r.x + r.w >= card.x + c.x + c.w and r.y + r.h >= card.y + c.y + c.h, size .. ": the finger on its cover")
        for _j, b in ipairs({ of_main, at.others[i - 1] and at.others[i - 1].rect }) do
            assert(b.x + b.w <= r.x + 1 or b.y + b.h <= r.y + 1, size .. ": the finger finds only one of them")
        end
        -- (no text runs under a cover)
        for _j, s in ipairs(seen) do
            if s.item.getBaseline then
                local base = s.y + s.item:getBaseline()
                assert(s.x + s.w <= c.x or s.x >= c.x + c.w or base <= c.y or base - 1.4 * s.item.size >= c.y + c.h, size .. ": " .. s.item.text .. " over a cover")
            end
        end
    end
    return drawn
end
for _i, c in ipairs({ { "62%", { pct = 0.62, seconds_left = 18960 } }, { "Not read", { pct = 0 } }, { "Read", { pct = 1, done = true, next_title = LONG } } }) do
    how = c[1]
    for _j, title in ipairs({ "Dracula", LONG }) do
        c[2].file, c[2].title = "v1", title
        for _k, size in ipairs(EVERY) do
            local one, two = withOthers(Fresh.book, size, c[2], 1), withOthers(Fresh.book, size, c[2], 2)
            assert(one.b1.w == two.b1.w, size .. ": one alone is as large as with the other")
            if c[2].next_title then assert(table.concat(said, "|"):find(size:find("^third") and "Next: " or "Up next|" .. LONG, 1, true), size .. ": it says what a tap opens") end
        end
    end
end
-- (the cover beside the text, and the compact one: the same card, narrower, with them at its right)
for _i, size in ipairs({ "wide", "low", "narrow", "marks_wide" }) do
    for n = 1, 2 do
        local given
        withOthers(function(o) return Recent.beside(o, function(m)
            given = m
            assert(m.others == nil and m.pager_w == nil, "the card inside knows nothing of them")
            return box(m.w, m.h, { cover = "v1" }), { cover = { x = m.x, y = m.y, w = m.w, h = m.h } }
        end) end, size, { file = "v1", title = "Dracula" }, n)
        assert(given.w > SIZES[size].w * 0.5 and given.h == SIZES[size].h and given.title == "Dracula", size .. ": most of it is still of the book")
    end
end

-- ── Or one at a time, with a swipe ──
for n = 2, 3 do
    for at = 1, n do
        local on, back = Recent.turn(n, at, 1), Recent.turn(n, at, -1)
        assert(on == (at == n and 1 or at + 1) and Recent.turn(n, on, -1) == at and Recent.turn(n, back, 1) == at, "after the last one, the first")
        for _i, w in ipairs({ 110, 160, 240, 380 }) do      -- (the covers of the small cards and of the big ones)
            local cover = { x = -28, y = 9, w = w, h = math.floor(w * 1.5) }
            local given = box(500, 300)
            local card = Recent.marked(given, n, at, cover)
            local marks, black, x, y = card[2], 0, 1000, 1000
            assert(card[1] == given and card:getSize().w == 500)
            local off, s = marks.overlap_offset, marks:getSize()
            assert(off[1] >= cover.x and off[1] + s.w <= cover.x + w and off[2] >= cover.y and off[2] + s.h <= cover.y + cover.h, "the marks are on the cover")
            local dots = {}
            marks:paintTo({ paintRoundedRect = function(_, px, py, pw, ph, color, r)
                assert(px >= x and py >= y and px + pw <= x + s.w and py + ph <= y + s.h and 2 * r <= pw + 1, "a mark out of its seal")
                if pw < s.w / 2 then dots[#dots + 1] = { x = px, w = pw, color = color } end
            end }, x, y)
            assert(#dots == n, "a mark for each book")
            for i, d in ipairs(dots) do
                black = black + (d.color == 0 and 1 or 0)
                assert((d.color == 0) == (i == at), "the black one is the one that shows")
                assert(i == 1 or dots[i - 1].x + dots[i - 1].w < d.x, "one over the other")
            end
            assert(black == 1)
        end
    end
end

-- ── In one line ──
for _i, lang in ipairs({ "en", "pt_BR", "es" }) do
    language = lang
    month(1800, 1200) assert(Month.line():getSize().w < U(240))
    streak(8, 38) assert(Streak.line():getSize().w < U(240))
    seen = {} assert(Series.line(pick, U(58), U(300)):getSize().w <= U(300) + 1)
end
print("ok")
