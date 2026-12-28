-- Run from the plugin folder: luajit tests/grid_timeline_test.lua
-- The drawing of the timeline (ui/grid_timeline.lua): how many fit, that nothing is over another thing or out of the page, what is
-- written of each book and folder, and where a tap reaches it.
package.path = "./?.lua;" .. package.path
local scale = 1
local function U(n) return math.ceil(n * scale) end
local ceil, floor = math.ceil, math.floor
local progress, put, texts = "under", nil, nil
local function note(kind, x, y, w, h, more) put[#put + 1] = { kind = kind, x = x, y = y, w = w, h = h, more = more } end
local function widget(kind, w, h, more) return { kind = kind, more = more, getSize = function() return { w = w, h = h } end, free = function() end } end
local class = {}
function class.extend(self, o) o = o or {} o.__index = o return setmetatable(o, { __index = self }) end
function class.new(self, o) return setmetatable(o or {}, self) end
local function letters(str) return select(2, str:gsub("[^\128-\191]", "")) end
package.preload["device"] = function() return { screen = { scaleBySize = function(_, n) return U(n) end } } end
package.preload["ffi/blitbuffer"] = function() return { Color8 = function(n) return n end, COLOR_WHITE = 255 } end
package.preload["ui/geometry"] = function() return { new = function(_, o) return o end } end
package.preload["ui/widget/widget"] = function() return class end
package.preload["ui/widget/textwidget"] = function() return { new = function(_, o)
    texts[#texts + 1] = o.text
    return widget("month", math.min(o.max_width, ceil(letters(o.text) * o.face.size * 0.58)), ceil(o.face.size * 1.36), o.text)
end } end
package.preload["lumina.i18n"] = function() return function(s) return s end end
package.preload["lumina.data.dates"] = function() return { inline = string.lower, format = function(f, t) return os.date(f, t) .. "." end } end
package.preload["lumina.data.prefs"] = function() return { progressLook = function() return progress end } end
package.preload["lumina.ui.group_card"] = function() return { build = function(name, _c, _f, w, h) return widget("cover", w, h, name) end } end
package.preload["lumina.ui.group_progress"] = function() return { words = function(p, total)
    if type(total) == "string" then return total end
    return p and p.read .. " of " .. total .. " read" or total .. " books"
end } end
package.preload["lumina.ui.widgets"] = function() return { face = function(n) return { size = U(n) } end, titleFace = function(n) return { size = U(n) } end } end
local dots = {}
package.preload["lumina.ui.marks"] = function() return { disc = function(_bb, _x, _y, r, grey) dots[#dots + 1] = { r = r, grey = grey } end } end
package.preload["lumina.ui.pin_mark"] = function() return { over = function(card) card.pinned = true return card end } end
package.preload["lumina.ui.volume_title"] = function() return { SPREAD = 0.1, box = function(title, face, w, lines, side)
    texts[#texts + 1] = title
    local n = math.max(1, math.min(lines, ceil(letters(title) * face.size * 0.55 / w)))
    return widget("title", w, n * ceil(1.1 * face.size) + 1, { side = side, lines = lines })
end } end
local covers
package.preload["lumina.ui.rounded"] = function() return { cover = function(file, w, h) covers[#covers + 1] = { file = file } return widget("cover", w, h, file) end } end
package.preload["lumina.ui.cover_badge"] = function() return { Overlay = { new = function(_, o) return widget("mark", o.w, o.h, o) end } } end
local frame
package.preload["lumina.ui.home_pages"] = function() return { frame = function(w, h) return frame(w, h) end } end
local GridTimeline = require("lumina.ui.grid_timeline")

function frame(w, h)
    local f = { w = w, h = h, page = {} }
    function f.page.put(_self, item, x, y)
        local s = item:getSize()
        note(item.kind or (item.size and "dot") or "dashes", floor(x), floor(y), s.w, s.h, item.kind and item.more or item)
        return s.w, s.h
    end
    function f.page.box(_self, x, y, w0, h0, grey, r) note(r and "pill" or w0 == U(3) and "line" or "arm", floor(x), floor(y), floor(w0), floor(h0), grey) end
    function f.wholeWords(_self, _text, size) return size end
    function f.text(_self, str, size, o)
        texts[#texts + 1] = str
        return widget("words", math.min(o.max_width or 1e9, ceil(letters(str) * U(size) * 0.55)), ceil(U(size) * 1.36), str)
    end
    return f
end
local function draw(w, h, things, o)
    local m = GridTimeline.measure(w, h, o or {})
    if not m then return nil end
    put, texts, covers, dots = {}, {}, {}, {}
    if type(things) == "function" then things = things(m.n) end
    local _page, places = GridTimeline.draw(w, h, things, m, 24)
    return m, places, things
end
local function all(kind) local out = {} for _i, p in ipairs(put) do if p.kind == kind then out[#out + 1] = p end end return out end
local function written(what) for _i, s in ipairs(texts) do if s == what then return true end end return false end
local function check(want, got, what) assert(got == want, (what or "") .. ": " .. tostring(got) .. "   and not   " .. tostring(want)) end
local now = os.date("*t")
local function when(month, day, count, year) local t = os.time{ year = year or now.year, month = month, day = day, hour = 12 }
    return { part = os.date("%Y-%m", t), time = t, from = "read", count = count } end
local TODO, NONE = { part = "todo", count = 9 }, { part = "none", count = 2 }

-- ── In every size: books with every date, never opened ones, folders and an empty one ──
local LONG = "A Chronicle of the Killer of the King and of all that came after it, Vol. 3"
local function mixed(n)
    local out = {}
    for i = 1, n do
        out[i] = { file = "b" .. i, title = i % 3 == 0 and "Emma" or LONG, done = i % 2 == 0, pct = i % 2 == 1 and 0.4 or nil,
            when = i <= n * 0.6 and when(12 - floor(i / 3), 28 - i, 3) or i < n and TODO or NONE }
        if i % 4 == 0 then out[i] = { when = out[i].when, group = { name = "A folder with a long name", count = i == n and "Empty" or 3, files = {}, pinned = i == 4 } } end
    end
    return out
end
local function apart(a, b) return a.x + a.w <= b.x or b.x + b.w <= a.x or a.y + a.h <= b.y or b.y + b.h <= a.y end
local sizes = { { 539, 540 }, { 291, 520 }, { 283, 540 }, { 700, 300 }, { 400, 270 }, { 540, 330 }, { 230, 420 } }
for _s, dpi in ipairs({ 1, 1.33, 2.12, 2.6 }) do
    scale = dpi
    for _i, size in ipairs(sizes) do
        for _j, per in ipairs({ {}, { 2, 2 }, { 3, 3 }, { 4, 4 }, { 5, 6 } }) do
            local w, h = U(size[1]), U(size[2])
            local m, places, things = draw(w, h, mixed, { cols = per[1], rows = per[2] })
            local where = table.concat({ dpi, size[1], size[2], per[1] or "auto" }, " ")
            assert(m and m.n >= 2, where) check(#things, #places, where)
            check(m.n, #all("cover"), where) check(m.n, #all("dot"), where)
            for _k, p in ipairs(put) do
                assert(p.x >= 0 and p.y >= -1 and p.x + p.w <= w + 1 and p.y + p.h <= h + 2, where .. ": " .. p.kind .. " out of the page")
            end
            -- covers, months and texts are apart from each other, and the line goes between them
            local solid = {}
            for _k, kind in ipairs({ "cover", "pill", "title", "words" }) do for _l, p in ipairs(all(kind)) do solid[#solid + 1] = p end end
            for a = 1, #solid do
                for b = a + 1, #solid do
                    local p, q = solid[a], solid[b]
                    -- (the lines of a text are closer than the widgets are tall)
                    if not ((p.kind == "words" or p.kind == "title") and q.kind == "words") then
                        assert(apart(p, q), where .. ": " .. p.kind .. " " .. tostring(p.more) .. " over " .. q.kind .. " " .. tostring(q.more))
                    end
                end
                assert(solid[a].x + solid[a].w <= m.half - U(5) or solid[a].x >= m.half + U(5), where .. ": over the line")
            end
            -- a tap: big enough, on its own cover, and never the one of another
            for a, p in ipairs(places) do
                assert(p.w >= U(48) and p.h >= U(48), where .. ": too small to touch") assert(p.x >= 0 and p.y >= 0 and p.x + p.w <= w and p.y + p.h <= h, where)
                for b = a + 1, #places do assert(apart(p, places[b]), where .. ": two answer to the same tap") end
                local c = all("cover")[a]
                assert(c.x >= p.x and c.x + c.w <= p.x + p.w and c.y >= p.y - 1 and c.y + c.h <= p.y + p.h + 1, where .. ": the cover answers to its tap")
            end
        end
    end
end
scale = 1

-- ── The covers per page: close to what was chosen ──
local function many(w, h, cols, rows) return GridTimeline.measure(w, h, { cols = cols, rows = rows }).n end
check(9, many(539, 540, 3, 3)) check(6, many(539, 540, 2, 3)) assert(many(539, 540, 6, 6) > many(539, 540, 3, 3)) assert(many(539, 540, 1, 1) < many(539, 540, 3, 3))
assert(GridTimeline.measure(539, 540, { cols = 2, rows = 3 }).cover > GridTimeline.measure(539, 540, { cols = 3, rows = 4 }).cover, "fewer are bigger")
check(nil, GridTimeline.measure(200, 540, {}), "no room: the usual grid") check(nil, GridTimeline.measure(539, 60, {}))

-- ── What is written ──
local function one(t) draw(539, 540, { t }) return t end
one{ title = "Emma", done = true, when = when(12, 8, 4) } assert(written("Read, day 8") and written("Emma")) assert(written("dec  \194\183  4"))
one{ title = "Emma", pct = 0.62, when = when(11, 21, 1) } assert(written("62%, day 21") and written("nov  \194\183  1"))
one{ title = "Emma", onhold = true, pct = 0.2, when = when(11, 3, 1) } assert(written("On hold, day 3"))
one{ title = "Emma", when = when(11, 3, 1) } assert(written("Opened, day 3"))
one{ title = "Emma", done = true, when = when(12, 24, 2, now.year - 1) } assert(written("dec " .. now.year - 1 .. "  \194\183  2"), "another year is told")
local file = when(9, 18, 1) file.from = "file"
one{ title = "Emma", pct = 0.5, when = file } assert(written("50%, file date"), "it is not told as a day of reading")
one{ title = "Emma", when = TODO } assert(written("To read") and written("Not opened  \194\183  9")) check(0, #all("line")) check(1, #all("dashes"))
one{ title = "Emma", next = true, when = TODO } assert(written("Up next"))
one{ title = "Emma", pct = 0.7, when = NONE } assert(written("70%") and written("No date  \194\183  2"))
one{ group = { name = "King", count = 3, progress = { read = 1, total = 3 }, files = {} }, when = when(12, 8, 1) } assert(written("1 of 3 read, day 8") and written("King"))
one{ group = { name = "New", count = "Empty", files = {} }, when = NONE } assert(written("Empty") and written("No date  \194\183  2"))
local cased = one{ group = { name = "Case", count = 2, files = {}, pinned = true, picture = function(w, h) return widget("cover", w, h, "case") end }, when = TODO }
check("case", all("cover")[1].more) assert(cased and written("2 books"))
-- in a narrow page the day goes under the rest, and is never lost
draw(230, 420, { { title = "Emma", onhold = true, when = when(11, 28, 1) } }) assert(written("On hold") and written("day 28"))
-- and what does not fit has smaller letters before it is cut
local tight = when(9, 18, 1) tight.from = "file"
draw(222, 420, { { title = "Emma", onhold = true, when = tight } }) assert(written("file date"))
for _i, p in ipairs(all("words")) do assert(p.w <= GridTimeline.measure(222, 420, {}).text) end
-- progress is not shown: neither here, nor by the dot
progress = "off" one{ title = "Emma", done = true, when = when(12, 8, 1) } assert(written("Opened, day 8") and not written("Read, day 8")) check(false, all("dot")[1].more.full) progress = "under"

-- ── The selection mode ──
one{ file = "x", title = "Emma", when = when(12, 8, 1) } check("x", covers[1].file) check(0, #all("mark"))
one{ file = "x", title = "Emma", mark = "a square", when = when(12, 8, 1) }
local mark, on = all("mark")[1], all("cover")[1]
check("a square", mark.more.more) check(24, mark.more.more_size) check(on.x, mark.x) check(on.y, mark.y) check(on.w, mark.w) check(on.h, mark.h)

-- ── The months, the dots and the line ──
draw(539, 540, { { title = "a", done = true, when = when(12, 9, 3) }, { title = "b", pct = 0.5, when = when(12, 8, 3) }, { title = "c", when = when(10, 2, 1) }, { title = "d", when = TODO }, { title = "e", when = TODO }, { title = "f", when = NONE } })
check(4, #all("month"), "each part once") check(1, #all("line")) check(1, #all("dashes"))
local dot = all("dot") check(true, dot[1].more.full) check(false, dot[2].more.full) check(0, dot[2].more.grey) check(0x55, dot[4].more.grey)
check(all("line")[1].h, all("dashes")[1].y, "the dashes begin where the line ends")
assert(all("cover")[3].y + all("cover")[3].h / 2 < all("line")[1].h and all("cover")[4].y + all("cover")[4].h / 2 > all("dashes")[1].y)
for i, p in ipairs(all("cover")) do check(i % 2 == 1, p.x < 269, "one on each side") end
for i, p in ipairs(all("title")) do check(i % 2 == 1 and "right" or "left", p.more.side) end
-- a page in the middle of a month has its name too, and a full page has the line down to its foot
local m = draw(539, 540, function(n) local out = {} for i = 1, n do out[i] = { title = "x" .. i, when = when(12, 9, 40) } end return out end)
check(1, #all("month")) check(540, all("line")[1].h) assert(m.n > 3)
-- things that come with no mark: they have no date, and the page is there all the same
draw(539, 540, { { title = "a" }, { group = { name = "King", count = 3, files = {} } } }) check(2, #all("cover")) assert(written("No date  \194\183  2"))
-- none at all
local _m, places = draw(539, 540, {}) check(0, #places) check(0, #all("cover"))
print("grid timeline: ok")
