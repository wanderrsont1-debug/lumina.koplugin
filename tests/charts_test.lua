-- Run from the plugin folder: luajit tests/charts_test.lua
-- The drawings of the reading time (ui/charts.lua): everything stays inside its picture, nothing covers what is beside it,
-- the heights and the greys say what they should.
package.path = "./?.lua;" .. package.path
local function U(n) return math.floor(n * 2 + 0.5) end
package.preload["ffi/blitbuffer"] = function() return { Color8 = function(n) return n end, COLOR_WHITE = 255, COLOR_BLACK = 0 } end
package.preload["lumina.i18n"] = function() return function(s) return s end end
package.preload["lumina.data.dates"] = function() return { weekColumn = function(wday) return wday end } end
local BLACK, BAR, SOFT, TRACK, PANEL = 0x00, 0xA8, 0xBE, 0xC4, 0xEE
local function text(str, size, o)
    local w, h = math.ceil(#str * size), math.ceil(size * 2.7)
    return { text = str, bold = o and o.bold, color = o and o.color, getSize = function() return { w = w, h = h } end,
        getBaseline = function() return math.floor(h * 0.8) end, free = function() end }
end
package.preload["lumina.ui.home_kit"] = function() return { U = U, text = text,
    fit = function(str, sizes, w, o) for _, s in ipairs(sizes) do local t = text(str, s, o) if t:getSize().w <= w then return t end end return text(str, sizes[#sizes], o) end,
    duration = function(s) return math.floor(s / 60 + 0.5) .. " min" end } end
package.preload["lumina.ui.home_card"] = function() return { BLACK = BLACK, BAR = BAR, SOFT = SOFT, TRACK = TRACK,
    quiet = function(str, size) return text(str, size) end, serif = function(str, size) return text(str, size, { bold = true }) end,
    strong = function(str, size) return text(str, size, { bold = true }) end } end
local put, ink
package.preload["lumina.ui.canvas"] = function() return { of = function(w, h)
    put = { w = w, h = h }
    return { put = function(_, item, x, y) local s = item:getSize() put[#put + 1] = { x = x, y = y, w = s.w, h = s.h, text = item.text, bold = item.bold, color = item.color } end }
end } end
package.preload["lumina.ui.smooth"] = function() return { picture = function(w, h, draw)
    ink = { w = w, h = h, rects = {}, discs = {}, lines = {} }
    local function inside(x0, y0, x1, y1) assert(x0 >= -1 and y0 >= -1 and x1 <= w + 1 and y1 <= h + 1, ("out of the picture: %.1f %.1f %.1f %.1f in %dx%d"):format(x0, y0, x1, y1, w, h)) end
    function ink:rect(x, y, rw, rh, grey) inside(x, y, x + rw, y + rh) self.rects[#self.rects + 1] = { x = x, y = y, w = rw, h = rh, grey = grey } end
    function ink:disc(x, y, r, grey) inside(x - r, y - r, x + r, y + r) self.discs[#self.discs + 1] = { x = x, y = y, r = r, grey = grey } end
    function ink:line(x0, y0, x1, y1, r, grey) inside(math.min(x0, x1) - r, math.min(y0, y1) - r, math.max(x0, x1) + r, math.max(y0, y1) + r) self.lines[#self.lines + 1] = { grey = grey } end
    function ink:ring(x, y, r, _, frac) inside(x - r, y - r, x + r, y + r) self.frac = frac end
    function ink:columns(x, cw, bottom, _, top) for cx = x, x + cw - 1 do assert(top(cx) >= -1 and top(cx) <= bottom + 1, "the grey under the line") end end
    draw(ink)
    return { getSize = function() return { w = w, h = h } end }
end } end
local Charts = require("lumina.ui.charts")

-- ── The bars ──
local function week(...) local out = {} for i, m in ipairs({ ... }) do out[i] = { seconds = m * 60, label = "S", strong = i == 7 } end return out end
local function bars() local out = {} for _, r in ipairs(ink.rects) do if r.grey ~= 0x55 then out[#out + 1] = r end end return out end
for _, size in ipairs({ { 1100, 330 }, { 520, 300 }, { 330, 150 }, { 240, 90 } }) do
    local w, h = size[1], size[2]
    local _, col, line = Charts.bars(w, h, { items = week(49, 50, 42, 0, 40, 25, 35), goal = 1800 })
    local b = bars()
    assert(#b == 6 and #ink.discs == 1, "a bar for each day with reading, a dot for the other")
    assert(math.abs(col - w / 7) < 0.01 and line and line > 0 and line < h, "the column and the line of the goal")
    for i = 2, #b do assert(b[i].x >= b[i - 1].x + b[i - 1].w, "a bar over the one beside it") end
    assert(b[2].h > b[1].h and b[1].h > b[3].h and math.abs(b[5].h / b[2].h - 0.5) < 0.03, "as high as the minutes")
    assert(b[6].grey == BLACK and b[1].grey == BAR, "only today is black")
    local numbers = {}
    for _, t in ipairs(put) do if t.text and t.text:match("^%d+$") then numbers[#numbers + 1] = t.text end end
    assert(table.concat(numbers, " ") == "49 50 42 40 25 35", "the minutes over them")
    for _, t in ipairs(put) do assert(t.x >= -U(8) and t.y + t.h <= h + U(8), "a text out of the drawing") end
end
local _, _, none = Charts.bars(500, 200, { items = week(5, 5, 5, 5, 5, 5, 5), goal = 3600 })
assert(none == nil and #ink.rects == 7, "no line when the goal is too far over the bars")
Charts.bars(500, 200, { items = week(5, 5, 5, 5, 5, 5, 5), numbers = false })
for _, t in ipairs(put) do assert(not (t.text and t.text:match("%d")), "no minutes when they are not wanted") end
Charts.bars(500, 200, { items = week(0, 0, 0, 0, 0, 0, 0), goal = 1800 })
assert(#ink.rects == 0 and #ink.discs == 7, "a week without reading")
Charts.bars(900, 300, { items = week(20, 60, 0, 90, 600, 5, 119), unit = 3600 })
do
    local numbers = {}
    for _, t in ipairs(put) do if t.text and t.text:match("%d") then numbers[#numbers + 1] = t.text end end
    assert(table.concat(numbers, " ") == "<1 1 2 10 <1 2", "the hours of a month; under half an hour is not one")
end

-- ── The month ──
local function month(count, read, future_from)
    local out = {}
    for d = 1, count do out[d] = { seconds = (read[d] or 0) * 60, future = future_from and d >= future_from, today = future_from and d == future_from - 1 } end
    return out
end
local function count(list, grey) local n = 0 for _, d in ipairs(list) do if d.grey == grey then n = n + 1 end end return n end
-- the 1st is the third day of the week: 5 and 6 are in two rows, 9 and 10 side by side
Charts.month(700, 400, { days = month(31, { [5] = 10, [6] = 10, [9] = 10, [10] = 40 }, 25), shift = 2, goal = 1800 })
assert(#ink.rects == 1 and ink.rects[1].grey == SOFT, "joined only when they are side by side: " .. #ink.rects)
assert(count(ink.discs, SOFT) == 4 and count(ink.discs, BLACK) == 2 and count(ink.discs, PANEL) == 1, "grey: read; black: the goal and the ring of today")
local white = {}
for _, t in ipairs(put) do if t.color == 255 then white[#white + 1] = t.text end end
assert(table.concat(white, " ") == "10", "white numbers only over black")
assert(#put == 32, "a number for each day")
Charts.month(700, 400, { days = month(31, { [9] = 10, [10] = 40 }, 25), shift = 2, goal = 1800, sel = 10 })
assert(count(ink.discs, PANEL) == 2, "the day that was tapped has a ring off it")
Charts.month(700, 400, { days = month(30, { [9] = 300 }), shift = 0, goal = 0 })
assert(count(ink.discs, BLACK) == 0, "without a goal no day reaches it")
for shift = 0, 6 do for days = 28, 31 do for _, h in ipairs({ 60, 200, 460 }) do Charts.month(760, h, { days = month(days, { 5, 50, 5, 50 }), shift = shift, goal = 1800, sel = 3 }) end end end
-- The minutes of each day beside its number, only where there is room for all of them
local seven = { { seconds = 2940 }, { seconds = 0 }, { seconds = 600 }, { seconds = 0 }, { seconds = 0 }, { seconds = 0 }, { seconds = 60, today = true } }
local function texts() local out = {} for i = 2, #put do out[#out + 1] = put[i].text end return table.concat(out, "|") end
local _, off = Charts.month(1400, 90, { days = seven, shift = 0, goal = 1800, minutes = true })
assert(texts() == "1|49|2|3|10|4|5|6|7|1" and off < 0, "the day and its minutes: " .. texts())
for i = 2, #put do for j = i + 1, #put do
    local a, b = put[i], put[j]
    assert(a.x + a.w <= b.x + 1, "a number over another one")
end end
_, off = Charts.month(350, 90, { days = seven, shift = 0, goal = 1800, minutes = true })
assert(texts() == "1|2|3|4|5|6|7" and off == 0, "no room for the minutes: as without them")

-- ── The line ──
local function over(a, x, y) return x > a.x and x < a.x + a.w and y > a.y and y < a.y + a.h end
for _, size in ipairs({ { 1100, 330 }, { 520, 300 }, { 330, 150 }, { 240, 90 } }) do
    for _, list in ipairs({ { 0, 11, 27, 69, 31, 38, 18 }, { 60, 1, 60, 1, 60, 1, 60 }, { 0, 0, 0, 0, 0, 0, 0 }, { 5, 5, 5, 5, 5, 5, 5 } }) do
        local w, h = size[1], size[2]
        local _, col, line = Charts.line(w, h, { items = week(unpack(list)), goal = 1800 })
        assert(math.abs(col - w / 7) < 0.01 and (line == nil or line > 0 and line < h), "as the bars")
        assert(#ink.lines == 6 and #ink.discs == 14 and count(ink.discs, BLACK) == 1, "a dot for each day, the last one in black")
        for _, t in ipairs(put) do assert(t.x >= -U(8) and t.y >= -U(9) and t.y + t.h <= h + U(8), "a text out of the drawing") end
        for i = 1, 7 do for _, t in ipairs(put) do
            if t.text and t.text:match("^%d+$") then assert(not over({ x = t.x, w = t.w, y = t.y + t.h / 2 - U(6), h = U(12) }, ink.discs[2 * i].x, ink.discs[2 * i].y), "a number over a dot") end
        end end
    end
end
do      -- the months to come have their letter and no dot
    local items = week(50, 60, 70, 0, 0, 0, 0)
    for i = 4, 7 do items[i].future = true end
    Charts.line(900, 300, { items = items, unit = 3600 })
    assert(#ink.lines == 2 and #ink.discs == 6 and texts() == "1|1|1|S|S|S|S|S|S|S", texts())
    items = week(50, 0, 0, 0, 0, 0, 0)
    for i = 2, 7 do items[i].future = true end
    Charts.line(900, 300, { items = items, unit = 3600 })
    assert(#ink.lines == 0 and #ink.discs == 2, "one month: a dot")
end

-- ── The month in circles that grow ──
Charts.growing(1400, 500, { days = month(31, { [5] = 3, [9] = 15, [10] = 30, [11] = 120 }, 25), shift = 2, goal = 1800 })
assert(#ink.discs == 4 and count(ink.discs, BLACK) == 2 and ink.discs[1].r < ink.discs[2].r and ink.discs[2].r < ink.discs[3].r and ink.discs[3].r < ink.discs[4].r,
    "the more was read, the bigger; black when the goal was reached")
assert(math.abs((ink.discs[3].r / ink.discs[4].r) ^ 2 - 0.25) < 0.01, "what grows is the surface")
white = {}
for _, t in ipairs(put) do if t.color == 255 then white[#white + 1] = t.text end end
assert(#put == 32 and table.concat(white, " ") == "10 11", "a number for each day, white only over black")
for i = 1, 31 do      -- (a number beside a small circle is not over it)
    local t = put[i + 1]
    if i == 5 then assert(t.x >= ink.discs[1].x + ink.discs[1].r, "the number beside the small one") end
end
Charts.growing(700, 400, { days = month(30, { [9] = 300 }), shift = 0, goal = 0 })
assert(count(ink.discs, BLACK) == 0, "without a goal no day reaches it")
for shift = 0, 6 do for days = 28, 31 do for _, h in ipairs({ 60, 200, 460 }) do for sel = 1, 4 do
    Charts.growing(760, h, { days = month(days, { 5, 50, 5, 500 }), shift = shift, goal = 1800, sel = sel })
end end end end

-- ── The year, day by day ──
local twelve = {}
for m = 1, 12 do twelve[m] = { name = "Jan", seconds = m * 3600, strong = m == 12 } end
for _, size in ipairs({ { 1100, 330 }, { 1100, 160 }, { 560, 420 }, { 1700, 200 }, { 300, 200 } }) do
    local _, place = Charts.year(size[1], size[2], { months = twelve, year = 2024, goal = 1800, today = "2024-12-29",
        by_day = { ["2024-02-29"] = 1800, ["2024-03-01"] = 1000, ["2024-03-02"] = 60, ["2025-03-02"] = 9000 } })
    assert(#ink.rects == 364 and #ink.discs == 2, "a square for each day, and dots for the two to come")
    assert(count(ink.rects, BLACK) == 1 and count(ink.rects, 0x77) == 1 and count(ink.rects, 0xAA) == 1, "darker the more was read; only of that year")
    for i = 2, #ink.rects do
        local a, b = ink.rects[i - 1], ink.rects[i]
        assert(a.y ~= b.y or a.x + a.w < b.x, "a square over the one beside it")
    end
    for m = 1, 12 do
        local x, y, w, h = place(m)
        assert(x >= -1 and y >= 0 and x + w <= size[1] + 1 and y + h <= size[2] + 1, "the place of a month is on the drawing")
    end
    local hours = 0
    for _, t in ipairs(put) do if t.text and t.text:match(" h$") then hours = hours + 1 end end
    assert(hours == 12 or hours == 0, "the hours of every month, or of none: " .. hours)
end
Charts.year(1100, 330, { months = twelve, year = 2024, goal = 0, by_day = { ["2024-02-29"] = 1800, ["2024-03-01"] = 600, ["2025-03-01"] = 99999 } })
assert(count(ink.rects, BLACK) == 0 and count(ink.rects, 0x77) == 1 and count(ink.rects, 0xAA) == 1, "without a goal: more and less, and nothing in black")

-- ── The month of Home: a circle for each day ──
local HALF, LITTLE = 0x99, 0xCC
Charts.days(300, 300, { days = month(31, { [5] = 10, [6] = 15, [9] = 29, [10] = 30, [11] = 90 }, 25), shift = 2, goal = 1800 })
assert(count(ink.discs, LITTLE) == 1 and count(ink.discs, HALF) == 2 and #ink.rects == 0, "darker from half of the goal on, none of them joined")
assert(count(ink.discs, BLACK) == 3 and count(ink.discs, PANEL) == 1, "black: the goal, and the ring of today")
white = {}
for _, t in ipairs(put) do if t.color == 255 then white[#white + 1] = t.text end end
assert(table.concat(white, " ") == "10 11" and #put == 32, "white numbers over black, and a number for every day")
Charts.days(300, 300, { days = month(31, { [24] = 45 }, 25), shift = 2, goal = 1800 })
assert(count(ink.discs, BLACK) == 2 and count(ink.discs, PANEL) == 1, "today with the goal reached: the ring stays off the circle")
for shift = 0, 6 do for days = 28, 31 do for _, size in ipairs({ { 300, 290 }, { 310, 120 }, { 700, 60 } }) do
    Charts.days(size[1], size[2], { days = month(days, { 5, 50, 5, 50 }, 4), shift = shift, goal = 1800 })
    for i = 2, #ink.discs do
        local a, b = ink.discs[i - 1], ink.discs[i]
        assert(a.y ~= b.y or a.x == b.x or math.abs(a.x - b.x) >= a.r + b.r, "a circle over the one beside it")
    end
end end end

-- ── The dial: a mark for each minute of the goal ──
local function marks(minutes, goal)
    Charts.dial(300, minutes * 60, goal * 60)
    return #ink.lines .. " " .. count(ink.lines, BLACK) .. " " .. put[2].text .. " " .. put[3].text
end
for _, c in ipairs({
    { 25, 30, "30 25 25 of 30 min" }, { 0, 30, "30 0 0 of 30 min" }, { 42, 30, "30 30 42 of 30 min" }, { 64, 90, "45 32 64 of 90 min" },
    { 60, 60, "60 60 60 of 60 min" }, { 29.8, 30, "30 29 30 of 30 min" }, { 3, 5, "20 12 3 of 5 min" }, { 130, 240, "60 33 130 of 240 min" },
}) do
    local got = marks(c[1], c[2])
    assert(got == c[3], c[1] .. " of " .. c[2] .. " min: " .. got)
end
Charts.dial(100, 600, 1800)
assert(#put == 2, "a small one has only the number")
Charts.dial(300, 0, 0)
for size = 60, 420 do Charts.dial(size, 1500, 1800) Charts.dial(size, 7000, 14400) end      -- (every size a card can have)

-- ── How far something is ──
Charts.bar(400, 16, 0)
assert(#ink.rects == 1, "only the track")
Charts.bar(400, 16, 0.001)
assert(ink.rects[2].w == 16, "never thinner than it is high")
Charts.bar(400, 16, 1.7)
assert(ink.rects[2].w == 400, "never longer than the track")
print("charts: ok")
