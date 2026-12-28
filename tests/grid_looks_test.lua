-- Run from the plugin folder: luajit tests/grid_looks_test.lua
-- The other drawings of a page of books (ui/grid_looks.lua): how many books each one has, that they are all inside the page and
-- do not touch, which one is the large one, and that how far a book is told where the drawing has room for it.
package.path = "./?.lua;" .. package.path
local scale = 1
local function U(n) return math.floor(n * scale + 0.5) end
package.preload["device"] = function() return { screen = { scaleBySize = function(_, n) return U(n) end } } end
package.preload["ffi/blitbuffer"] = function() return { Color8 = function(n) return n end } end
local progress = "under"
package.preload["lumina.data.prefs"] = function() return { progressLook = function() return progress end } end
local put, covers, tags, titles, cards, names
local name_h = 0
package.preload["lumina.ui.cover_name"] = function() return { height = function() return name_h end } end
local function widget(w, h) return { getSize = function() return { w = w, h = h } end } end
package.preload["lumina.ui.cover_badge"] = function() return { Overlay = { new = function(_, o) return widget(o.w, o.h) end } } end
package.preload["lumina.ui.cover_progress"] = function() return {
    state = function(pct, done) return (pct or done) and { pct = pct, done = done } or nil end, sealSize = function() return U(34) end,
    cover = function(file, w, h, state, o)
        covers[file] = { w = w, h = h, state = state, look = o.look, square = o.square }
        return widget(w, h)
    end,
} end
package.preload["lumina.ui.group_page"] = function() return { card = function(_f, group, x, y, m) cards[#cards + 1] = { group = group, x = x, y = y, m = m } end } end
package.preload["lumina.ui.widgets"] = function() return { titleFace = function(n) return { size = U(n) } end } end
package.preload["lumina.ui.pictures"] = function() return { on = function(_, f) f() end } end
package.preload["lumina.ui.progress_tag"] = function() return { make = function(o)
    if not (o.pct or o.done) then return nil end
    tags = tags + 1
    return widget(o.w, o.h)
end } end
package.preload["lumina.ui.volume_title"] = function() return { SPREAD = 0.1, box = function(title, face, w, lines)
    titles[#titles + 1] = { title = title, lines = lines }
    return widget(w, math.min(lines, math.ceil(#title * face.size * 0.5 / w)) * math.ceil(1.1 * face.size))
end } end
package.preload["lumina.ui.home_pages"] = function() return { frame = function(w, h)
    local f = { w = w, h = h, page = { paintTo = function() end, box = function() end } }
    function f.page.put(_self, item, x, y)
        local s = item:getSize()
        put[#put + 1] = { x = x, y = y, w = s.w, h = s.h }
        return s.w, s.h
    end
    function f:lineHeight(size) return math.ceil(U(size) * 1.36) end
    function f:text(text, size, o) return widget(math.min(o.max_width, math.ceil(#text * U(size) * 0.5)), self:lineHeight(size)) end
    return f
end } end
local later, top, dirty, blurred, sharpened = nil, nil, 0, false, {}
package.preload["ui/geometry"] = function() return { new = function(_, o) return o end } end
package.preload["ui/uimanager"] = function() return {
    scheduleIn = function(_, _s, run) later = run end, getTopmostVisibleWidget = function() return top end,
    setDirty = function(_, _w, how, area) assert(how == "ui" and area.w) dirty = dirty + 1 end,
} end
package.preload["ui/widget/widget"] = function() return { extend = function(_, class)
    class.new = function(self, o) o = setmetatable(o, { __index = self }) if o.init then o:init() end return o end
    return class
end } end
package.preload["lumina.data.covers"] = function() return {
    isSmall = function() return blurred end,
    sharpen = function(file, w) sharpened[#sharpened + 1] = file .. " " .. w blurred = false return true end,
} end
local GridLooks = require("lumina.ui.grid_looks")

local function books(n, folders)
    local out = {}
    for i = 1, n do
        out[i] = { name = function(w) names[#names + 1] = w return widget(w, name_h) end, file = "book " .. i, title = "A Chronicle of the Killer of the King, " .. i, author = "Somebody", pct = i % 2 == 0 and 0.5 or nil }
        if i <= (folders or 0) then out[i] = { tile = function(w, h) return widget(w, h) end, group = { name = "folder " .. i } } end
    end
    return out
end
local function draw(look, w, h, side, things, cols, rows)
    local m = GridLooks.measure(look, w, h, { left = side, right = side, cols = cols, rows = rows })
    if not m then return nil end
    put, covers, tags, titles, cards, names = {}, {}, 0, {}, {}, {}
    if type(things) ~= "table" then things = books(things or m.n) end
    local page, places = GridLooks.draw(m, w, h, things, U(24))
    assert(page.paintTo and #places == #things, "each one has its place")
    return m, places
end

-- The usual grid is not one of these, and a page with no room for one falls back to it.
assert(GridLooks.measure("covers", 539, 575) == nil and GridLooks.measure("upside down", 539, 575) == nil)
assert(GridLooks.measure("feature", 539, 90) == nil and GridLooks.measure("cards", 140, 500) == nil and GridLooks.measure("wall", 0, 0) == nil)

-- On the reference e-reader, in dp: the Library and Home.
assert(draw("wall", 539, 575, 30).n == 15 and draw("feature", 539, 575, 30).n == 9 and draw("cards", 539, 575, 30).n == 8)
assert(draw("wall", 539, 404, 30).n == 8 and draw("feature", 539, 404, 30).n == 5 and draw("cards", 539, 404, 30).n == 6)
-- A little more or less height changes the wall once, not back and forth between two that are as good.
for _i, s in ipairs({ 1, 2.12 }) do
    scale = s
    local seen, last = {}, nil
    for h = U(200), U(800) do
        local m = GridLooks.measure("wall", U(539), h, { left = U(30), right = U(30) })
        local now = m.cols .. "x" .. m.rows
        assert(now == last or not seen[now], "the wall comes back to " .. now)
        seen[now], last = true, now
    end
end
scale = 1
-- Beside the index of the folders the page is narrow: the large one still leaves no half of it empty.
assert(draw("feature", 283, 530, 0).rows == 3 and draw("cards", 283, 530, 0).cols == 1)

for _i, s in ipairs({ 1, 1.33, 2.12, 2.36 }) do
    scale = s
    for _j, size in ipairs({ { 539, 575, 30 }, { 539, 404, 30 }, { 283, 530, 0 }, { 740, 375, 30 }, { 740, 160, 30 }, { 440, 420, 20 }, { 900, 900, 30 } }) do
        local w, h, side = U(size[1]), U(size[2]), U(size[3])
        for _k, look in ipairs({ "wall", "feature", "cards" }) do
            for _l, how in ipairs({ "under", "foot", "seal", "off" }) do
                progress = how
                local what = table.concat({ look, s, size[1], size[2], how }, " ")
                local m, places = draw(look, w, h, side)
                assert(m and m.n >= 2, what .. ": it fits")
                local left, right = look == "wall" and -side or 0, look == "wall" and w + side or w
                for a, p in ipairs(places) do
                    assert(p.x >= left and p.y >= 0 and p.x + p.w <= right and p.y + p.h <= h, what .. ": inside the page")
                    for b = a + 1, #places do
                        local q = places[b]
                        assert(p.x + p.w <= q.x or q.x + q.w <= p.x or p.y + p.h <= q.y or q.y + q.h <= p.y, what .. ": apart")
                    end
                end
                for file, c in pairs(covers) do
                    local ratio = c.h / c.w
                    assert(ratio > 1.3 and ratio < 1.7, what .. ": the shape of a cover, " .. file .. " " .. ratio)
                    assert((c.square == true) == (look == "wall"), what .. ": only the wall has square corners")
                    -- on the cover when Settings say so, and on the wall when it goes under them
                    assert((c.state ~= nil) == ((how == "foot" or how == "seal" or how == "under" and look == "wall") and tonumber(file:match("%d+")) % 2 == 0), what)
                    assert(not c.state or c.look == (how == "under" and "foot" or how), what)
                end
                assert(tags == (how == "under" and look ~= "wall" and math.floor(m.n / 2) or 0), what .. ": under or beside the cover")
                assert(#titles == (look == "cards" and m.n or 0), what .. ": only the cards are written on")
                for _n, p in ipairs(put) do assert(p.y >= 0 and p.y + p.h <= h + 1, what .. ": nothing goes over the end of the page") end
            end
        end
    end
end
progress, scale = "under", 1

-- The large one is the first book, also after folders; with only folders, the first of them.
local function largest(places)
    local at = 1
    for i, p in ipairs(places) do if p.w > places[at].w then at = i end end
    return at
end
local _m, places = draw("feature", 539, 575, 30, books(9))
assert(largest(places) == 1 and covers["book 1"].w > 1.8 * covers["book 2"].w)
_m, places = draw("feature", 539, 575, 30, books(9, 3))
assert(largest(places) == 4)
_m, places = draw("feature", 539, 575, 30, books(5, 5))
assert(largest(places) == 1)
for _i, look in ipairs({ "wall", "feature", "cards" }) do draw(look, 539, 575, 30, books(1)) draw(look, 539, 575, 30, {}) end

-- A folder on the cards has what the card of a group says.
draw("cards", 539, 575, 30, books(4, 2))
assert(#cards == 2 and cards[2].group.name == "folder 2" and #titles == 2 and cards[1].m.pic_w > 0)

-- Selection mode: the corner of the cover is for the square, not for how far the book is.
progress = "seal"
local marked = books(2)
marked[2].mark = widget(24, 24)
draw("wall", 539, 575, 30, marked)
assert(covers["book 2"].state == nil and #put == 3)

-- Covers per page (Settings): more of them asked for, never fewer on the page, and something close to it. The cards do not use it.
progress = "under"
for _i, page in ipairs({
    { 539, 575, 30, { { 2, 2 }, { 3, 2 }, { 4, 3 }, { 5, 3 }, { 5, 4 }, { 6, 5 }, { 8, 8 } } },
    { 740, 377, 30, { { 4, 1 }, { 6, 2 }, { 7, 2 }, { 9, 3 } } },
    { 539, 405, 30, { { 2, 1 }, { 3, 1 }, { 4, 2 }, { 5, 2 }, { 5, 3 } } },
    { 740, 215, 30, { { 5, 1 }, { 6, 1 }, { 7, 1 } } },
}) do
    for _j, s in ipairs({ 1, 2.12 }) do
        scale = s
        for _k, nh in ipairs({ 0, 37 }) do
            name_h = U(nh)
            local last = {}
            for _l, grid in ipairs(page[4]) do
                local asked = grid[1] * grid[2]
                for _m, look in ipairs({ "wall", "feature", "cards" }) do
                    local what = table.concat({ look, s, nh, page[1], page[2], grid[1] .. "x" .. grid[2] }, " ")
                    local m, places = draw(look, U(page[1]), U(page[2]), U(page[3]), nil, grid[1], grid[2])
                    assert(m.n >= (last[look] or 0), what .. ": not fewer than with fewer covers asked for")
                    last[look] = m.n
                    if look == "wall" and asked <= 27 then assert(m.n >= asked / 1.6 and m.n <= asked * 1.6, what .. ": about as many: " .. m.n) end
                    if look == "cards" then assert(m.n == GridLooks.measure("cards", U(page[1]), U(page[2]), {}).n, what) end
                    for a, p in ipairs(places) do
                        local right = p.x + (p.reach or p.w)
                        assert(right <= U(page[1]) + (look == "wall" and U(page[3]) or 0) and p.y + p.h <= U(page[2]), what .. ": inside the page")
                        for b = a + 1, #places do
                            local q = places[b]
                            assert(right <= q.x or q.x + (q.reach or q.w) <= p.x or p.y + p.h <= q.y or q.y + q.h <= p.y, what .. ": apart, with the names")
                        end
                    end
                    -- Name under the covers: only the featured look, under all of them or, where they would be too small, none
                    assert(#names == (look == "feature" and m.name_h > 0 and m.n or 0), what .. ": names")
                    if #names > 0 then assert(m.cw >= U(50) and names[1] > names[2] and names[2] >= m.cw and (m.cols == 3 or names[2] > m.cw), what .. ": the text goes on beside the cover") end
                end
            end
        end
    end
end
scale, name_h = 1, 37
assert(draw("feature", 539, 575, 30).n == 9 and #names == 9 and draw("feature", 740, 215, 30) and #names == 0, "the same page, with names; none sideways")
-- small covers: also the last column has room for a few words
draw("feature", 539, 575, 30, nil, 5, 4)
for _i, w in ipairs(names) do assert(w >= 80, "the names are " .. w .. " wide") end

-- The large cover: when the picture there is would look blurred, the one of the book takes its place, a moment later and only
-- while the page is on the screen with nothing over it.
name_h, progress = 0, "off"
local owner, menu, painted = {}, {}, 0
local function page()
    local m, large = GridLooks.measure("feature", 539, 575), nil
    local real = package.loaded["lumina.ui.cover_progress"].cover
    package.loaded["lumina.ui.cover_progress"].cover = function(...)
        local c = real(...)
        c.paintTo = function() painted = painted + 1 end
        return c
    end
    put, covers, tags, titles, cards, names = {}, {}, 0, {}, {}, {}
    local frame = package.loaded["lumina.ui.home_pages"].frame
    package.loaded["lumina.ui.home_pages"].frame = function(w, h)
        local f = frame(w, h)
        local usual = f.page.put
        f.page.put = function(self, item, x, y) if item.sharpen then large = item end return usual(self, item, x, y) end
        return f
    end
    GridLooks.draw(m, 539, 575, books(9), 24, owner)
    package.loaded["lumina.ui.home_pages"].frame, package.loaded["lumina.ui.cover_progress"].cover = frame, real
    return large
end
local large = page()
large:paintTo({}, 5, 6)
assert(later == nil and painted == 1, "a good picture: nothing to do")
blurred = true
large:paintTo({}, 5, 6)
assert(later and #sharpened == 0, "not while the page is being shown")
top = menu
later() later = nil
assert(#sharpened == 0, "a menu is open")
large:paintTo({}, 5, 6)                      -- (it closed)
top = owner
later()
assert(#sharpened == 1 and sharpened[1]:match("^book 1 ") and dirty == 1, "done, and only its place is refreshed")
blurred, later = true, nil
large = page()
large:paintTo({}, 5, 6)
owner.large_cover = nil                      -- (another page was opened)
later()
assert(#sharpened == 1 and dirty == 1, "the page is gone")
print("grid looks: ok")
