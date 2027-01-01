-- Run from the plugin folder: luajit tests/group_card_test.lua
-- The picture of a group of books (ui/group_card.lua, ui/case_card.lua): one choice for all of them, which books have their covers
-- in it (those are the ones that are read), and that in a grid it never takes the place of the foot that was chosen for them.
package.path = "./?.lua;" .. package.path
local look, state, empty = "mosaic", {}, false
local function class(base)
    base = base or {}
    function base:extend(o) o = o or {} o.__index = o return class(setmetatable(o, { __index = self })) end
    function base:new(o) o = setmetatable(o or {}, { __index = self }) if o.init then o:init() end return o end
    return base
end
local function widget(kind, o) o = o or {} o.kind = kind o.getSize = function() return { w = 10, h = 10 } end o.free = function() end return o end
local anything = setmetatable({}, { __index = function(_, k) return function(...) return widget(k, { args = { ... } }) end end })
for _i, name in ipairs({ "ui/widget/container/centercontainer", "ui/widget/horizontalgroup", "ui/widget/horizontalspan",
    "lumina.data.genre_icons", "lumina.ui.action_icon", "lumina.ui.option_sheet", "lumina.ui.pictures", "lumina.ui.widgets" }) do package.loaded[name] = anything end
for name, value in pairs({
    ["ffi/blitbuffer"] = { Color8 = function(v) return v end, COLOR_BLACK = 0, COLOR_WHITE = 255 },
    device = { screen = { scaleBySize = function(_s, n) return math.ceil(n * 2) end } },
    ["ui/geometry"] = { new = function(_g, o) return o end }, ["ui/widget/widget"] = class(),
    ["lumina.data.prefs"] = { choice = function(k) assert(k == "group_picture", k) return look end, get = function() return true end },
    ["lumina.data.mybooks"] = { resolve = function(entries) for _i, e in ipairs(entries) do e.status = state[e.file] end return entries end },
    ["lumina.ui.case_art"] = { current = function(entries)
        for i, e in ipairs(entries) do if e.status == "reading" then return i end end
        return 1
    end },
    ["lumina.ui.folder_card"] = { build = function(file, w, h, o) return widget("sheets", { file = file, w = w, h = h, o = o }) end },
    ["lumina.ui.group_foot"] = { build = function(o) return widget("foot", { o = o }) end, empty = function() empty = true end },
    ["lumina.ui.mosaic_cover"] = { build = function(l, files, w, h) return widget(l, { files = files, w = w, h = h }) end },
    ["lumina.ui.group_progress"] = { of = function(files) return #files end },
    ["lumina.ui.rounded"] = { enabled = function() return false end, cover = function(file, w, h) return widget("plain", { file = file, w = w, h = h }) end },
}) do package.loaded[name] = value end
local GroupCard = require("lumina.ui.group_card")
local function check(want, got, what) assert(got == want, (what or "") .. ": " .. tostring(got) .. "   and not   " .. tostring(want)) end
local function books(n) local t = {} for i = 1, n do t[i] = "b" .. i end return t end

-- Which covers it shows: those, and no others, are read.
for l, n in pairs({ mosaic = 3, four = 4, plain = 1, sheets = 1 }) do
    look = l
    check(table.concat(books(n), " "), table.concat(GroupCard.covers(books(30)), " "), l)
    check("b1", table.concat(GroupCard.covers(books(1)), " "), l)
end
-- The pile: the book the reader is at and the ones after it.
look = "band"
check("b1 b2 b3 b4 b5", table.concat(GroupCard.covers(books(400)), " "))
state = { b39 = "reading" }
check("b39 b40 b1 b2 b3", table.concat(GroupCard.covers(books(40)), " "))
check("b1 b2", table.concat(GroupCard.covers(books(2)), " "))
state = {}

-- Beside a text there is only the picture, asked for by its own part; one book alone is its cover.
for _i, l in ipairs({ "band", "mosaic", "four", "plain" }) do
    look = l
    local card = GroupCard.build("Name", 9, books(9), 200, 380, { compact = true })
    if l == "plain" then check("b1", card.cover.file, l) elseif l == "band" then check(9, #card.cover.files) else check(9, #card.cover.files, l) check(l, card.cover.kind) end
    check(200, card.pic_w, l .. ": in the shape of a cover")
    check(120, GroupCard.build("Name", 9, books(9), 200, 180, { compact = true }).pic_w, l .. ": also in a low place")
    check("plain", GroupCard.build("Name", 1, books(1), 200, 380, { compact = true }).cover.kind, l .. ", one book")
    local none = GroupCard.build("Name", 0, {}, 200, 380, { icon = "folder", compact = true })
    check(nil, none.cover, l .. ", no books")
    empty = false
    none:paintTo({}, 0, 0)
    check(true, empty, l .. ": the icon of what it is")
end
look = "sheets"
check("sheets", GroupCard.build("Name", 9, books(9), 200, 380, { compact = true }).kind)

-- In a grid the picture only says which covers there are and what is behind them: all of them have the foot of Settings > Books and covers, also a
-- series among the books, one book alone and a group with none.
for _i, l in ipairs({ "band", "sheets", "mosaic", "four", "plain" }) do
    look = l
    local p = { read = 1 }
    local o = GroupCard.build("Name", 9, books(9), 200, 380, { mark = "wand", icon = "tags", progress = p })
    check("foot", o.kind, l) o = o.o
    check("Name 9 wand tags " .. l, table.concat({ o.name, o.count, o.mark, o.icon, o.look }, " "))
    check(p, o.progress, l) check(200, o.w) check(380, o.h) check("b1", o.files[1])
    check(nil, o.foot, l .. ": it does not choose the foot")
    check(l == "sheets", o.sheets, l) check(l == "band" and "b2 b3 b4 b5" or nil, o.behind and table.concat(o.behind, " "), l)
    local one = GroupCard.build("Name", 1, books(1), 200, 380, {})
    check("foot", one.kind, l .. ", one book") check(nil, one.o.behind, l .. ", nothing behind it")
    check("foot", GroupCard.build("Name", "Empty", {}, 200, 380, {}).kind, l .. ", no books")
    local tile = GroupCard.series("Series", books(5), 200, 300)
    check("foot", tile.kind, l) check("Series 5 5 200 300", table.concat({ tile.o.name, tile.o.count, tile.o.progress, tile.o.w, tile.o.h }, " "), l)
end
print("ok")
