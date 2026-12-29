-- lumina/ui/quick_popup.lua — Lumina
-- The list opened by the single button of the status bar (Settings > Bars and fonts > Icons > A single button), which
-- takes the place of the brightness, Wi-Fi and search icons: a row for each one that is not hidden, with how it is now. A row opens
-- what its icon would. show(rows) opens the same box with other rows, as the free memory does (bar_items.lua): { text, icon or
-- make = function(size), now = function that gives what is at the right, open }; one with no `open` only tells. In the same box style as the other popups; a tap anywhere else closes it.

local Blitbuffer      = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device          = require("device")
local FrameContainer  = require("ui/widget/container/framecontainer")
local Geom            = require("ui/geometry")
local GestureRange    = require("ui/gesturerange")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan  = require("ui/widget/horizontalspan")
local InputContainer  = require("ui/widget/container/inputcontainer")
local TextWidget      = require("ui/widget/textwidget")
local VerticalGroup   = require("ui/widget/verticalgroup")
local _               = require("lumina.i18n")
local LuminaPopup     = require("lumina.ui.popup")
local LuminaWidgets   = require("lumina.ui.widgets")

local Screen = Device.screen

local LuminaQuickPopup = InputContainer:extend{
    modal = true,
    name = "lumina_quick",
}

local function brightnessNow()
    local level = require("lumina.ui.brightness").level()
    return level > 0 and level .. "%" or _("Off")
end

local function wifiNow()
    local s = require("lumina.ui.wifi").state()
    if not s.available then return "" end
    if not s.on then return _("Off") end
    return s.connected and (s.ssid or _("Connected")) or _("Not connected")
end

local function rows()
    local all = {
        brightness = { text = _("Brightness"), icon = "brightness", fallback = "appbar.contrast", now = brightnessNow,
            open = function() require("lumina.ui.brightness").show() end },
        wifi = { text = _("Wi-Fi"), icon = LuminaWidgets.wifiIconName(), fallback = "wifi.open.100", now = wifiNow,
            open = function() require("lumina.ui.wifi").show() end },
        search = { text = _("Search"), icon = "search", fallback = "appbar.search", open = LuminaWidgets.showFileSearch },
    }
    local out = {}
    for _i, id in ipairs(LuminaWidgets.buttonLists()) do out[#out + 1] = all[id] or require("lumina.ui.bar_items").row(id) end
    return out
end

function LuminaQuickPopup:build()
    local pad, pad_y = Screen:scaleBySize(18), Screen:scaleBySize(8)
    local border     = Screen:scaleBySize(2)
    local row_h      = Screen:scaleBySize(48)
    local icon, chevron = Screen:scaleBySize(24), Screen:scaleBySize(18)
    local gap, small = Screen:scaleBySize(14), Screen:scaleBySize(8)

    local fw    = LuminaPopup.width()
    local inner = fw - 2 * (pad + border)
    local fx, fy = LuminaPopup.origin(fw)

    local list = VerticalGroup:new{ align = "left" }
    self.hits = {}
    for i, row in ipairs(self.rows or rows()) do
        local room = inner - icon - gap - small - chevron
        local name = TextWidget:new{ text = row.text, face = LuminaWidgets.face(19), bold = true, max_width = room }
        local left = room - name:getSize().w - small
        local ok, now = pcall(row.now or function() return "" end)
        local value = TextWidget:new{
            text = ok and left > chevron and now or "", face = LuminaWidgets.secondaryFace(16),
            fgcolor = LuminaWidgets.subtitleColor(), max_width = math.max(chevron, left),
        }
        list[i] = CenterContainer:new{
            dimen = Geom:new{ w = inner, h = row_h },
            HorizontalGroup:new{
                align = "center",
                row.make and row.make(icon) or LuminaWidgets.customIcon(row.icon, icon, row.fallback),
                HorizontalSpan:new{ width = gap },
                name,
                HorizontalSpan:new{ width = room - name:getSize().w - value:getSize().w },
                value,
                HorizontalSpan:new{ width = small },
                row.open and LuminaWidgets.customIcon("chevron-right", chevron, "chevron.right") or HorizontalSpan:new{ width = chevron },
            },
        }
        self.hits[i] = {
            rect = Geom:new{ x = fx, y = fy + border + pad_y + (i - 1) * row_h, w = fw, h = row_h },
            open = row.open,
        }
    end

    local box = FrameContainer:new{
        width = fw, bordersize = border, padding = pad, padding_top = pad_y, padding_bottom = pad_y,
        radius = LuminaPopup.boxRadius(),
        background = Blitbuffer.COLOR_WHITE,
        list,
    }
    self.frame_dimen = Geom:new{ x = fx, y = fy, w = fw, h = box:getSize().h }
    return LuminaPopup.place(self.dimen, fx, fy, box)
end

function LuminaQuickPopup:init()
    self.dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    self[1] = self:build()
    if Device:hasKeys() then
        self.key_events = { Close = { { Device.input.group.Back } } }
    end
    if Device:isTouchDevice() then
        self.ges_events = { TapQuick = { GestureRange:new{ ges = "tap", range = self.dimen } } }
    end
end

function LuminaQuickPopup:onTapQuick(_arg, ges)
    self:onClose()
    for _i, hit in ipairs(self.hits) do
        if ges.pos:intersectWith(hit.rect) then
            if hit.open then hit.open() end
            break
        end
    end
    return true
end

function LuminaQuickPopup:onClose()
    LuminaPopup.close(self)
    return true
end

function LuminaQuickPopup.show(list)
    LuminaPopup.show(LuminaQuickPopup:new{ rows = list })
end

return LuminaQuickPopup
