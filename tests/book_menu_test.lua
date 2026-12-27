-- Run from the plugin folder: luajit tests/book_menu_test.lua
-- The menu of holding a book or a folder (ui/book_menu.lua): what it has and in which order, that it stays on the screen
-- and off what was held, and that only its own area is refreshed.
package.path = "./?.lua;" .. package.path
local W, H, scale = 1272, 1696, 2
local function geom(o)
    function o.intersectWith(a, b) return a.x < b.x + math.max(b.w, 1) and b.x < a.x + math.max(a.w, 1) and a.y < b.y + math.max(b.h, 1) and b.y < a.y + math.max(a.h, 1) end
    return o
end
local Screen = { getWidth = function() return W end, getHeight = function() return H end, scaleBySize = function(_s, n) return math.ceil(n * scale) end }
local asked = {}
local function widget(w, h, o)
    o = o or {}
    function o.getSize() return { w = w, h = h } end
    function o.free() end
    function o.paintTo() end
    return o
end
local function face(n) return { size = n * scale } end
-- letters half as wide as they are high
local function wide(text, f) return math.ceil(select(2, text:gsub("[^\128-\191]", "")) * f.size * 0.5) end
local function textWidget(o)
    local w = wide(o.text, o.face)
    return widget(o.max_width and math.min(w, o.max_width) or w, math.ceil(o.face.size * 1.36), { text = o.text, size = o.face.size, cut = o.max_width and w > o.max_width })
end
for name, value in pairs({
    ["ffi/blitbuffer"] = { COLOR_BLACK = "black", COLOR_WHITE = "white" },
    device = { screen = Screen, hasKeys = function() return true end, isTouchDevice = function() return true end, input = { group = { Back = "back" } } },
    ["ui/geometry"] = { new = function(_g, o) return geom(o) end },
    ["ui/gesturerange"] = { new = function(_g, o) return o end },
    ["ui/widget/container/inputcontainer"] = { extend = function(_c, class)
        class.__index = class
        function class:new(o) setmetatable(o, class) o:init() return o end
        return class
    end },
    ["ui/widget/textwidget"] = { new = function(_t, o) return textWidget(o) end },
    ["ui/uimanager"] = {
        show = function(_u, menu, mode, area) asked[#asked + 1] = { "show", mode, area } menu.open = true end,
        close = function(_u, menu, mode, area) asked[#asked + 1] = { "close", mode, area } menu.open = false menu:onCloseWidget() end,
    },
    ["libs/libkoreader-lfs"] = { attributes = function(path) return not path:find("missing") and "file" or nil end, dir = function() error("no folder") end },
    ["lumina.i18n"] = function(s) return s end,
    ["lumina.meta"] = { icon = function(name) return name end },
    ["ui/widget/horizontalgroup"] = {}, ["ui/widget/horizontalspan"] = {}, ["ui/widget/overlapgroup"] = {}, ["ui/widget/verticalgroup"] = {},
    ["ui/widget/verticalspan"] = {}, ["lumina.data.prefs"] = {}, ["lumina.ui.metrics"] = {},
    ["lumina.ui.widgets"] = { face = face, titleFace = face },
    ["lumina.ui.option_sheet"] = { iconWidget = function(name, size, color) assert(color == "black") return widget(size, size, { icon = name }) end },
    ["lumina.ui.refresh"] = { settle = function(_w, area, mode) asked[#asked + 1] = { "settle", mode, area } end },
    ["lumina.ui.home_kit"] = { title = function(text, tries, w, _align, paper)
        assert(paper == "white", "nothing grey in it")
        local lines = math.min(#tries, math.ceil(wide(text, face(tries[1][1])) / w))
        return widget(w, lines * 25 * scale, { text = text })
    end },
    ["lumina.data.bookinfo"] = { get = function(file) return { title = file:match("([^/]+)%."), authors = "Frank Herbert" } end },
    ["lumina.data.queue"] = { on = function() return false end },
}) do package.loaded[name] = value end
local Menu = require("lumina.ui.book_menu")

local function check(want, got) assert(got == want, tostring(got) .. "   and not   " .. tostring(want)) end
local function names(menu)
    local out = {}
    for i, hit in ipairs(menu.hits) do out[i] = hit.text end
    return table.concat(out, " | ")
end
local function inside(a, b) return a.x >= b.x and a.y >= b.y and a.x + a.w <= b.x + b.w and a.y + a.h <= b.y + b.h end
local function apart(a, b) return a.x + a.w <= b.x or b.x + b.w <= a.x or a.y + a.h <= b.y or b.y + b.h <= a.y end
-- everything of it is on the screen and in the box, and no two things to tap touch
local function sound(menu, what)
    assert(inside(menu.box, { x = 0, y = 0, w = W, h = H }), what .. ": off the screen")
    for i, hit in ipairs(menu.hits) do
        assert(inside(hit.rect, menu.box), what .. ": " .. hit.text .. " is out of the box")
        for j = 1, i - 1 do assert(apart(hit.rect, menu.hits[j].rect), what .. ": " .. hit.text .. " and " .. menu.hits[j].text) end
    end
    for _i, d in ipairs(menu.drawn) do
        local s = d.widget:getSize()
        assert(inside({ x = d.x, y = d.y, w = s.w, h = s.h }, menu.box), what .. ": " .. tostring(d.widget.text or d.widget.icon) .. " is out of the box")
    end
end
local function tap(menu, x, y) menu:onTapMenu(nil, { pos = geom{ x = x, y = y, w = 0, h = 0 } }) end
local function center(rect) return rect.x + rect.w / 2, rect.y + rect.h / 2 end
local function row(text, more)
    local o = { text = text, icon = "book-open", action = function() end }
    for k, v in pairs(more or {}) do o[k] = v end
    return o
end

-- ── A book ──
local cover = geom{ x = 660, y = 760, w = 240, h = 360 }
local book = Menu.show{ file = "/books/Dune.epub", anchor = cover, near = 780 }
sound(book, "a book")
check("Dune | Details | Annotations | Collections | Edit", names(book))
for i = 3, 5 do check(book.hits[2].rect.y, book.hits[i].rect.y) end      -- (side by side)
assert(book.box.y >= cover.y + cover.h, "under the cover")
check(cover.x + cover.w, book.box.x + book.box.w)
check("Dune | Details | Annotations | Collections | Edit | Select", names(Menu.show{ file = "/books/Dune.epub", on_select = function() end }))

-- Only its area is refreshed: twice in the quick mode when it opens, once when it closes.
asked = {}
book = Menu.show{ file = "/books/Dune.epub", anchor = cover }
tap(book, 5, 5)
check(false, book.open)
check(3, #asked)
for i, want in ipairs{ "show fast", "settle fast", "close ui" } do
    check(want, asked[i][1] .. " " .. asked[i][2])
    check(book.box, asked[i][3])
end

-- ── A folder: what to read, the tiles, the rows, and what deletes at the end ──
local order = { row("Delete", { danger = true }), row("Continue", { note = "Dune, 42%" }), row("Pin", { tile = true }), row("Rename", { tile = true }), row("Set as home") }
local folder = Menu.show{ items = order, anchor = geom{ x = 64, y = 340, w = 1144, h = 230 }, near = 636,
    header = { title = "Classics", subtitle = "3 books", action = function() end } }
sound(folder, "a folder")
check("Classics | Continue | Pin | Rename | Set as home | Delete", names(folder))
check(4, #folder.lines)
check(636, folder.box.x + folder.box.w / 2)         -- (a row is wider than the box: it is under the finger)
check("Classics", names(Menu.show{ items = {}, header = { title = "Classics", action = function() end } }))      -- (nothing to do with it but open it)
check("", names(Menu.show{ items = {}, header = { title = "Classics" } }))

-- A name with many letters: the box gets wider, then the name has two lines.
local long = Menu.show{ items = {}, header = { title = ("Tsukimichi "):rep(5) .. "Vol 08", action = function() end } }
sound(long, "a long name")
check(400 * scale, long.box.w)
assert(long.box.h > Menu.show{ items = {}, header = { title = "Dune", action = function() end } }.box.h)

-- ── The selection mode ──
local ran
local function selection(n)
    return Menu.show{ selected = n, anchor = geom{ x = 1070, y = 240, w = 80, h = 70 }, items = {
        row("Status", { tile = true }), row("Copy", { tile = true }), row("Move", { tile = true }),
        row("Select all", { always = true, action = function() ran = "all" end }), row("Delete them", { danger = true }),
    } }
end
check("Select all", names(selection(0)))
check("Status | Copy | Move | Select all | Delete them", names(selection(2)))
check("No books selected", selection(0).drawn[1].widget.text)
check("1 book selected", selection(1).drawn[1].widget.text)
check("2 books selected", string.format(selection(2).drawn[1].widget.text, 2))

-- What is tapped runs after the menu was closed; a tap on the box and on nothing leaves it open.
local menu = selection(0)
tap(menu, menu.box.x + 40, menu.box.y + 20)
check(true, menu.open)
menu.hits[1].action = function() ran = menu.open end
tap(menu, center(menu.hits[1].rect))
check(false, ran)
check(0, #menu.widgets)

-- ── Names that are too long for a tile: a smaller letter, the same for all of them, and none is cut ──
local tiles = {}
for i, name in ipairs{ "Detalles", "Anotaciones", "Colecciones", "Editar" } do tiles[i] = row(name, { tile = true }) end
local spanish = Menu.show{ items = tiles }
sound(spanish, "long names")
local size
for _i, d in ipairs(spanish.drawn) do
    if d.widget.text then
        assert(not d.widget.cut, d.widget.text .. " is cut")
        check(size or d.widget.size, d.widget.size)
        size = d.widget.size
    end
end
assert(size < 14 * scale, "it got smaller")
tiles[2].text = ("Anotaciones"):rep(9)
sound(Menu.show{ items = tiles }, "a name that never fits")
sound(Menu.show{ items = { tiles[1], tiles[2] } }, "a name that never fits, beside its icon")

-- ── On any screen, for things of any size anywhere: off what was held whenever there is room under, over or beside it ──
for _i, s in ipairs{ { 1272, 1696, 2 }, { 1696, 1272, 2 }, { 600, 800, 1 }, { 800, 600, 1 }, { 1072, 1448, 1.8 } } do
    W, H, scale = s[1], s[2], s[3]
    for _j, count in ipairs{ 0, 1, 4, 12 } do
        local items = { row("Pin", { tile = true }), row("Collections", { tile = true }), row("Delete", { danger = true }) }
        for i = 1, count do items[#items + 1] = row("Row " .. i, { note = i % 2 == 0 and ("note "):rep(i) or nil }) end
        for _k, part in ipairs{ { 0.2, 0.2 }, { 0.44, 0.42 }, { 0.9, 0.13 }, { 1, 1 } } do
            for i = 0, 4 do for j = 0, 4 do
                local a = geom{ w = math.floor(W * part[1]), h = math.floor(H * part[2]) }
                a.x, a.y = math.floor((W - a.w) * i / 4), math.floor((H - a.h) * j / 4)
                local m = Menu.show{ items = items, anchor = a, near = a.x + a.w / 2, header = { title = "Name", subtitle = "12 books", action = function() end } }
                local what = ("%dx%d, %d rows, at %d %d"):format(W, H, count, a.x, a.y)
                sound(m, what)
                local b, air = m.box, 12 * scale
                if H - a.y - a.h >= b.h + air or a.y >= b.h + air or W - a.x - a.w >= b.w + air or a.x >= b.w + air then
                    assert(apart(b, a), what .. ": it covers what was held")
                end
            end end
        end
    end
end
print("menu of a book: ok")
