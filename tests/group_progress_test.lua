-- tests/group_progress_test.lua — how much of a series was read (ui/group_progress.lua): the pieces of the
-- bar, their order and the words beside them.
-- Run from the plugin folder: luajit tests/group_progress_test.lua
package.path = "./?.lua;" .. package.path
local Any = {}
Any.__index = function() return setmetatable({}, Any) end
Any.__call = function() return setmetatable({}, Any) end
table.insert(package.loaders, 2, function(name)
    if name ~= "lumina.ui.group_progress" and name ~= "lumina.data.group_order" then return function() return setmetatable({}, Any) end end
end)
-- 1 dp is 1 px here, and a letter is 6 px wide.
package.preload["device"] = function() return { screen = { scaleBySize = function(_, n) return math.floor(n) end } } end
package.preload["ffi/blitbuffer"] = function() return { COLOR_BLACK = "black", COLOR_WHITE = "white", Color8 = function(v) return v == 0x70 and "dark" or v == 0xC4 and "grey" or v end } end
package.preload["lumina.i18n"] = function() return function(s) return s end end
local function class(proto)
    proto.extend = function(_, o) return class(o) end
    proto.new = function(_, o) return setmetatable(o or {}, { __index = proto }) end
    return proto
end
for _i, name in ipairs({ "horizontalgroup", "horizontalspan", "widget" }) do
    package.preload["ui/widget/" .. name] = function() return class({}) end
end
package.preload["ui/widget/textwidget"] = function()
    return class({ getSize = function(self) return { w = 6 * #self.text, h = 12 } end })
end
local state = {}     -- [file] = { status, percent }
package.preload["lumina.data.mybooks"] = function()
    return { resolve = function(entries)
        for _i, e in ipairs(entries) do
            local s = state[e.file] or { "unread" }
            e.status, e.percent, e.read = s[1], s[2], s[1] == "finished" or s[1] == "reading" and s[2] == 1 and not s.marked
        end
    end }
end
local shown = true
package.preload["lumina.data.prefs"] = function() return { get = function(name) assert(name == "group_show") return shown end } end
package.preload["lumina.ui.pictures"] = function() return { tone = function(v) return v end } end
local GP = require("lumina.ui.group_progress")
local function parts(p) return table.concat(p.parts, " ") end

assert(GP.of({ "a", "b" }, true) == nil and GP.of({}, true) == nil, "nothing read: no bar")
state = { a = { "finished", 1 }, c = { "finished", 0.4 }, d = { "reading", 0.5 }, e = { "onhold", 0.2 }, f = { "reading" } }
local p = GP.of({ "a", "b", "c", "d" }, true)
assert(p.read == 2 and p.total == 4 and parts(p) == "1 0 1 0.5", "a series keeps the order of its volumes: " .. parts(p))
p = GP.of({ { file = "b" }, { file = "e" }, { file = "d" }, { file = "a" } })
assert(p.read == 1 and parts(p) == "1 0.5 0.2 0", "elsewhere what was read goes first: " .. parts(p))
shown = false
assert(GP.of({ "a", "b", "c", "d" }, true) == nil, "turned off in Settings: only how many books")
shown = true
state.g = { "reading", 1, marked = true }
assert(GP.of({ "g", "b" }, true).parts[1] < 1 and GP.of({ "g", "b" }, true).read == 0, "marked as being read at its last page: not a whole piece")
state.g.marked = nil
assert(GP.of({ "g", "b" }, true).read == 1, "read to the end, though nobody marked it: read, as in the lists")
assert(GP.of({ "f" }, true) == nil, "opened, but not a page read")

-- the bar: painted inside its room, one piece for each book, or one for all when they do not fit
local function paint(books, w)
    local out = {}
    GP.bar(GP.of(books, true), w, 4):paintTo({ paintRoundedRect = function(_, x, _y, rw, _h, color)
        assert(x >= 100 and x + rw <= 100 + w and rw > 0, "inside the bar: " .. x .. "+" .. rw)
        out[#out + 1] = { x = x, w = rw, color = color }
    end }, 100, 0)
    return out
end
local drawn = paint({ "a", "b", "d" }, 130)
assert(#drawn == 4 and drawn[1].color == "black" and drawn[2].color == "grey" and drawn[3].color == "grey" and drawn[4].color == "black")
assert(drawn[4].x == drawn[3].x and math.abs(drawn[4].w - drawn[3].w / 2) <= 1, "half a piece")
-- on short pieces, what is being read is one whole dark piece: what was read of it was a dot
drawn = paint({ "a", "d", "e", "b" }, 100)
assert(#drawn == 4 and drawn[1].color == "black" and drawn[2].color == "dark" and drawn[3].color == "dark" and drawn[4].color == "grey",
    "a loose dot in a short piece")
for i = 2, 4 do assert(math.abs(drawn[i].w - drawn[1].w) <= 1, "all as wide") end
local many = {}
for i = 1, 40 do many[i] = i <= 10 and "a" or "b" end
drawn = paint(many, 100)
assert(#drawn == 2 and drawn[1].w == 100 and drawn[2].w == 25, "too many books: one bar, a quarter of it")

-- the words
local function words(books, w, short)
    local line = GP.line(GP.of(books, true), #books, w, short)
    if line.text then return line.text, nil end
    local used = 0
    for _i, part in ipairs(line) do used = used + (part.width or part.w or part:getSize().w) end
    assert(used <= w, "no wider than its room")
    return line[3].text, line[1].w
end
assert(words({ "b" }, 200) == "1 book" and words({ "b", "h" }, 200) == "2 books")
assert(words({ "a" }, 200) == "1 book, read" and words({ "d" }, 200) == "1 book, being read")
assert(words({ "a", "b" }, 200) == "1 of 2 read" and words({ "a", "b" }, 100, true) == "1 of 2")
assert(words({ "a", "c" }, 200) == "2 of 2 read" and words({ "a", "c" }, 100, true) == "2 of 2", "all read: with how many they are")
assert(select(2, words({ "a", "b" }, 900)) == 150, "in a list the bar does not grow with the screen")
local text, bar = words({ "a", "b" }, 50, true)
assert(text == "1 of 2" and bar == nil, "a very narrow cover has only the words")

-- the same words with no bar, for a card or a menu
for books, want in pairs({ ["a b"] = "1 of 2 read", ["b h"] = "2 books", ["b"] = "1 book", ["a"] = "1 book, read", ["a c"] = "2 of 2 read" }) do
    local list = {}
    for name in books:gmatch("%a") do list[#list + 1] = name end
    local got = GP.words(GP.of(list), #list)
    assert(got == want and words(list, 900) == want, books .. ": " .. got)
end
shown = false
assert(GP.words(GP.of({ "a", "b" }), 2) == "2 books", "turned off in Settings")
shown = true

-- a folder with no books says what it has
local inside
package.loaded["libs/libkoreader-lfs"] = nil
package.preload["libs/libkoreader-lfs"] = function() return { dir = function(path)
    assert(path == "/x")
    if not inside then error("no such folder") end
    local i = 0
    return function() i = i + 1 return inside[i] end
end } end
inside = { ".", "..", ".hidden", "Book.sdr", "photo.jpg", "Sub" }
assert(GP.things("/x") == "2 items", GP.things("/x"))
inside = { ".", "..", "one" }
assert(GP.things("/x") == "1 item")
inside = { ".", ".." }
assert(GP.things("/x") == "Empty")
inside = nil
assert(GP.things("/x") == "Empty", "a folder that is gone")
assert(GP.line(nil, "2 items", 200).text == "2 items" and GP.line(nil, "Empty", 100, true).text == "Empty")

-- For a narrow place, the same in fewer words; and the bar of a black place, with its greys the other way round.
state = { a = { "finished", 1 }, d = { "reading", 0.5 } }
shown = true
p = GP.of({ "a", "d", "b" }, true)
assert(GP.words(p, 3) == "1 of 3 read" and GP.words(p, 3, true) == "1 of 3")
assert(GP.words(GP.of({ "d" }), 1) == "1 book, being read" and GP.words(GP.of({ "d" }), 1, true) == "1 book" and GP.words(nil, 3, true) == "3 books"
    and GP.words(nil, "Empty", true) == "Empty")
local colors = {}
GP.bar(p, 100, 4, true):paintTo({ paintRoundedRect = function(_, _x, _y, _w, _h, color) colors[#colors + 1] = color end }, 0, 0)
assert(table.concat(colors, " ") == "white 168 88", table.concat(colors, " "))
print("ok")
