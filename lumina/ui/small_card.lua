-- lumina/ui/small_card.lua — Lumina
-- What the small cards that choose something have in common: the letters of a list (letter_card.lua) and a number, such as
-- a goal (number_card.lua). A box next to what was tapped, black on white, made as the menu of the three dots (more_menu.lua
-- says why): it darkens nothing, only its own area is refreshed, and it opens in the panel's quickest mode, "fast".
--
--   local Card = SmallCard:extend{ name = "lumina_..." }
--   function Card:measure() return w, h end          how big it is, with its border
--   function Card:build() ... end                    puts what it has: again after each change
--
-- In build, x and y are from the inside of the border:
--   self:put(widget, x, y)                           a widget (freed with the card)
--   self:line(y)                                     a thin line from one side to the other
--   self:cell(x, y, w, h, text, size, on, run)       a square with a text to tap; on: it is the chosen one, in black
--   self:spot(x, y, w, h, text, run)                 only somewhere to tap
-- and `run` calls self:onClose() when the card has done its work. A tap outside, a swipe or the Back key closes it too, and
-- then, however it was closed, self:done() runs.
--
--   Card.open{ anchor = rect, near = x, ... }        shows it; see LuminaPopup.beside for where
--   self:change(rect)                                builds it again and sends that part of the card to the panel
--
-- For the tests, card.hits is what can be tapped: { text, action, rect }, and card.box is its area.

local Blitbuffer     = require("ffi/blitbuffer")
local Device         = require("device")
local Geom           = require("ui/geometry")
local GestureRange   = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local TextWidget     = require("ui/widget/textwidget")
local UIManager      = require("ui/uimanager")
local LuminaPopup    = require("lumina.ui.popup")
local LuminaWidgets  = require("lumina.ui.widgets")
local Refresh        = require("lumina.ui.refresh")

local Screen = Device.screen
local floor, max = math.floor, math.max
local BLACK, WHITE = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE
local function U(n) return Screen:scaleBySize(n) end

local SmallCard = InputContainer:extend{ modal = true, name = "lumina_small_card", anchor = nil, near = nil }

function SmallCard:init()
    self.dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    self.ges_events = {
        TapCard   = { GestureRange:new{ ges = "tap",   range = self.dimen } },
        SwipeCard = { GestureRange:new{ ges = "swipe", range = self.dimen } },
    }
    if Device:hasKeys() then self.key_events = { Close = { { Device.input.group.Back } } } end
    self.border = U(2)
    local w, h = self:measure()
    local x, y = LuminaPopup.beside(self.anchor, w, h, self.near)
    self.box = Geom:new{ x = x, y = y, w = w, h = h }
    self:start()
end

function SmallCard:start()
    self.drawn, self.cells, self.lines, self.hits = {}, {}, {}, {}
    self:build()
end

function SmallCard:release()
    for _i, d in ipairs(self.drawn or {}) do
        if d.widget.free then d.widget:free() end
    end
    self.drawn = {}
end

-- ── What it has ──

local function rectOf(self, x, y, w, h)
    return Geom:new{ x = floor(self.box.x + self.border + x), y = floor(self.box.y + self.border + y), w = floor(w), h = floor(h) }
end

function SmallCard:put(widget, x, y)
    local at = rectOf(self, x, y, 0, 0)
    self.drawn[#self.drawn + 1] = { widget = widget, x = at.x, y = at.y }
    return widget:getSize()
end

function SmallCard:line(y)
    self.lines[#self.lines + 1] = rectOf(self, U(16), y, self.box.w - 2 * self.border - 2 * U(16), max(1, U(1)))
end

function SmallCard:spot(x, y, w, h, text, run)
    local rect = rectOf(self, x, y, w, h)
    self.hits[#self.hits + 1] = { text = text, action = run, rect = rect }
    return rect
end

function SmallCard:cell(x, y, w, h, text, size, on, run)
    local rect = self:spot(x, y, w, h, text, run)
    self.cells[#self.cells + 1] = { rect = rect, on = on }
    local label = TextWidget:new{ text = text, face = LuminaWidgets.face(size), bold = true, fgcolor = on and WHITE or BLACK }
    local s = label:getSize()
    self:put(label, x + (w - s.w) / 2, y + (h - s.h) / 2)
end

-- ── On the screen ──

local function outlined(bb, r, radius, thick, inside)
    bb:paintRoundedRect(r.x, r.y, r.w, r.h, BLACK, radius)
    if inside then bb:paintRoundedRect(r.x + thick, r.y + thick, r.w - 2 * thick, r.h - 2 * thick, inside, max(0, radius - thick)) end
end

function SmallCard:paintTo(bb)
    outlined(bb, self.box, LuminaPopup.boxRadius(), self.border, WHITE)
    for _i, l in ipairs(self.lines) do bb:paintRect(l.x, l.y, l.w, l.h, BLACK) end
    for _i, c in ipairs(self.cells) do
        if c.on or self.framed then outlined(bb, c.rect, U(10), max(1, U(1)), not c.on and WHITE or nil) end
    end
    for _i, d in ipairs(self.drawn) do d.widget:paintTo(bb, d.x, d.y) end
end

function SmallCard:change(rect)
    self:release()
    self:start()
    UIManager:setDirty(self, "fast", rect or self.box)
end

function SmallCard:onTapCard(_ev, ges)
    for _i, hit in ipairs(self.hits) do
        if ges.pos:intersectWith(hit.rect) then
            hit.action()
            return true
        end
    end
    -- On the card but on nothing: it stays open.
    if not ges.pos:intersectWith(self.box) then self:onClose() end
    return true
end

function SmallCard:onSwipeCard() return self:onClose() end

-- (not "closed": Refresh.settle takes a widget with that for one that is gone)
function SmallCard:done() end

-- What the choice changes is done before the screen is painted again, so everything goes to the panel in one go.
function SmallCard:onClose()
    UIManager:close(self, "ui", self.box)
    self:done()
    return true
end

function SmallCard:onCloseWidget() self:release() end

function SmallCard:open(o)
    local card = self:new(o)
    UIManager:show(card, "fast", card.box)
    Refresh.settle(card, card.box, "fast")
    return card
end

return SmallCard
