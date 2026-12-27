-- Run from the plugin folder: luajit tests/group_page_test.lua
-- A few series, authors... as cards that fill the page (ui/group_page.lua): how many there may be, that all of them are on the
-- page and do not touch, and that the picture stays inside its card and leaves room for the name.
package.path = "./?.lua;" .. package.path
local scale, landscape = 1, false
package.preload["device"] = function() return { screen = { scaleBySize = function(_, n) return math.floor(n * scale + 0.5) end } } end
package.preload["lumina.i18n"] = function() return function(s) return s end end
package.preload["lumina.ui.metrics"] = function() return { isLandscape = function() return landscape end } end
package.preload["lumina.ui.pictures"] = function() return { on = function(_, f) f() end } end
local function widget(w, h) return { getSize = function() return { w = w, h = h } end } end
local pictures, bars = {}, 0
package.preload["lumina.ui.group_card"] = function() return { build = function(_n, _c, _f, w, h, o)
    assert(o.compact, "only the picture: the name is beside it")
    pictures[#pictures + 1] = { w = w, h = h }
    return widget(w, h)
end } end
package.preload["lumina.ui.group_progress"] = function() return {
    bar = function(_p, w, h) bars = bars + 1 return widget(w, h) end,
    words = function(p, total) return p and p.read .. " of " .. total .. " read" or total .. " books" end,
} end
local function face(n) return { size = math.floor(n * scale + 0.5) } end
package.preload["ffi/blitbuffer"] = function() return {} end
package.preload["lumina.ui.option_sheet"] = function() return { iconWidget = function(_name, size) return widget(size, size) end } end
package.preload["lumina.ui.pin_mark"] = function() return { icon = function(size) return widget(size, size) end } end
package.preload["lumina.ui.widgets"] = function() return { face = face, titleFace = face } end
-- The frame of home_pages.lua: letters half as wide as they are high.
local words, put
package.preload["lumina.ui.home_pages"] = function() return { frame = function(w, h)
    local f = { w = w, h = h, page = { paintTo = function() end } }
    function f.page.put(_self, item, x, y)
        local s = item:getSize()
        put[#put + 1] = { x = x, y = y, w = s.w, h = s.h, text = item.text }
        return s.w, s.h
    end
    function f.page.box() end
    function f:lineHeight(size) return math.ceil(face(size).size * 1.36) end
    function f:text(text, size, o)
        local out = widget(math.min(o.max_width, math.ceil(#text * face(size).size * 0.5)), self:lineHeight(size))
        out.text, words[#words + 1] = text, text
        return out
    end
    function f:lines(text, size, width, most)
        local n = math.min(most, math.ceil(#text * face(size).size * 0.5 / width))
        local out = widget(width, n * math.ceil(1.1 * face(size).size))
        out.text, words[#words + 1] = text, text
        return out, n * math.ceil(1.1 * face(size).size)
    end
    return f
end } end
local GroupPage = require("lumina.ui.group_page")

local mark      -- the icon of a genre, before the name
local function groups(n, books, progress)
    local out = {}
    for i = 1, n do
        local titles = {}
        for k = 1, books do titles[k] = "Volume " .. k end
        out[i] = { name = "A Chronicle of the Killer of the King", count = books, files = {}, titles = titles, author = "Somebody", mark = mark,
            progress = progress and { read = progress, total = books } or nil }
    end
    return out
end
local function draw(w, h, n, books, progress)
    pictures, bars, words, put = {}, 0, {}, {}
    local m = GroupPage.measure(w, h, n)
    local page, places = GroupPage.draw(w, h, groups(n, books, progress), m)
    assert(page.paintTo and #places == n, "one card for each")
    return m, places
end

-- How many: on Home under one line (about 539 x 486 dp), under the usual cards (539 x 330), and in the Library (539 x 583).
for _i, c in ipairs({ { 486, 6 }, { 330, 4 }, { 583, 8 } }) do
    assert(GroupPage.measure(539, c[1], c[2]), c[2] .. " fit in " .. c[1])
    assert(GroupPage.measure(539, c[1], c[2] + 1) == nil, "with one more the grid is better, " .. c[1])
end
assert(GroupPage.measure(539, 486, 0) == nil and GroupPage.measure(539, 100, 1) == nil and GroupPage.measure(180, 486, 1) == nil)
assert(GroupPage.measure(539, 486, 3).cols == 1 and GroupPage.measure(539, 486, 4).cols == 2, "up to three, wide")

for _i, s in ipairs({ 1, 1.7, 2.36 }) do
    scale = s
    for _j, size in ipairs({ { 539, 486 }, { 539, 330 }, { 539, 583 }, { 760, 230, true }, { 760, 300, true }, { 440, 420 } }) do
        landscape = size[3] or false
        local w, h = math.floor(size[1] * s), math.floor(size[2] * s)
        for n = 1, 12 do
            if GroupPage.measure(w, h, n) then for _k, books in ipairs({ 0, 1, 2, 30 }) do for l, progress in ipairs({ false, 0, books, books }) do
                mark = l == 4 and "rocket" or nil
                local what = table.concat({ s, size[1], size[2], n, books, tostring(progress), mark or "" }, " ")
                local m, places = draw(w, h, n, books, progress)
                assert(m.cols * m.rows >= n, what .. ": all on the page")
                for a, p in ipairs(places) do
                    assert(p.x >= 0 and p.y >= 0 and p.x + p.w <= w and p.y + p.h <= h, what .. ": inside the page")
                    for b = a + 1, n do
                        local q = places[b]
                        assert(p.x + p.w <= q.x or q.x + q.w <= p.x or p.y + p.h <= q.y or q.y + q.h <= p.y, what .. ": apart")
                    end
                end
                assert(pictures[1].h + 2 * math.floor(11 * s) <= m.h and pictures[1].w <= m.w / 2, what .. ": the picture in its card")
                assert(bars == (progress and n or 0), what .. ": a bar only when there is something to tell")
                -- everything is in the first card, and nothing of the text over the rest (the first is the picture)
                local each = #put / n
                for a = 1, each do
                    local p = put[a]
                    assert(p.x + p.w <= m.w and p.y >= 0 and p.y + p.h <= m.h, what .. ": in the card: " .. tostring(p.text))
                    for b = a + 1, each do
                        local q = put[b]
                        local over = math.min(p.y + p.h, q.y + q.h) - math.max(p.y, q.y)
                        assert(p.x + p.w <= q.x or q.x + q.w <= p.x or over <= 4 * s, what .. ": over each other: " .. tostring(p.text) .. " / " .. tostring(q.text))
                    end
                end
            end end end
        end
    end
end

scale, landscape, mark = 1, false, nil
draw(539, 486, 2, 30, 4)
assert(table.concat(words, "|"):find("+%d+|"), "wide: how many more books there are")
draw(539, 486, 2, 3, 3)
assert(table.concat(words, "|"):find("Volume 3", 1, true) and table.concat(words, "|"):find("3 of 3 read", 1, true))
draw(539, 486, 5, 1, 0)
assert(table.concat(words, "|"):find("0 of 1 read", 1, true) and not table.concat(words, "|"):find("1 books", 1, true))
-- the icon of a genre: over the name in a narrow card, which then has all the width; beside it in a wide one
mark = "rocket"
for _i, c in ipairs({ { 2, false }, { 5, true } }) do
    draw(539, 486, c[1], 3, 0)
    local icon, name
    for k, p in ipairs(put) do
        if p.text and p.text:find("^A Chronicle") and not name then icon, name = put[k - 1], p end
    end
    assert(icon.w == icon.h and icon.text == nil, "the icon is put just before the name")
    assert((icon.x == name.x and icon.y + icon.h <= name.y) == c[2], c[2] and "narrow: over the name" or "wide: beside the name")
end
print("ok")
