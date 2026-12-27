-- Run from the plugin folder: luajit tests/book_row_test.lua
-- The dense and the roomy rows (ui/book_row.lua): how many fit, and that their text stays inside the row.
package.path = "./?.lua;" .. package.path
local scale, tall = 1, 1.36        -- px in a dp; the height of a line, of the size of its letters
local look, synopsis = "rows", nil
package.preload["device"] = function() return { screen = { scaleBySize = function(_, n) return math.floor(n * scale + 0.5) end } } end
package.preload["ui/geometry"] = function() return { new = function(_, o) return o end } end
local made = {}
local function class(size)
    return { new = function(_, o)
        o.getSize = size
        o.free = function() o.freed = true end
        made[#made + 1] = o
        return o
    end }
end
local function sizeOf(o) return o.dimen end
local function stacked(o)
    local w, h = 0, 0
    for _i, c in ipairs(o) do local s = c:getSize() w, h = math.max(w, s.w or 0), h + s.h end
    return { w = w, h = h }
end
for _i, name in ipairs({ "container/leftcontainer", "container/rightcontainer", "overlapgroup" }) do
    package.preload["ui/widget/" .. name] = function() return class(sizeOf) end
end
package.preload["ui/widget/verticalgroup"] = function() return class(stacked) end
package.preload["ui/widget/verticalspan"] = function() return class(function(o) return { w = 0, h = o.width } end) end
package.preload["ui/widget/textwidget"] = function()
    return class(function(o) return { w = math.min(o.max_width or 1e9, #o.text * o.face.size * 0.5), h = math.ceil(o.face.size * tall) } end)
end
package.preload["ui/widget/textboxwidget"] = function()
    return class(function(o)
        local one = math.ceil(o.face.size * (1 + o.line_height))
        local lines = math.ceil(#o.text * o.face.size * 0.5 / o.width)
        local tails = math.max(0, math.ceil(o.face.size * tall) - one)       -- what the last line has under it
        return { w = o.width, h = math.min(lines, math.floor(o.height / one)) * one + tails }
    end)
end
local function face(n) return { size = math.floor(n * scale + 0.5) } end
package.preload["lumina.ui.widgets"] = function() return { face = face, titleFace = face, secondaryFace = face } end
package.preload["lumina.data.prefs"] = function() return { listLook = function(where) return where == "tab" and "roomy" or look end } end
package.preload["ffi/blitbuffer"] = function() return { Color8 = function(grey) return grey end } end
package.preload["lumina.ui.pictures"] = function() return { paper = function() return 0xFF end } end
package.preload["lumina.data.synopsis"] = function() return { of = function() return synopsis end } end
-- (the icon of a genre takes some of the width of its name)
local named = 0
package.preload["lumina.ui.group_card"] = function() return { named = function(mark, size, w, make)
    if mark then named = named + 1 end
    return make(mark and w - size * scale or w)
end } end
-- (the bar takes what it is given, up to 150 dp; the words alone are shorter)
local lines = {}
package.preload["lumina.ui.group_progress"] = function() return { line = function(p, total, w, short)
    lines[#lines + 1] = { p = p, total = total, w = w, short = short }
    return { getSize = function() return { w = math.min(w, (p and 220 or 60) * scale), h = math.ceil(14 * scale * tall) } end, free = function() end }
end } end
package.preload["lumina.ui.library_shelf"] = function() return { bookMeta = function(file) return { title = file } end } end
local BookRow = require("lumina.ui.book_row")

assert(BookRow.look() == "rows")
look = "dense"
assert(BookRow.look() == "dense" and BookRow.look("tab") == "roomy", "each list has its own")
-- A Kindle upright: five usual rows, ten dense ones, three roomy ones.
assert(BookRow.count("dense", 586, 1) == 10 and BookRow.count("roomy", 586, 1) == 3)
assert(BookRow.count("dense", 20, 1) == 1 and BookRow.count("roomy", 20, 1) == 1, "always one")

local function text(s, w) return { getSize = function() return { w = w, h = math.ceil(13 * scale * tall) + math.floor(2 * scale) } end, free = function() end, text = s } end
for _i, s in ipairs({ 1, 1.3, 2.1 }) do
    for _j, t in ipairs({ 1.2, 1.36, 1.7 }) do           -- the lines of some fonts are taller
        scale, tall = s, t
        for _k, kind in ipairs({ "dense", "roomy" }) do
            for room = 150, 900, 37 do
                local n = BookRow.count(kind, room * s, 1)
                local row_h = math.floor((room * s + 1) / n) - 1
                for _l, title in ipairs({ "Emma", ("A very long title "):rep(12) }) do
                    for _m, words in ipairs({ false, "Short", ("The start of the story "):rep(40) }) do
                        synopsis = words or nil
                        local h = kind == "dense" and row_h or row_h - 2 * BookRow.pad(kind)
                        local w, asked = 400 * s, nil
                        local out = BookRow.text(kind, { w = w, h = h, title = title, file = "a", state = text("Read", 60 * s),
                            author = function(room_w) asked = room_w return text("Someone", 80 * s) end })
                        local body = kind == "dense" and out[1][1] or out[1]
                        local where = table.concat({ kind, s, t, room, #title, tostring(words and #words) }, " ")
                        assert(out:getSize().w == w and out:getSize().h == h, where .. ": it takes its place")
                        if room >= 180 then assert(body:getSize().h <= h, where .. ": " .. body:getSize().h .. " of " .. h) end
                        assert(asked <= w and (kind == "roomy" or asked <= w - 60 * s), where .. ": the author leaves room for the state")
                    end
                end
            end
        end
    end
end
-- Nothing but a title.
for _i, kind in ipairs({ "dense", "roomy" }) do
    synopsis = nil
    assert(BookRow.text(kind, { w = 300, h = 60, title = "Emma", author = function() end }))
end
-- A group: its name, the author of a series, the titles of its books and how much of it was read.
local P = { total = 3, read = 1, parts = { 1, 0.5, 0 } }
for _i, s in ipairs({ 1, 1.3, 2.1 }) do
    for _j, t in ipairs({ 1.2, 1.36, 1.7 }) do
        scale, tall = s, t
        for _k, kind in ipairs({ "dense", "roomy" }) do
            for room = 186, 900, 51 do
                local row_h = math.floor((room * s + 1) / BookRow.count(kind, room * s, 1)) - 1
                for total = 0, 40, 5 do
                    for _l, c in ipairs({ { p = nil }, { p = P }, { p = P, author = true }, { author = true } }) do
                        local files = {}
                        for i = 1, math.min(total, 6) do files[i] = "A title of some length " .. i end
                        local h = kind == "dense" and row_h or row_h - 2 * BookRow.pad(kind)
                        lines = {}
                        local out = BookRow.group(kind, { w = 400 * s, h = h, name = "Science fiction", files = files, total = total, progress = c.p,
                            author = c.author and function() return text("Someone", 80 * s) end or nil, mark = not c.author and "rocket" or nil })
                        local body = kind == "dense" and out[1][1] or out[1]
                        local where = table.concat({ kind, s, t, room, total, tostring(c.p ~= nil), tostring(c.author) }, " ")
                        assert(out:getSize().w == 400 * s and out:getSize().h == h, where .. ": it takes its place")
                        assert(body:getSize().h <= h, where .. ": " .. body:getSize().h .. " of " .. h)
                        assert(#lines >= 1, where .. ": it says how many books there are")
                        for _m, l in ipairs(lines) do assert(l.total == total, where .. ": all of them, not only the first ones") end
                    end
                end
            end
        end
    end
end
-- One book only: "1 book, read" goes under the name, with no bar at the right.
lines = {}
BookRow.group("dense", { w = 400, h = 54, name = "Emma", files = { "a" }, progress = P })
assert(#lines == 1 and lines[1].p == P and not lines[1].short, "one line")
-- A few rows share the page: as high as it lets them, up to what looks well; and one page less when they nearly fit.
scale = 1
assert(BookRow.share("dense", 519, 5, 1) == 103, "five fill the page")
assert(BookRow.share("dense", 519, 2, 1) == 104 and BookRow.share("roomy", 519, 1, 1) == 210, "no higher than looks well")
assert(BookRow.share("rows", 519, 5, 1) == 103 and BookRow.share("rows", 519, 6, 1) == nil, "too many: as always, by pages")
assert(BookRow.share("dense", 519, 0, 1) == nil, "none")
assert(named > 0, "the icon of a genre goes with its name")
print("ok")
