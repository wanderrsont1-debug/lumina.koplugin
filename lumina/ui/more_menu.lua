-- lumina/ui/more_menu.lua — Lumina
-- The menu of the three dots (Home and Library): a small box that hangs from the button, made to open at once.
--
-- On e-ink what takes time is how much of the screen changes. So nothing around the box is darkened, and only its own
-- area is refreshed, when it opens and when it closes. It is black on white, so it opens in the panel's quickest mode,
-- "fast", which does not flash. The second update (Refresh.settle, in case the first is lost) has to be "fast" too: on a
-- Kindle "ui" lets the panel choose, and for the grey edges of the letters it chooses a mode that makes the box blink.
--
--   MoreMenu.show{ anchor = rect, items = { { text, icon, action, selected }, ... }, refresh = function() end, only = true, left = true }
--
-- items    what can be done on this page (none on most of them)
-- refresh  runs from "Refresh library" (nil: no such row)
-- only     just the items, to choose one of them: the one that is `selected` has a check (the status of a book)
-- left     its left edge on the button's, for a button at the left of the screen (nil: the right ones)
-- Under a line come the rows that are the same everywhere: Refresh library, Statistics, Settings.
-- A tap anywhere else, a swipe or the Back key closes it.
--
-- For the tests, menu.rows is what can be tapped: { text, action, rect }.

local Blitbuffer     = require("ffi/blitbuffer")
local Device         = require("device")
local Geom           = require("ui/geometry")
local GestureRange   = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local TextWidget     = require("ui/widget/textwidget")
local UIManager      = require("ui/uimanager")
local _              = require("lumina.i18n")
local LuminaPopup    = require("lumina.ui.popup")
local LuminaWidgets  = require("lumina.ui.widgets")
local OptionSheet    = require("lumina.ui.option_sheet")
local Refresh        = require("lumina.ui.refresh")

local Screen = Device.screen
local floor, max, min = math.floor, math.max, math.min
local function U(n) return Screen:scaleBySize(n) end

local BLACK, WHITE = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE

local MoreMenu = InputContainer:extend{
    modal = true, name = "lumina_more_menu",
    anchor = nil, items = nil, refresh = nil, only = nil, left = nil,
}

local function usualRows(refresh)
    local rows = {}
    if refresh then rows[1] = { text = _("Refresh library"), icon = "refresh-cw", action = refresh } end
    rows[#rows + 1] = { text = _("Statistics"), icon = "stats", action = function() require("lumina.ui.general_stats").show() end }
    rows[#rows + 1] = { text = _("Settings"), icon = "settings", action = function() require("lumina.ui.settings").show() end }
    return rows
end

function MoreMenu:init()
    local W, H = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = W, h = H }
    self.ges_events = {
        TapMenu   = { GestureRange:new{ ges = "tap",   range = self.dimen } },
        SwipeMenu = { GestureRange:new{ ges = "swipe", range = self.dimen } },
    }
    if Device:hasKeys() then self.key_events = { Close = { { Device.input.group.Back } } } end

    local own, usual = self.items or {}, self.only and {} or usualRows(self.refresh)
    local n = #own + #usual
    local edge, side, gap = U(8), U(18), U(16)
    self.border, self.pad, self.icon_size = U(2), U(6), U(22)
    self.line = #own > 0 and #usual > 0 and U(9) or 0      -- the line between the two kinds of rows, with its air
    local frame = 2 * (self.border + self.pad)
    local row_h = min(U(50), floor((H - 2 * edge - frame - self.line) / n))
    local text_x = side + self.icon_size + gap
    local check_w = self.only and U(18) + gap or 0
    local room = W - 2 * edge - text_x - side - check_w

    self.rows = {}
    local widest = 0
    for i = 1, n do
        local item = own[i] or usual[i - #own]
        local text = TextWidget:new{ text = item.text, face = LuminaWidgets.face(18), bold = item.selected, max_width = room }
        widest = max(widest, text:getSize().w)
        self.rows[i] = { text = item.text, action = item.action, label = text,
            icon = item.icon and OptionSheet.iconWidget(item.icon, self.icon_size, BLACK),
            check = item.selected and OptionSheet.iconWidget("check", U(18), BLACK) or nil }
    end
    local w, h = max(U(200), text_x + widest + side + check_w), n * row_h + frame + self.line

    -- Under the button, its right edge on the button's; over it when there is no room below.
    local a = self.anchor
    local x = max(edge, self.left and min(a.x, W - edge - w) or min(a.x + a.w, W - edge) - w)
    local y = a.y + a.h
    if y + h > H - edge then y = max(edge, a.y - h) end
    self.box = Geom:new{ x = floor(x), y = floor(y), w = w, h = h }

    local ry = self.box.y + self.border + self.pad
    for i, row in ipairs(self.rows) do
        if i == #own + 1 and #own > 0 then
            self.line_y = ry + floor(self.line / 2)
            ry = ry + self.line
        end
        row.rect = Geom:new{ x = self.box.x, y = ry, w = w, h = row_h }
        row.icon_x, row.label_x = self.box.x + side, self.box.x + text_x
        ry = ry + row_h
    end
    self.line_x, self.line_w = self.box.x + side, w - 2 * side
end

function MoreMenu:paintTo(bb)
    local b, r = self.box, LuminaPopup.boxRadius()
    bb:paintRoundedRect(b.x, b.y, b.w, b.h, BLACK, r)
    bb:paintRoundedRect(b.x + self.border, b.y + self.border, b.w - 2 * self.border, b.h - 2 * self.border, WHITE, r - self.border)
    if self.line_y then bb:paintRect(self.line_x, self.line_y, self.line_w, max(1, U(1)), BLACK) end
    for _i, row in ipairs(self.rows) do
        local ry, rh = row.rect.y, row.rect.h
        if row.icon then row.icon:paintTo(bb, row.icon_x, ry + floor((rh - self.icon_size) / 2)) end
        if row.check then row.check:paintTo(bb, b.x + b.w - U(18) - U(18), ry + floor((rh - U(18)) / 2)) end
        row.label:paintTo(bb, row.label_x, ry + floor((rh - row.label:getSize().h) / 2))
    end
end

function MoreMenu:onTapMenu(_ev, ges)
    -- What the row does runs before the screen is painted again, so a page it opens does not wait for this one.
    self:onClose()
    for _i, row in ipairs(self.rows) do
        if ges.pos:intersectWith(row.rect) then
            row.action()
            break
        end
    end
    return true
end

function MoreMenu:onSwipeMenu() return self:onClose() end

function MoreMenu:onClose()
    UIManager:close(self, "ui", self.box)
    return true
end

function MoreMenu:onCloseWidget()
    for _i, row in ipairs(self.rows) do
        row.label:free()
        if row.icon then row.icon:free() end
        if row.check then row.check:free() end
    end
end

function MoreMenu.show(o)
    local menu = MoreMenu:new{ anchor = o.anchor, items = o.items, refresh = o.refresh, only = o.only, left = o.left }
    UIManager:show(menu, "fast", menu.box)
    Refresh.settle(menu, menu.box, "fast")
    return menu
end

return MoreMenu
