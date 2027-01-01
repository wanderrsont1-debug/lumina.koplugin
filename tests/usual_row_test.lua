-- Run from the plugin folder: luajit tests/usual_row_test.lua
-- The usual rows of the lists (ui/usual_row.lua): what they tell of a book, and that nothing goes out of the row or over another
-- thing, whatever its size.
package.path = "./?.lua;" .. package.path
local scale, tall = 1, 1.36        -- px in a dp; the height of a line, of the size of its letters
package.preload["device"] = function() return { screen = { scaleBySize = function(_, n) return math.floor(n * scale + 0.5) end } } end
package.preload["ui/geometry"] = function() return { new = function(_, o) return o end } end
local function class(size)
    local c = { new = function(_, o)
        if o.dimen then o.w, o.h = o.dimen.w, o.dimen.h end
        o.getSize, o.free = o.getSize or size, function() assert(not o.freed, "freed twice") o.freed = true end
        return o
    end }
    c.extend = function(_, base) return { new = function(_, o) for k, v in pairs(base) do if o[k] == nil then o[k] = v end end o.free = function() end
        o.getSize = function() return { w = o.w, h = o.h } end return o end } end
    return c
end
local function letters(s) return #(s:gsub("[\128-\191]", "")) end
package.preload["ui/widget/widget"] = function() return class() end
package.preload["ui/widget/container/framecontainer"] = function()
    return class(function(o) local s = o[1]:getSize() return { w = s.w + o.padding_left + o.padding_right, h = s.h + o.padding_top + o.padding_bottom } end)
end
package.preload["ui/widget/horizontalgroup"] = function()
    return class(function(o) local w, h = 0, 0 for _i, c in ipairs(o) do local s = c:getSize() w, h = w + s.w, math.max(h, s.h) end return { w = w, h = h } end)
end
package.preload["ui/widget/verticalgroup"] = function()
    return class(function(o) local w, h = 0, 0 for _i, c in ipairs(o) do local s = c:getSize() w, h = math.max(w, s.w), h + s.h end return { w = w, h = h } end)
end
package.preload["ui/widget/horizontalspan"] = function() return class(function(o) return { w = o.width, h = 0 } end) end
package.preload["ui/widget/verticalspan"] = function() return class(function(o) return { w = 0, h = o.width } end) end
package.preload["ui/widget/container/leftcontainer"] = function() return class(function(o) return o.dimen end) end
package.preload["ui/widget/textwidget"] = function()
    return class(function(o) return { w = math.floor(math.min(o.max_width or 1e9, letters(o.text) * o.face.size * 0.5)), h = math.ceil(o.face.size * tall) } end)
end
package.preload["ui/widget/textboxwidget"] = function()
    local box = class(function(o)
        local one = math.ceil(o.face.size * (1 + o.line_height))
        return { w = o.width, h = math.min(#o.vertical_string_list, math.floor(o.height / one)) * one + math.max(0, math.ceil(o.face.size * tall) - one) }
    end)
    local new = box.new
    box.new = function(self, o)      -- (the lines it breaks into, by whole words)
        local fits, room = math.floor(o.width / (o.face.size * 0.5)), 0
        o.vertical_string_list = {}
        for word in o.text:gmatch("%S+") do
            local n = letters(word)
            if #o.vertical_string_list == 0 or n + 1 > room then
                for _i = 1, math.max(1, math.ceil(n / fits)) do table.insert(o.vertical_string_list, word) end
                room = fits - (n - 1) % fits - 1
            else room = room - n - 1 end
        end
        return new(self, o)
    end
    return box
end
package.preload["lumina.ui.group_card"] = function() return { named = function(mark, _size, w, make) local t = make(mark and w - 25 * scale or w) t.mark = mark return t end } end
package.preload["lumina.ui.group_progress"] = function()
    return { line = function(p, total, w) return require("ui/widget/textwidget"):new{ text = (p and p .. " of " or "") .. total, face = { size = 14 * scale }, max_width = w } end }
end
local function face(n) return { size = math.floor(n * scale + 0.5) } end
package.preload["lumina.ui.widgets"] = function() return { face = face, titleFace = face, secondaryFace = face } end
package.preload["ffi/blitbuffer"] = function() return { Color8 = function(grey) return grey end, COLOR_BLACK = 0 } end
package.preload["lumina.ui.pictures"] = function() return { paper = function() return 0xFF end, tone = function(n) return n end } end
package.preload["lumina.i18n"] = function() return function(s) return s end end
local usual, on_cover = true, false
package.preload["lumina.ui.book_state"] = function()
    return { usual = function() return usual end, look = function() return on_cover and "on_cover" or usual and "tags" or "signs" end, widget = function(st, w) return { state = st, text = "sign", getSize = function() return { w = math.min(w, 26 * scale), h = 26 * scale } end, free = function() end } end }
end
local filled
package.preload["lumina.data.reading_time"] = function()
    return { text = function(s) return s and math.floor(s / 3600 + 0.5) .. " h" or nil end,
        fill = function(list, _books, room) filled = { n = #list, room = room } for _i, e in ipairs(list) do e.length, e.length_approx, e.seconds = 200, true, 7200 end end }
end
package.preload["lumina.ui.canvas"] = function()
    return { of = function(w, h) return { w = w, h = h, put = function(self, widget, x, y)
        local s = widget:getSize() self[#self + 1] = { widget = widget, x = math.floor(x), y = math.floor(y), w = s.w, h = s.h } return s.w, s.h end } end,
        lineHeight = function(f) return math.ceil(f.size * tall) end }
end
local NOW = os.time{ year = 2026, month = 12, day = 25, hour = 15 }
local real_time, real_date = os.time, os.date
os.time = function(t) return t and real_time(t) or NOW end
os.date = function(f, t) return real_date(f, t or NOW) end
package.preload["datetime"] = function() return {} end
local hist = {}
package.preload["readhistory"] = function() return { hist = hist } end
local Row = require("lumina.ui.usual_row")

local function said(page)
    local out = {}
    for _i, p in ipairs(page) do
        local w = p.widget
        local function words(c)
            if c.text or not c[1] then return c.text or c.width and "  " or "bar" end
            local t = {} for j, k in ipairs(c) do t[j] = words(k) end return table.concat(t)
        end
        out[#out + 1] = words(w)
    end
    return table.concat(out, " | ")
end
local function check(want, got) assert(got == want, tostring(got) .. "   and not   " .. tostring(want)) end

-- ── What it tells ──
local function day(n) return NOW - n * 86400 end
local begun, new, comic = { file = "a", status = "reading", pages = 300 }, { file = "b", status = "unread", pages = 12 }, { file = "c", status = "finished" }
hist[1], hist[2], hist[3] = { file = "a", time = day(1) }, { file = "a", time = day(9) }, { file = "c", time = day(12) }
Row.fill({ begun, new, comic }, function() end)
check(2, filled.n) assert(filled.room and filled.room <= 0.5, "only the ones with no pages of their own are measured, and not for long")
Row.fill({ { file = "z" } })
assert(filled.n == 1 and filled.room < 0, "with no library, while someone is typing, no book is measured")
check("300 pages, opened yesterday", table.concat(Row.facts(begun, true), ", "))
check("about 200 pages", table.concat(Row.facts(new, false), ", "))
check("about 200 pages, opened 12 days ago", table.concat(Row.facts(comic, true), ", "))
check("", table.concat(Row.facts({ status = "unread" }, false), ", "))
local Dates = require("lumina.data.dates")
check("opened today", Dates.opened(real_time{ year = 2026, month = 12, day = 25, hour = 0, min = 5 }))
check("opened yesterday", Dates.opened(real_time{ year = 2026, month = 12, day = 24, hour = 23, min = 55 }))      -- (by the day, not by the hours)
check("opened 30 days ago", Dates.opened(day(30))) assert(not Dates.opened(day(31)):find("ago")) assert(Dates.opened(day(400)):find("2025"))

-- ── What it draws ──
local function build(o) local b = { w = 420, h = 120, title = "Dune", author = "Frank Herbert", series = "Dune", series_index = 2, facts = { "300 pages", "opened today" } } for k, v in pairs(o) do b[k] = v end return Row.build(b) end
check("40% | bar | 3 h left | Dune | Frank Herbert | Dune \194\183 2 | 300 pages  \194\183  opened today", said(build{ state = { pct = 0.4 }, left = 3 * 3600 }))
check("9 h | to read | Dune | Frank Herbert | Dune \194\183 2 | about 200 pages", said(build{ state = {}, time = 9 * 3600, facts = { "about 200 pages" } }))
check("Read | Dune | Frank Herbert | Dune \194\183 2 | 300 pages  \194\183  opened today", said(build{ state = { pct = 1, done = true }, left = 60 }))
check("20% | On hold | Dune", said(build{ state = { pct = 0.2, onhold = true }, left = 3600, author = false, series = false, facts = {} }))
check("2 h | Up next | Dune | x", said(build{ state = { next = true }, time = 7200, author = "x", series = false, facts = {} }))
check("9 h | 4 stars | Dune", said(build{ time = 9 * 3600, note = "4 stars", author = false, series = false, facts = {} }))
check("Not rated | Dune", said(build{ note = "Not rated", author = false, series = false, facts = {} }))
check("Dune | x", said(build{ author = "x", series = false, facts = false }))      -- (nothing is known: the text has the whole row)
usual = false
check("sign | 3 h left | Dune", said(build{ state = { pct = 0.4 }, left = 3 * 3600, author = false, series = false, facts = {} }))
check("9 h | to read | Dune", said(build{ state = {}, time = 9 * 3600, author = false, series = false, facts = {} })) usual = true
-- told on the cover: beside the text there is only the time
on_cover = true
check("3 h left | Dune", said(build{ state = { pct = 0.4 }, left = 3 * 3600, author = false, series = false, facts = {} }))
check("Dune", said(build{ state = { pct = 1, done = true }, left = 60, author = false, series = false, facts = {} }))
check("Dune", said(build{ state = { pct = 0.2, onhold = true }, left = 3600, author = false, series = false, facts = {} }))
check("2 h | to read | Dune", said(build{ state = { next = true }, time = 7200, author = false, series = false, facts = {} }))
check("9 h | to read | Dune", said(build{ state = {}, time = 9 * 3600, author = false, series = false, facts = {} }))
check("Dune | x | 3 h left", said(build{ w = 200, beside = true, state = { pct = 0.4 }, left = 3 * 3600, author = "x", series = false }))
check("Dune | x", said(build{ w = 200, beside = true, state = { pct = 1, done = true }, author = "x", series = false }))
on_cover = false
-- a low row: the series goes beside the author, then the pages go
check("40% | Dune | Frank Herbert  \194\183  Dune \194\183 2", said(build{ h = 46, state = { pct = 0.4 }, facts = { "300 pages" } }):gsub(" | bar", ""))

-- beside the index: in one line under the text, and the title has the whole width
local function beside(o) o.w, o.beside = o.w or 200, true return said(build(o)) end
check("Dune | Dune \194\183 2 | bar  40%  3 h left", beside{ state = { pct = 0.4 }, left = 3 * 3600, author = false })
check("Dune | x | 9 h  to read", beside{ time = 9 * 3600, author = "x", series = false })
check("Dune | x | Read", beside{ state = { pct = 1, done = true }, left = 60, author = "x", series = false })
check("Dune | x | On hold  20%", beside{ state = { pct = 0.2, onhold = true }, left = 60, author = "x", series = false })
check("Dune | x | Up next  2 h", beside{ state = { next = true }, time = 7200, author = "x", series = false })
check("Dune | x | 9 h  4 stars", beside{ time = 9 * 3600, note = "4 stars", author = "x", series = false })
check("Dune | x", beside{ author = "x", series = false })
check("Dune", beside{ h = 30, time = 9 * 3600, author = false, series = false })      -- (a very low row: only the title)
check("9 h | to read | Dune | x | 300 pages  \194\183  opened today", beside{ w = 420, time = 9 * 3600, author = "x", series = false })
usual = false check("Dune | x | sign  3 h left", beside{ state = { pct = 0.4 }, left = 3 * 3600, author = "x", series = false }) usual = true
-- the volumes of a series are told apart, whatever the width; and a long word is not broken in two
for w = 110, 420, 10 do for _i, h in ipairs({ 50, 80, 120 }) do for _j, side in ipairs({ true, false }) do
    local seen = {}
    for n = 1, 12 do
        local text = said(build{ w = w, h = h, beside = side, title = "Spy x Family: a family that was made up, Vol. " .. n, series = false, time = 3600 }):gsub("\u{00A0}", " ")      -- (the number stays beside its word)
        local title = text:match("S[^|]*Vol%. %d+") or text:match("S[^|]*\u{2026} ?%d+") or text      -- (only the number, in a narrow one)
        assert(title:find("%D" .. n .. "$") and not seen[title], w .. "x" .. h .. ": " .. text)
        seen[title] = true
    end
end end end
assert(build{ w = 130, beside = true, title = "Extraordinarily", series = false }[1].widget.face.size == 16)
assert(build{ w = 160, beside = true, title = "Extraordinarily", series = false }[1].widget.face.size == 18)

-- ── The author and the series ──
local function line(w, first, o)
    local t = Row.authorLine(o or { author = "Frank Herbert", series = "The Chronicles of Dune", series_index = 2 }, w, first)
    assert(t:getSize().w <= w, "too wide")
    if t.text then return t.text end
    local all = {} for i, c in ipairs(t) do all[i] = c.text end return table.concat(all)
end
check("Frank Herbert  \194\183  The Chronicles of Dune \194\183 2", line(400))
check("Frank Herbert  \194\183  The Chronicles of Dune \194\183 2", line(400, "series"))
check("Frank Herbert", line(200, "author"))
check("The Chronicles of Dune \194\183 2", line(200, "series"))
check("Frank Herbert", line(200, "series", { author = "Frank Herbert" }))

-- ── The groups ──
local function group(o) o.w, o.h, o.total = o.w or 300, o.h or 110, o.total or 3 return Row.group(o) end
local function lines(g) local out = {} for _i, c in ipairs(g[1]) do if c.text then out[#out + 1] = c.text end end return table.concat(out, " | ") end
check("Dune | Frank Herbert | 1 of 3", lines(group{ name = "Dune", author = "Frank Herbert", progress = 1 }))
check("Fantasy | 3", lines(group{ name = "Fantasy", mark = "wand" }))
check("Dune | Frank Herbert | 1 of 3", lines(group{ h = 64, name = "Dune", author = "Frank Herbert", progress = 1 }))      -- (held sideways)
check("Dune | 1 of 3", lines(group{ h = 46, name = "Dune", author = "Frank Herbert", progress = 1 }))
for _i, sc in ipairs({ 1, 1.33, 2.12 }) do for _j, tl in ipairs({ 1.2, 1.36, 1.5 }) do
    scale, tall = sc, tl
    for h = 48, 160, 8 do for _k, name in ipairs({ "It", ("A very long name "):rep(6) }) do for _l, author in ipairs({ false, "Somebody" }) do
        local g = group{ w = 260 * sc, h = h * sc, name = name, author = author or nil, progress = 2 }
        assert(g[1]:getSize().h <= h * sc + 3 * sc, "a group taller than its row: " .. h)
    end end end
end end
scale, tall = 1, 1.36

-- ── Nothing out of the row, nothing over another ──
local n = 0
local TITLES = { "It", "The Hitchhiker's Guide to the Galaxy", ("A very long title that never ends "):rep(4) }
local STATES = { {}, { pct = 0.07 }, { pct = 1, done = true }, { pct = 0.5, onhold = true }, { onhold = true }, { next = true } }
for _i, sc in ipairs({ 1, 1.33, 2.12 }) do
    scale = sc
    for _j, tl in ipairs({ 1.2, 1.36, 1.5 }) do
        tall = tl
        for _k, w in ipairs({ 150, 200, 300, 420, 700 }) do for _l, h in ipairs({ 44, 60, 76, 90, 116, 150 }) do
            for _m, title in ipairs(TITLES) do for _n, st in ipairs(STATES) do for _o, series in ipairs({ "", "Dune", "A series with quite a long name too" }) do for _p, side in ipairs({ false, true }) do
                local page = Row.build{ w = math.floor(w * sc), h = math.floor(h * sc), title = title, author = "Somebody With A Long Name", series = series ~= "" and series or nil,
                    series_index = 12.5, beside = side, facts = { "about 1200 pages", "opened 30 days ago" }, state = st, left = 40 * 3600, time = not st.pct and 36000 or nil }
                local slack = math.ceil(3 * sc)
                if not (side and w < 260) and not st.done and not st.next and not (st.onhold and not st.pct) then assert(page[1].widget.max_width == nil, "a figure is never cut") end
                for a, p in ipairs(page) do
                    local where = ("%s %dx%d at %.2f: %s"):format(title:sub(1, 8), w, h, sc, said(page))
                    assert(p.x >= 0 and p.x + p.w <= page.w + 1, "out at the side, " .. where)
                    assert(p.y >= -slack and p.y + p.h <= page.h + slack, "out over or under, " .. where)
                    for b = 1, a - 1 do
                        local q = page[b]
                        assert(p.x >= q.x + q.w or q.x >= p.x + p.w or p.y >= q.y + q.h - slack or q.y >= p.y + p.h - slack, "one over another, " .. where)
                    end
                    n = n + 1
                end
            end end end end
        end end
    end
end
assert(n > 10000, n)

-- In the orders by rating and by length a list says the stars or the pages of a book, on Home and in the Library.
local function note(sort, e) return { require("lumina.ui.usual_row").sortNote(sort, e) } end
assert(note("rating", { rating = 4 })[1] == "4 \u{2605}" and note("rating", {})[1] == "Not rated")
assert(note("longest", { length = 300 })[1] == "300 pages" and note("shortest", { length = 90, length_approx = true })[1] == "about 90 pages")
assert(note("shortest", {})[1] == nil and note("shortest", {})[2] == true, "not known: nothing, and not the time left either")
assert(note("author", { rating = 4 })[1] == nil and note(nil, { rating = 4 })[2] == false, "nothing in the other orders")
print("ok")
