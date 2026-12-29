-- Run from the plugin folder: luajit tests/tabs_card_test.lua
-- The card of Home's tabs (ui/tabs_card.lua): that everything is in the box, the box on the screen and over the button, whatever
-- the number of tabs, and that what is tapped runs once the card is closed.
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
    ["ui/widget/horizontalgroup"] = {}, ["ui/widget/horizontalspan"] = {}, ["ui/widget/verticalgroup"] = {},
    ["ui/widget/widget"] = class(), ["lumina.ui.cover_labels"] = { number = function(n)
        return { text = tostring(n), getWidth = function() return math.ceil(20 * scale) end, getHeight = function() return math.ceil(20 * scale) end }
    end },
    ["ui/widget/verticalspan"] = {}, ["lumina.data.prefs"] = {}, ["lumina.ui.metrics"] = {},
    ["ui/widget/overlapgroup"] = { new = function(_g, o) return widget(o.dimen.w, o.dimen.h, o) end },
    ["ui/widget/container/centercontainer"] = { new = function(_g, o) return widget(o.dimen.w, o.dimen.h, o) end },
    ["lumina.ui.smooth"] = { picture = function(w, h) return widget(w, h, { pill = true }) end },
    ["lumina.ui.group_card"] = { icon = function(tab) return "group-" .. tab end },
    ["lumina.i18n"] = function(s) return s end,
    ["lumina.ui.widgets"] = { face = face, titleFace = face, inverted = function(w) w.inverted = true return w end,
        fitText = function(text, sizes, max_w, o)
            local T = package.loaded["ui/widget/textwidget"]
            for i, n in ipairs(sizes) do
                local t = T:new{ text = text, face = face(n), fgcolor = o.fgcolor, max_width = i == #sizes and max_w or nil }
                t.size = n
                if t:getSize().w <= max_w then return t end
            end
        end },
    ["lumina.ui.option_sheet"] = { iconWidget = function(_name, size) return widget(size, size, {}) end },
}) do package.loaded[name] = value end
local TabsCard = require("lumina.ui.tabs_card")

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
local function settle() for i = 1, #later do later[i]() end later = {} end

local SCREENS = { { 1272, 1696, 2.12 }, { 1696, 1272, 2.12 }, { 600, 800, 1 }, { 800, 600, 1 }, { 480, 320, 0.8 } }

local ran
local function open(n, long)
    local tabs = {}
    for i = 1, n do
        tabs[i] = { text = (long and i % 3 == 0) and "A folder with quite a long name " .. i or "Tab " .. i, icon = "folder", on = i == 2,
            run = function() ran = { i, stack[1] == nil } end }
    end
    local side, w = math.ceil(34 * scale), math.ceil(150 * scale)
    return TabsCard:open{
        anchor = Geom:new{ x = math.ceil(8 * scale), y = H - math.ceil(42 * scale), w = side + w, h = side }, tabs = tabs,
        rows = { { text = "Sort & Filter", icon = "adjust", filters = 2, run = function() ran = { "sort", stack[1] == nil } end },
            { text = "More", icon = "more", run = function() ran = { "more", stack[1] == nil } end } },
    }
end
for _i, s in ipairs(SCREENS) do
    W, H, scale = s[1], s[2], s[3]
    for n = 1, W > H and H < 400 and 6 or 12 do for _j, long in ipairs({ false, true }) do
        local card, what = open(n, long), W .. "x" .. H .. ", " .. n .. " tabs"
        sound(card, what)
        check(n + 2, #card.hits, what)
        assert(card.box.y + card.box.h <= card.anchor.y, what .. ": it covers the button")
        card:onClose()
    end end
end
W, H, scale = 1272, 1696, 2.12
asked, later = {}, {}
local card = open(6)
check("fast", asked[1][2], "opens in") check(card.box, asked[1][3], "with its own area")
settle()
check(2, #asked, "and once more, in case the first is lost") check("fast", asked[2][2], "in the same mode")
local white, sizes = {}, {}
for _i, d in ipairs(card.drawn) do
    if d.widget.color == "white" then white[#white + 1] = d.widget.text end
    if d.widget.size then sizes[d.widget.text] = d.widget.size end
end
check("Tab 2", table.concat(white, " "), "only the open one is in white")
check(sizes["Sort & Filter"], sizes["More"], "the letters of a line are of one size")
press(card, "Tab 5")
check(5, ran[1]) check(true, ran[2], "the card is closed first") check("ui", asked[3][2])
card = open(6) press(card, "Sort & Filter") check("sort", ran[1])
card = open(6) press(card, "More") check("more", ran[1])
card, ran = open(6), nil
tap(card, W - 5, 5) assert(not ran and not stack[1], "a tap outside only closes it")
card, freed = open(6), 0
local n = #card.drawn
card:onClose()
check(n, freed, "everything it had is freed")

-- The icons: the ones the groups have everywhere, and one of its own for each of the others.
check("group-series", TabsCard.icon("series")) check("folder-open", TabsCard.icon("folder:/books/x")) check("history", TabsCard.icon("recents"))
-- How many filters are on, over an icon: nothing around the icon moves, and with none it is only the icon.
local Badge = require("lumina.ui.filter_badge")
check(0, Badge.count(nil, false, nil), "none") check(2, Badge.count("reading", nil, false, "pt", nil), "two, wherever they are")
for _i, s in ipairs(SCREENS) do
    scale = s[3]
    local side = math.ceil(26 * scale)
    local icon = widget(side, side, {})
    check(icon, Badge.over(icon, side, 0)) check(icon, Badge.over(icon, side, nil))
    local all = Badge.over(icon, side, 3)
    check(side, all:getSize().w, "as wide as the icon") check(side, all:getSize().h, "and as tall")
    local shown
    all[2]:paintTo({ alphablitFrom = function(_b, pic, x, y) shown = { pic.text, x, y } end }, 5, 7)
    check("3", shown[1]) check(5, shown[2]) check(7, shown[3])
    local far, near = all[2].overlap_offset, Badge.over(widget(side, side, {}), side, 3, true)[2].overlap_offset
    assert(far[1] > side / 2 and far[2] < 0 and near[1] < far[1], "in its top right corner, and less out of it beside a name")
end
print("tabs card: ok")
