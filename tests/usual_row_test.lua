-- Run from the plugin folder: luajit tests/usual_row_test.lua
-- The usual rows of the lists (ui/usual_row.lua): what they tell of a book, and that nothing goes out of the row or over another
-- thing, whatever its size.
package.path = "./?.lua;" .. package.path
local scale, tall = 1, 1.36        -- px in a dp; the height of a line, of the size of its letters
package.preload["device"] = function() return { screen = { scaleBySize = function(_, n) return math.floor(n * scale + 0.5) end } } end
package.preload["ui/geometry"] = function() return { new = function(_, o) return o end } end
local function class(size)
    local c = { new = function(_, o)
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
package.preload["ui/widget/textwidget"] = function()
    return class(function(o) return { w = math.floor(math.min(o.max_width or 1e9, letters(o.text) * o.face.size * 0.5)), h = math.ceil(o.face.size * tall) } end)
end
package.preload["ui/widget/textboxwidget"] = function()
    return class(function(o)
        local one = math.ceil(o.face.size * (1 + o.line_height))
        return { w = o.width, h = math.min(math.ceil(letters(o.text) * o.face.size * 0.5 / o.width), math.floor(o.height / one)) * one + math.max(0, math.ceil(o.face.size * tall) - one) }
    end)
end
local function face(n) return { size = math.floor(n * scale + 0.5) } end
package.preload["lumina.ui.widgets"] = function() return { face = face, titleFace = face, secondaryFace = face } end
package.preload["ffi/blitbuffer"] = function() return { Color8 = function(grey) return grey end, COLOR_BLACK = 0 } end
package.preload["lumina.ui.pictures"] = function() return { paper = function() return 0xFF end, tone = function(n) return n end } end
package.preload["lumina.i18n"] = function() return function(s) return s end end
local usual = true
package.preload["lumina.ui.book_state"] = function()
    return { usual = function() return usual end, widget = function(st, w) return { state = st, text = "sign", getSize = function() return { w = math.min(w, 26 * scale), h = 26 * scale } end, free = function() end } end }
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
        out[#out + 1] = w.text or w[1] and (function() local t = {} for _j, c in ipairs(w) do t[#t + 1] = c.text end return table.concat(t) end)() or "bar"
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
-- a low row: the series goes beside the author, then the pages go
check("40% | Dune | Frank Herbert  \194\183  Dune \194\183 2", said(build{ h = 46, state = { pct = 0.4 }, facts = { "300 pages" } }):gsub(" | bar", ""))

-- ── Nothing out of the row, nothing over another ──
local n = 0
local TITLES = { "It", "The Hitchhiker's Guide to the Galaxy", ("A very long title that never ends "):rep(4) }
local STATES = { {}, { pct = 0.07 }, { pct = 1, done = true }, { pct = 0.5, onhold = true }, { onhold = true }, { next = true } }
for _i, sc in ipairs({ 1, 1.33, 2.12 }) do
    scale = sc
    for _j, tl in ipairs({ 1.2, 1.36, 1.5 }) do
        tall = tl
        for _k, w in ipairs({ 150, 200, 300, 420, 700 }) do for _l, h in ipairs({ 44, 60, 76, 90, 116, 150 }) do
            for _m, title in ipairs(TITLES) do for _n, st in ipairs(STATES) do for _o, series in ipairs({ "", "Dune", "A series with quite a long name too" }) do
                local page = Row.build{ w = math.floor(w * sc), h = math.floor(h * sc), title = title, author = "Somebody With A Long Name", series = series ~= "" and series or nil,
                    series_index = 12.5, facts = { "about 1200 pages", "opened 30 days ago" }, state = st, left = 40 * 3600, time = not st.pct and 36000 or nil }
                local slack = math.ceil(3 * sc)
                if not st.done and not st.next and not (st.onhold and not st.pct) then assert(page[1].widget.max_width == nil, "a figure is never cut") end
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
            end end end
        end end
    end
end
assert(n > 10000, n)
print("ok")
