-- Run from the plugin folder: luajit tests/group_card_test.lua
-- The picture of a group of books (ui/group_card.lua, ui/case_card.lua): one choice for all of them, which books have their covers
-- in it (those are the ones that are read), what a series that stands among the books says, and that nothing is told that is not known.
package.path = "./?.lua;" .. package.path
local look, state, asked, empty = "mosaic", {}, {}, false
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
    ["lumina.ui.case_art"] = { SPINES = 7, loose = function() return false end, current = function(entries)
        for i, e in ipairs(entries) do if e.status == "reading" then return i end end
        return 1
    end },
    ["lumina.ui.spine"] = { volume = function(n) return n and tostring(n) or nil end },
    ["lumina.ui.library_shelf"] = { bookMeta = function(file) asked[#asked + 1] = file return { title = file, series_index = file == "b3" and 3 or nil } end },
    ["lumina.ui.cover_labels"] = { count = function(child, n) return widget("label", { child = child, n = n }) end },
    ["lumina.ui.folder_card"] = { build = function(name, count, file, w, h, o) return widget("sheets", { name = name, count = count, file = file, w = w, h = h, o = o }) end },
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
-- A case: the book the reader is at with the ones after it, and the first ones.
for _i, l in ipairs({ "box", "band", "frame", "spines" }) do
    look, state = l, {}
    check("b1 b2 b3 b4 b5 b6 b7", table.concat(GroupCard.covers(books(400)), " "), l)
    state = { b39 = "reading" }
    check("b39 b40 b1 b2 b3 b4 b5 b6 b7", table.concat(GroupCard.covers(books(40)), " "), l)
    check("b1 b2", table.concat(GroupCard.covers(books(2)), " "), l)
end

-- Every drawing is asked for by its own part, with all the books; one book alone is its cover.
for _i, l in ipairs({ "box", "band", "frame", "spines", "mosaic", "four", "plain" }) do
    look = l
    local card = GroupCard.build("Name", 9, books(9), 200, 380, { compact = true })
    if l == "plain" then check("b1", card.cover.file, l) else check(9, #card.cover.files, l) end
    if card.cover.kind == nil then check(l, card.cover.look, "the case") end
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
check("sheets", GroupCard.build("Name", 9, books(9), 200, 380, {}).kind)

-- In a grid nothing is written under it: a case has the name on it, and fills its place; the others, and one book alone, have a foot.
for _i, l in ipairs({ "box", "band", "frame", "spines", "mosaic", "four", "plain" }) do
    look = l
    local p = { read = 1 }
    local card = GroupCard.build("Name", 9, books(9), 200, 380, { mark = "wand", icon = "tags", progress = p })
    if l == "mosaic" or l == "four" or l == "plain" then
        check("foot", card.kind, l)
        check("Name 9 9 wand tags " .. l, table.concat({ card.o.name, card.o.count, #card.o.files, card.o.mark, card.o.icon, card.o.look }, " "))
        check(p, card.o.progress, l) check(200, card.o.w) check(380, card.o.h)
    else
        check(l, card.cover.look) check(200, card.cover.w, l) check(380, card.cover.h, l)
    end
    check("foot", GroupCard.build("Name", 1, books(1), 200, 380, {}).kind, l .. ", one book")
    check("foot", GroupCard.build("Name", "Empty", {}, 200, 380, {}).kind, l .. ", no books")
end

-- A series among the books: a case and a card have its name on them; the covers say how many books they are, or they would be a book.
for _i, l in ipairs({ "box", "band", "frame", "spines", "mosaic", "four", "plain", "sheets" }) do
    look = l
    local tile = GroupCard.series("Series", books(5), 200, 300)
    if l == "mosaic" or l == "four" or l == "plain" then
        check("label", tile.kind, l) check(5, tile.n, l) check(200, tile.child.cover.w, l) check(300, tile.child.cover.h, l)
    elseif l == "sheets" then check(5, tile.count) check(true, tile.o.above)
    else check(l, tile.cover.look) check(200, tile.cover.w, l) check(300, tile.cover.h, l) end
end

-- In a case, only the books whose spines are seen are read; and one with no volume has no number.
look, asked, state = "spines", {}, {}
local case = GroupCard.series("Series", books(500), 200, 300).cover
check(7, #asked, "read") check(500, #case.o.members, "all of them are in the bar")
check("3", case.o.members[3].volume) check(nil, case.o.members[2].volume, "no volume, no number")
print("ok")
