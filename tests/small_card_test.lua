-- Run from the plugin folder: luajit tests/small_card_test.lua
-- The cards of a letter and of a number (ui/letter_card.lua, ui/number_card.lua): that everything is in the box and the box on
-- the screen, what a tap does, and that only their own area is refreshed, twice when they open.
package.path = "./?.lua;" .. package.path
local W, H, scale = 1272, 1696, 2
local Geom = {}
Geom.__index = Geom
function Geom.new(_g, o) return setmetatable(o, Geom) end
function Geom.copy(a) return Geom:new{ x = a.x, y = a.y, w = a.w, h = a.h } end
function Geom.intersectWith(a, b) return a.x < b.x + math.max(b.w, 1) and b.x < a.x + math.max(a.w, 1) and a.y < b.y + math.max(b.h, 1) and b.y < a.y + math.max(a.h, 1) end
local Screen = { getWidth = function() return W end, getHeight = function() return H end, scaleBySize = function(_s, n) return math.ceil(n * scale) end }
local asked, later, stack = {}, {}, {}
local function class(base)
    base = base or {}
    function base:extend(o) o = o or {} o.__index = o return class(setmetatable(o, { __index = self })) end
    function base:new(o) o = setmetatable(o or {}, { __index = self }) if o.init then o:init() end return o end
    return base
end
local function face(n) return { size = n * scale } end
local freed = 0
local function widget(w, h, o)
    o.getSize = function() return { w = w, h = h } end
    o.free = function() freed = freed + 1 end
    o.paintTo = function() end
    return o
end
for name, value in pairs({
    ["ffi/blitbuffer"] = { COLOR_BLACK = "black", COLOR_WHITE = "white" },
    device = { screen = Screen, hasKeys = function() return true end, input = { group = { Back = "back" } } },
    ["ui/geometry"] = Geom, ["ui/gesturerange"] = { new = function(_g, o) return o end },
    ["ui/widget/container/inputcontainer"] = class(),
    ["ui/widget/textwidget"] = { new = function(_t, o)
        local w = math.ceil(select(2, o.text:gsub("[^\128-\191]", "")) * o.face.size * 0.6)
        return widget(math.min(w, o.max_width or w), math.ceil(o.face.size * 1.36), { text = o.text, color = o.fgcolor })
    end },
    ["ui/uimanager"] = { _window_stack = stack,
        show = function(_u, w, mode, area) asked[#asked + 1] = { "show", mode, area } stack[1] = { widget = w } end,
        close = function(_u, w, mode, area) asked[#asked + 1] = { "close", mode, area } stack[1] = nil w:onCloseWidget() end,
        setDirty = function(_u, _w, mode, area) asked[#asked + 1] = { "dirty", mode, area } end,
        scheduleIn = function(_u, _s, fn) later[#later + 1] = fn end,
    },
    ["ui/widget/horizontalgroup"] = {}, ["ui/widget/horizontalspan"] = {}, ["ui/widget/overlapgroup"] = {}, ["ui/widget/verticalgroup"] = {},
    ["ui/widget/verticalspan"] = {}, ["lumina.data.prefs"] = {}, ["lumina.ui.metrics"] = {},
    ["lumina.i18n"] = function(s) return s end,
    ["lumina.ui.widgets"] = { face = face, titleFace = face },
    ["lumina.ui.option_sheet"] = { iconWidget = function(_name, size) return widget(size, size, {}) end },
}) do package.loaded[name] = value end
local LetterCard, NumberCard = require("lumina.ui.letter_card"), require("lumina.ui.number_card")

local function check(want, got, what) assert(got == want, (what or "") .. ": " .. tostring(got) .. "   and not   " .. tostring(want)) end
local function inside(a, b) return a.x >= b.x and a.y >= b.y and a.x + a.w <= b.x + b.w and a.y + a.h <= b.y + b.h end
local function apart(a, b) return a.x + a.w <= b.x or b.x + b.w <= a.x or a.y + a.h <= b.y or b.y + b.h <= a.y end
local function sound(card, what)
    assert(inside(card.box, { x = 0, y = 0, w = W, h = H }), what .. ": off the screen")
    for i, hit in ipairs(card.hits) do
        assert(inside(hit.rect, card.box), what .. ": " .. hit.text .. " is out of the box")
        for j = 1, i - 1 do assert(apart(hit.rect, card.hits[j].rect), what .. ": " .. hit.text .. " and " .. card.hits[j].text) end
    end
    for _i, d in ipairs(card.drawn) do
        local s = d.widget:getSize()
        assert(inside({ x = d.x, y = d.y, w = s.w, h = s.h }, card.box), what .. ": " .. tostring(d.widget.text) .. " is out of the box")
    end
end
local function tap(card, x, y) card:onTapCard(nil, { pos = Geom:new{ x = x, y = y, w = 0, h = 0 } }) end
local function press(card, text)
    for _i, hit in ipairs(card.hits) do
        if hit.text == text then return tap(card, hit.rect.x + hit.rect.w / 2, hit.rect.y + hit.rect.h / 2) end
    end
    error("nothing to tap: " .. text)
end
local function letters(from, to) local out = {} for c = from:byte(), to:byte() do out[#out + 1] = string.char(c) end return out end
local function settle() for i = 1, #later do later[i]() end later = {} end

local SCREENS = { { 1272, 1696, 2.12 }, { 1696, 1272, 2.12 }, { 600, 800, 1 }, { 800, 600, 1 }, { 480, 320, 0.8 } }
local function button() return Geom:new{ x = W * 0.72, y = H * 0.14, w = W * 0.09, h = H * 0.045 } end

-- ── The letters ──
local picked
local function open(list, here) return LetterCard.show{ letters = list, here = here, anchor = button(), on_pick = function(c) picked = c end } end
for _i, s in ipairs(SCREENS) do
    W, H, scale = s[1], s[2], s[3]
    for _j, n in ipairs{ 1, 2, 7, 8, 12, 15, 22, 26, 60, 400 } do
        local list = {}
        for i = 1, n do list[i] = n <= 26 and string.char(64 + i) or "字" .. i end
        local card = open(list)
        sound(card, W .. "x" .. H .. ", " .. n .. " letters")
        if n <= 26 then check(n, #card.hits, "all the letters") end
        card:onClose()
    end
end
W, H, scale = 1272, 1696, 2.12
asked, later = {}, {}
local card = open(letters("A", "Z"), { B = true })
check(7, card.cols, "26 in lines of")
check("fast", asked[1][2], "opens in") check(card.box, asked[1][3], "with its own area")
settle()
check(2, #asked, "and once more, in case the first is lost") check("fast", asked[2][2], "in the same mode")
for _i, c in ipairs(card.cells) do check(c == card.cells[2], c.on == true, "only B is in black") end
press(card, "M")
check("M", picked) check("close", asked[3][1]) check("ui", asked[3][2]) check(card.box, asked[3][3], "closes with its own area")
picked, card = nil, open(letters("A", "V"))
tap(card, card.box.x + card.box.w - 20, card.box.y + card.box.h - 20)
assert(stack[1] and not picked, "a tap on an empty place of the card leaves it open")
tap(card, 10, H - 10)
assert(not stack[1] and not picked, "a tap outside closes it, and nothing is chosen")

-- ── The number ──
local got, times, other
local function goal(value, o)
    got, times, other = nil, 0, nil
    o = o or {}
    return NumberCard.show{
        title = "Daily goal", value = value, min = 1, max = o.max or 720, step = o.step or 5, usual = { 5, 10, 15, 20, 30, 45, 60, 90 },
        unit = function() return "minutes a day" end, note = function(n) return n .. " x 7 min a week" end,
        anchor = Geom:new{ x = W * 0.05, y = H * 0.17, w = W * 0.9, h = H * 0.19 }, near = W * 0.9,
        on_pick = function(n) got, times = n, times + 1 end, on_other = function(n) other = n end,
    }
end
for _i, s in ipairs(SCREENS) do
    W, H, scale = s[1], s[2], s[3]
    if H > 400 then
        local c = goal(365)
        sound(c, W .. "x" .. H .. ", a number")
        c:onClose()
    end
end
W, H, scale = 1272, 1696, 2.12
card = goal(30)
assert(card.box.x + card.box.w <= math.ceil(W * 0.95), "it does not go past the side of what it belongs to")
press(card, "45")
check(45, got, "a usual number") check(1, times) assert(not stack[1], "and it closes")
card = goal(30)
press(card, "plus") press(card, "plus")
check(40, card.value) assert(stack[1] and times == 0, "+ leaves it open, and nothing is chosen yet")
tap(card, 5, H - 5)
check(40, got, "closing it chooses") check(1, times)
card = goal(30) press(card, "plus") press(card, "minus") card:onClose()
check(0, times, "the same number as before is no choice")
card = goal(22) press(card, "plus") check(25, card.value) press(card, "minus") check(20, card.value, "to a multiple") card:onClose()
card = goal(5) press(card, "minus") check(1, card.value, "not under the least") press(card, "minus") check(1, card.value) card:onClose()
card = goal(718) press(card, "plus") check(720, card.value, "nor over the most") card:onClose()
card = goal(6, { step = 1 }) press(card, "plus") check(7, card.value) press(card, "other")
check(7, other, "Other starts from what is there") check(0, times)
-- what − and + send to the panel
card = goal(33) asked = {} press(card, "plus")
check(1, #asked) check("fast", asked[1][2])
assert(asked[1][3].h < card.box.h * 0.6, "35 is not one of the usual ones: only the number changes")
asked = {} press(card, "minus")
assert(asked[1][3].h > card.box.h * 0.6 and asked[1][3].h < card.box.h, "30 is: they change too")
local n, before = #card.drawn, freed
card:onClose()
check(n, freed - before, "everything it had is freed")
print("small cards: ok")
