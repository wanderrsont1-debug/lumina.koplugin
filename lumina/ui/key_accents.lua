-- lumina/ui/key_accents.lua — Lumina
-- The accents of a letter, over its key while it is held on Lumina's keyboard (keyboard.lua): a small white box with one
-- letter beside the other. The plain letter is typed already; a tap here puts another one in its place, and so does sliding
-- the finger to it and letting go. A tap anywhere else is for what is under it: closing this takes no tap.
--
--   KeyAccents.show{ key = rect, letters = { "ã", "á" }, pick = function(letter) end }
--   KeyAccents.of("a", upper)      the letters, or nil when it has none
--
-- Black on white only, so it can use the fast refresh, as more_menu.lua does.

local Blitbuffer     = require("ffi/blitbuffer")
local Device         = require("device")
local Event          = require("ui/event")
local Geom           = require("ui/geometry")
local GestureRange   = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local TextWidget     = require("ui/widget/textwidget")
local UIManager      = require("ui/uimanager")
local LuminaPopup    = require("lumina.ui.popup")
local LuminaWidgets  = require("lumina.ui.widgets")
local Refresh        = require("lumina.ui.refresh")

local Screen = Device.screen
local BLACK, WHITE = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE
local floor, max, min = math.floor, math.max, math.min

local function U(n) return Screen:scaleBySize(n) end

-- The capital of each one beside it: Lua's upper() knows no accents.
local LETTERS = {
    a = { "ãÃ", "áÁ", "âÂ", "àÀ", "äÄ" }, e = { "éÉ", "êÊ", "èÈ", "ëË" }, i = { "íÍ", "îÎ", "ìÌ", "ïÏ" },
    o = { "õÕ", "óÓ", "ôÔ", "òÒ", "öÖ" }, u = { "úÚ", "üÜ", "ûÛ", "ùÙ" }, c = { "çÇ" }, n = { "ñÑ" },
}

local KeyAccents = InputContainer:extend{ name = "lumina_key_accents", key = nil, letters = nil, pick = nil }

function KeyAccents.of(letter, upper)
    local pairs_of = LETTERS[letter]
    if not pairs_of then return nil end
    local out = {}
    for i, two in ipairs(pairs_of) do out[i] = upper and two:sub(3, 4) or two:sub(1, 2) end
    return out
end

function KeyAccents:init()
    local W, H = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = W, h = H }
    for _i, ges in ipairs({ "tap", "hold_release", "pan_release", "swipe" }) do
        self.ges_events["Accents_" .. ges] = { GestureRange:new{ ges = ges, range = self.dimen } }
    end
    if Device:hasKeys() then self.key_events = { Close = { { Device.input.group.Back } } } end
    self.border = U(2)
    local cell, h, edge = min(U(56), floor((W - U(20)) / #self.letters)), U(58), U(6)
    local w = #self.letters * cell + 2 * self.border + 2 * edge
    local x = max(U(4), min(self.key.x + floor((self.key.w - w) / 2), W - U(4) - w))
    self.box = Geom:new{ x = floor(x), y = max(0, self.key.y - h - U(6)), w = w, h = h }
    self.cells = {}
    for i, letter in ipairs(self.letters) do
        self.cells[i] = {
            letter = letter, label = TextWidget:new{ text = letter, face = LuminaWidgets.face(25) },
            rect = Geom:new{ x = self.box.x + self.border + edge + (i - 1) * cell, y = self.box.y, w = cell, h = h },
        }
    end
end

function KeyAccents:paintTo(bb)
    local b, r, line = self.box, LuminaPopup.boxRadius(), self.border
    bb:paintRoundedRect(b.x, b.y, b.w, b.h, BLACK, r)
    bb:paintRoundedRect(b.x + line, b.y + line, b.w - 2 * line, b.h - 2 * line, WHITE, r - line)
    for _i, cell in ipairs(self.cells) do
        local size, c = cell.label:getSize(), cell.rect
        cell.label:paintTo(bb, c.x + floor((c.w - size.w) / 2), c.y + floor((c.h - size.h) / 2))
    end
end

function KeyAccents:cellAt(pos)
    for _i, cell in ipairs(self.cells) do if pos and pos:intersectWith(cell.rect) then return cell end end
end

function KeyAccents:choose(cell)
    self:onClose()
    self.pick(cell.letter)
    return true
end

function KeyAccents:onAccents_tap(_args, ges)
    local cell = self:cellAt(ges.pos)
    if cell then return self:choose(cell) end
    self:onClose()
    UIManager:sendEvent(Event:new("Gesture", ges))      -- (the next letter, or whatever is there)
    return true
end
KeyAccents.onAccents_swipe = KeyAccents.onAccents_tap

-- The finger that held the key goes up: over a letter, that is the one.
function KeyAccents:onAccents_hold_release(_args, ges)
    local cell = self:cellAt(ges.pos)
    if cell then return self:choose(cell) end
    return true
end
KeyAccents.onAccents_pan_release = KeyAccents.onAccents_hold_release

function KeyAccents:onClose()
    UIManager:close(self, "ui", self.box)
    return true
end

function KeyAccents:onCloseWidget()
    for _i, cell in ipairs(self.cells) do cell.label:free() end
end

function KeyAccents.show(o)
    local box = KeyAccents:new{ key = o.key, letters = o.letters, pick = o.pick }
    UIManager:show(box, "fast", box.box)
    Refresh.settle(box, box.box, "fast")
    return box
end

return KeyAccents
