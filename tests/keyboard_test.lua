-- Run from the plugin folder: luajit tests/keyboard_test.lua
-- Lumina's keyboard (ui/keyboard.lua) and the accents of a letter that is held (ui/key_accents.lua): ç in Portuguese and ñ in
-- the other languages; a held letter is typed at once and an accent takes its place; nothing is lost when the field is full.
package.path = "./?.lua;" .. package.path
local G = {}
G.__index = G
function G:new(o) return setmetatable(o, self) end
function G:intersectWith(r) return self.x >= r.x and self.x < r.x + r.w and self.y >= r.y and self.y < r.y + r.h end
local screen = { scaleBySize = function(_, n) return n * 2 end, getWidth = function() return 1272 end, getHeight = function() return 1696 end }
local function class(base) base.new = function(self, o) o = setmetatable(o or {}, { __index = self }) if o.init then o:init() end return o end return base end
local stack, sent = {}, {}
local language = "pt_BR"
local fakes = {
    ["device"] = { screen = screen, hasKeys = function() return false end }, ["ui/geometry"] = G,
    ["ui/event"] = { new = function(_, name, arg) return { name = name, arg = arg } end }, ["ui/gesturerange"] = { new = function(_, o) return o end },
    ["ffi/blitbuffer"] = { Color8 = function(n) return n end, COLOR_WHITE = 255, COLOR_BLACK = 0 },
    ["ui/widget/widget"] = { extend = function(_, o) return class(o) end },
    ["ui/widget/container/inputcontainer"] = { extend = function(_, o) o.ges_events = {} return class(o) end },
    ["ui/widget/textwidget"] = { new = function(_, o) return { text = o.text, getSize = function() return { w = 20, h = 40 } end, free = function() end } end },
    ["ui/uimanager"] = { scheduleIn = function() error("nothing waits for a key") end, unschedule = function() end, show = function(_, w) stack[#stack + 1] = w end,
        close = function(_, w) assert(stack[#stack] == w) stack[#stack] = nil end, sendEvent = function(_, e) sent[#sent + 1] = e end },
    ["lumina.ui.option_sheet"] = { iconWidget = function() return {} end },
    ["lumina.ui.widgets"] = { face = function() end, secondaryFace = function() end, inverted = function(w) return w end, now = function() return 0 end },
    ["lumina.ui.popup"] = { boxRadius = function() return 20 end }, ["lumina.ui.refresh"] = { settle = function() end },
    ["lumina.i18n"] = setmetatable({ language = function() return language end }, { __call = function(_, s) return s end }),
}
for name, fake in pairs(fakes) do package.preload[name] = function() return fake end end

local function board(max)
    package.loaded["lumina.ui.keyboard"] = nil
    local Keyboard = require("lumina.ui.keyboard")
    local field = { text = "", late = 0 }
    field.kb = Keyboard.new{
        on_insert = function(c) if #field.text >= (max or 99) then return false end field.text = field.text .. c end,
        on_delete = function() field.text = field.text:gsub("[%z\1-\127\194-\244][\128-\191]*$", "") end,
        on_late = function(text_changed) assert(text_changed) field.late = field.late + 1 end,
    }
    field.kb:build(1272)
    function field.key(ch) for _i, k in ipairs(field.kb.keys) do if k.ch == ch then return G:new{ x = k.rect.x + 5, y = 1000 + k.rect.y + 5, w = 0, h = 0 } end end end
    return field
end

-- The last letter of the second row, in capitals too
local f = board()
assert(f.key("ç") and not f.key("ñ"), "ç in Portuguese")
f.kb.shift = "once"
f.kb:tap(f.key("ç"), 1000)
f.kb:tap(f.key("ç"), 1000)
assert(f.text == "Çç", f.text)
for _i, other in ipairs({ "es", "en", "fr" }) do
    language = other
    f = board()
    assert(f.key("ñ") and not f.key("ç"), "ñ in " .. other)
end
language = "pt"

-- A letter changes nothing on the keyboard: no key is made again, and nothing is left to do later. Only a key that looks different is
f = board()
f.kb:tap(f.key("q"), 1000)      -- (the first letter, in capitals or not)
local pad, handled, text_changed, kb_changed, more = f.kb:build(1272), f.kb:tap(f.key("a"), 1000)
assert(handled and text_changed and kb_changed == false and more == nil and f.kb:build(1272) == pad, "the same keys")
f.kb.shift = "once" assert(f.kb:build(1272) ~= pad, "in capitals they are others")

-- Held: the letter is typed at once, its accents come up, and one of them takes its place
f = board()
handled, text_changed = f.kb:hold(f.key("a"), 1000)
assert(handled and text_changed and f.text == "a" and #stack == 1)
local box = stack[1]
local letters = {}
for i, cell in ipairs(box.cells) do letters[i] = cell.letter end
assert(table.concat(letters, " ") == "ã á â à ä", table.concat(letters, " "))
assert(box.box.x >= 0 and box.box.x + box.box.w <= 1272 and box.box.y + box.box.h <= f.key("a").y, "over the key, on the screen")
box:onAccents_hold_release(nil, { pos = f.key("a") })
assert(#stack == 1, "the finger that held the key goes up: they stay")
box:onAccents_tap(nil, { pos = G:new{ x = box.cells[1].rect.x + 3, y = box.cells[1].rect.y + 3 } })
assert(f.text == "ã" and #stack == 0 and f.late == 1 and #sent == 0)

-- A tap out of them closes them and still does what it was for
f.kb:hold(f.key("o"), 1000)
stack[1]:onAccents_tap(nil, { pos = f.key("p") })
assert(f.text == "ão" and #stack == 0 and #sent == 1 and sent[1].name == "Gesture")

-- Capitals; a letter with no accents; the accent key; the space bar
f = board()
f.kb.shift = "once"
f.kb:hold(f.key("e"), 1000)
assert(f.text == "E" and stack[1].cells[1].letter == "É")
stack[1]:onClose()
f.kb:hold(f.key("t"), 1000)
assert(f.text == "Et" and #stack == 0)
f.kb.accent = true
f.kb:tap(f.key("a"), 1000)
f.kb.accent = true
f.kb:tap(f.key("c"), 1000)
assert(f.text == "Etáç", f.text)

-- A field that is full: nothing was typed, so there is nothing to put an accent on
f = board(2)
f.text = "xy"
f.kb:hold(f.key("a"), 1000)
assert(f.text == "xy" and #stack == 0)

-- Every letter has its capital beside it
local KeyAccents = require("lumina.ui.key_accents")
for _i, letter in ipairs({ "a", "e", "i", "o", "u", "c", "n" }) do
    local small, big = KeyAccents.of(letter, false), KeyAccents.of(letter, true)
    assert(#small == #big and #small > 0)
    for i = 1, #small do assert(#small[i] == 2 and #big[i] == 2 and small[i] ~= big[i] and small[i]:byte(2) - 32 == big[i]:byte(2), small[i] .. big[i]) end
end
assert(KeyAccents.of("t") == nil)
