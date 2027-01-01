-- Run from the plugin folder: luajit tests/home_actions_test.lua
-- The Actions card: every button is inside the block, on no other and wide enough for a finger, for any number of them, alone and
-- beside another card; a place that is left has the "+"; and a button follows what it switches.
package.path = "./?.lua;" .. package.path
package.preload["lumina.i18n"] = function() return setmetatable({}, { __call = function(_, s) return s end }) end
local data, on, ran, later = {}, {}, {}, {}
G_reader_settings = {
    readSetting = function(_, k) return data[k] end, saveSetting = function(_, k, v) data[k] = v end,
    delSetting = function(_, k) data[k] = nil end, isTrue = function(_, k) return data[k] == true end,
}
local function U(n) return math.ceil(n * 2.12) end
local drawn
local function widget(o, w, h) o = o or {} o.getSize = function() return { w = w or o.width or 40, h = h or o.height or 30 } end o.free = function() end return o end
local Text = { new = function(_, o) return widget(o, math.min(o.max_width or 1e9, #o.text * 15), 36) end }
local fakes = {
    ["ffi/blitbuffer"] = { COLOR_BLACK = 0, COLOR_WHITE = 255 },
    ["ui/widget/textwidget"] = Text,
    ["ui/uimanager"] = { scheduleIn = function(_, _s, fn) later[#later + 1] = fn end },
    ["lumina.ui.action_icon"] = { widget = function(_, size) return widget({}, size, size) end },
    ["lumina.ui.canvas"] = { of = function() return {
        box = function(_, x, y, w, h, grey) drawn[#drawn + 1] = { x = x, y = y, w = w, h = h, grey = grey, texts = {} } end,
        put = function(_, child, x, y)
            local b, s = drawn[#drawn], child:getSize()
            assert(x >= b.x and y >= b.y and x + s.w <= b.x + b.w + 1 and y + s.h <= b.y + b.h + 1, "out of its button")
            if child.text then b.texts[#b.texts + 1] = child.text end
        end } end },
    ["lumina.ui.home_card"] = { wide = function(o) return o.w >= 2 * o.h or o.w >= U(420) end },
    ["lumina.ui.home_kit"] = { U = U, icon = function(_, size) return widget({}, size, size) end },
    ["lumina.ui.widgets"] = { face = function(n) return n end, inverted = function(w) return w end },
    ["lumina.ui.actions"] = {
        state = function(id) return on[id] end, title = function(id) return id end,
        run = function(id) ran[#ran + 1] = id if on[id] ~= nil then on[id] = not on[id] end return true end,
    },
}
for name, v in pairs(fakes) do package.preload[name] = function() return v end end
local CustomActions = require("lumina.data.custom_actions")
local HomeActions = require("lumina.ui.home_actions")

local function build(w, h, clear, size)
    drawn = {}
    local edge = { x = U(13), y = U(13), w = w, h = h }
    local _page, pending, spots = HomeActions.build{ w = w - 2 * edge.x, h = h - 2 * edge.y, edge = edge, clear = clear or 0, size = size }
    assert(not pending and #spots == #drawn)
    for i, a in ipairs(spots) do
        assert(a.x + edge.x > 0 and a.y + edge.y > 0 and a.x + edge.x + a.w < w and a.y + edge.y + a.h < h, "out of the block")
        assert(a.x == math.floor(a.x) and a.w == math.floor(a.w))
        for j = i + 1, #spots do
            local b = spots[j]
            assert(a.x + a.w <= b.x or b.x + b.w <= a.x or a.y + a.h <= b.y or b.y + b.h <= a.y, "two buttons over each other")
        end
    end
    return spots
end
local function count(spots) local n, plus = 0, 0 for _i, s in ipairs(spots) do if s.action then n = n + 1 else plus = plus + 1 end end return n, plus end

-- None yet: the "+", with its name
local spots = build(1152, 420)
assert(#spots == 1 and not spots[1].action and drawn[1].texts[1] == "New action" and spots[1].w > 1000 and spots[1].h > 300)
for i = 1, 12 do
    assert(CustomActions.save{ name = i % 3 == 0 and "A long name of an action that has no end" or "Act" .. i, kind = "action", action = "a" .. i })
    for _j, size in ipairs({ { 1152, 420, true }, { 566, 420, false }, { 1576, 300, true }, { 780, 300, true }, { 545, 200, true }, { 262, 200, false } }) do
        spots = build(size[1], size[2])
        local n, plus = count(spots)
        assert(n == math.min(i, size[3] and 10 or 6), i .. " in " .. size[1])
        local cols, rows = HomeActions.grid(n, size[3])
        assert(plus == ((n < cols * rows) and 1 or 0) and cols * rows - n <= 1, "at most one place is left, and it is for a new one")
        assert(size[1] < 560 or spots[1].w >= U(48) and spots[1].h >= U(48), "a finger")
        build(size[1], size[2], U(16))
    end
end
-- In the small places: only the icons, no "+", nothing left empty, and wide enough for a finger. One in two columns has both when
-- it is the last of an odd number.
local all = CustomActions.surfaceList("top")
for i = 0, 12 do
    for k, e in ipairs(all) do CustomActions.setShown("top", e.action.id, k <= i) end
    for _j, c in ipairs({ { 561, 225, "small", 3 }, { 270, 106, "small", 3 }, { 366, 460, "tall", 6 }, { 500, 440, "tall", 6 } }) do
        spots = build(c[1], c[2], 0, c[3])
        local n, plus = count(spots)
        assert(n == math.min(i, c[4]) and plus == (i == 0 and 1 or 0), i .. " in the " .. c[3] .. " place")
        local right, bottom, area = 0, 0, 0
        for k, s in ipairs(spots) do
            assert(i == 0 or s.bare and #drawn[k].texts == 0, "without its name")
            assert(c[1] < 300 or s.w >= U(40) and s.h >= U(40), "a finger")
            right, bottom, area = math.max(right, s.x + s.w), math.max(bottom, s.y + s.h), area + s.w * s.h
        end
        local cols, rows = HomeActions.grid(n, true, c[3])
        assert(c[3] == "small" and rows == 1 or c[3] == "tall" and (n <= 3 and cols == 1 or n > 3 and cols == 2 and rows == math.ceil(n / 2)), "the columns")
        assert(area >= (c[1] - 2 * U(10)) * (c[2] - 2 * U(10)) - U(8) * (cols * c[2] + rows * c[1]), "a place is left empty")
    end
end
for _i, e in ipairs(all) do CustomActions.setShown("top", e.action.id, true) end
assert(not build(566, 420)[1].bare, "and with their names in half of the top")
-- A long name goes on in a second line, between two words
build(566, 420)
for _i, b in ipairs(drawn) do
    if #b.texts == 2 then assert(b.texts[1] == "A long" and b.texts[2] == "name of an action that has no end", table.concat(b.texts, "|")) spots = nil end
end
assert(not spots, "one of them has two lines") spots = {}
-- (in the order and with the ones of its own page, and not of the Action center)
CustomActions.setShown("top", "act:1", false) CustomActions.moveIn("top", "act:3", -1)
assert(HomeActions.shown(false)[1].id == "act:3" and CustomActions.isShown("center", "act:1"))
local before = HomeActions.signature()
CustomActions.setShown("top", "act:3", false) assert(HomeActions.signature() ~= before, "drawn again")
for i = 4, 12 do CustomActions.setShown("top", "act:" .. i, false) end
CustomActions.setAddTileHidden(true) assert(select(2, count(build(1152, 420))) == 0) CustomActions.setAddTileHidden(false)

-- A button is black while what it switches is on; the card is drawn again when that changes, and only then
on.a2 = false
spots = build(1152, 420) assert(spots[1].action.id == "act:2" and spots[1].on == false and drawn[1].grey == 0xFF)
local changes = 0
CustomActions.tap(spots[1].action, "top", function() changes = changes + 1 end)
assert(ran[#ran] == "a2" and #later == 3)
for _i, look in ipairs(later) do look() end
assert(changes == 1 and build(1152, 420)[1].on == true and drawn[1].grey == 0x00)
later = {}
CustomActions.tap(CustomActions.get("act:4"), "top", function() error("it switches nothing") end)
assert(ran[#ran] == "a4" and #later == 0)
print("ok")
