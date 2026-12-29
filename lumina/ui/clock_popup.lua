-- lumina/ui/clock_popup.lua — Lumina
-- Clock popup, opened by tapping the time in the status bar. Under the
-- clock, in the same rounded box style as the other popups. It only
-- shows: the time (written as chosen in Settings), the weekday and the full
-- date with the year. What the bar itself shows, and in which layout, is
-- chosen in Settings > Bars and fonts > Status bar. Below: the 24-hour switch and a row that opens the
-- reading statistics. A tap anywhere else closes it.

local Blitbuffer      = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device          = require("device")
local Event           = require("ui/event")
local FrameContainer  = require("ui/widget/container/framecontainer")
local Geom            = require("ui/geometry")
local GestureRange    = require("ui/gesturerange")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan  = require("ui/widget/horizontalspan")
local InputContainer  = require("ui/widget/container/inputcontainer")
local LineWidget      = require("ui/widget/linewidget")
local TextWidget      = require("ui/widget/textwidget")
local UIManager       = require("ui/uimanager")
local VerticalGroup   = require("ui/widget/verticalgroup")
local VerticalSpan    = require("ui/widget/verticalspan")
local _               = require("lumina.i18n")
local LuminaClock     = require("lumina.data.clock")
local LuminaPrefs     = require("lumina.data.prefs")
local LuminaPopup     = require("lumina.ui.popup")
local LuminaWidgets   = require("lumina.ui.widgets")

local Screen = Device.screen

local LuminaClockPopup = InputContainer:extend{
    modal = true,
    name = "lumina_clock",
}

-- (another way of writing the time may be chosen in Settings: it has its own 12 or 24 hours)
local function is24Hour()
    local hour = LuminaClock.hour()
    if hour == "auto" then return LuminaClock.clock24() end
    return hour == "24" or hour == "24h"
end

-- The row that opens the reading statistics (ui/general_stats.lua): its own icon, the
-- name and a chevron, like the rows of a menu.
local function statsRow(inner, h)
    local icon_size, gap = Screen:scaleBySize(22), Screen:scaleBySize(12)
    local chevron_size = Screen:scaleBySize(18)
    local label = TextWidget:new{
        text = _("Statistics"), face = LuminaWidgets.face(19), bold = true,
        max_width = inner - icon_size - chevron_size - 2 * gap,
    }
    local filler = math.max(0, inner - icon_size - gap - label:getSize().w - chevron_size)
    return CenterContainer:new{
        dimen = Geom:new{ w = inner, h = h },
        HorizontalGroup:new{
            align = "center",
            LuminaWidgets.customIcon("stats", icon_size, "appbar.menu"),
            HorizontalSpan:new{ width = gap },
            label,
            HorizontalSpan:new{ width = filler },
            LuminaWidgets.customIcon("chevron-right", chevron_size, "chevron.right"),
        },
    }
end

function LuminaClockPopup:build()
    local pad    = Screen:scaleBySize(18)
    local pad_b  = Screen:scaleBySize(10)
    local border = Screen:scaleBySize(2)
    local line_h = Screen:scaleBySize(1)
    local row_h  = Screen:scaleBySize(44)
    local fw     = LuminaPopup.width()
    local inner  = fw - 2 * (pad + border)
    local fx, fy = LuminaPopup.originClock(fw)

    local time_text, weekday, date = LuminaClock.popupLines()
    local time_w = TextWidget:new{ text = time_text, face = LuminaWidgets.face(28), bold = true }
    local day_gap = Screen:scaleBySize(10)
    local day_max_w = math.max(Screen:scaleBySize(40), inner - time_w:getSize().w - day_gap)
    local day_w = TextWidget:new{
        text = weekday,
        face = LuminaWidgets.secondaryFace(18),
        fgcolor = LuminaWidgets.subtitleColor(),
        max_width = day_max_w,
    }

    local header = VerticalGroup:new{
        align = "left",
        HorizontalGroup:new{
            align = "center",
            time_w,
            HorizontalSpan:new{ width = day_gap },
            day_w,
        },
        VerticalSpan:new{ width = Screen:scaleBySize(4) },
        TextWidget:new{ text = date, face = LuminaWidgets.face(18), max_width = inner },
    }

    local above_line = Screen:scaleBySize(12)
    local below_line = Screen:scaleBySize(4)
    local divider = LuminaWidgets.fixed(inner, line_h, HorizontalGroup:new{
        HorizontalSpan:new{ width = -pad },
        LineWidget:new{
            dimen = Geom:new{ w = inner + 2 * pad, h = line_h },
            background = Blitbuffer.COLOR_LIGHT_GRAY,
        },
    })

    local content = VerticalGroup:new{
        align = "left",
        header,
        VerticalSpan:new{ width = above_line },
        divider,
        VerticalSpan:new{ width = below_line },
        LuminaWidgets.switchRow(inner, row_h, _("24-hour clock"), is24Hour()),
        statsRow(inner, row_h),
    }

    local box = FrameContainer:new{
        width = fw, bordersize = border,
        padding = pad, padding_bottom = pad_b,
        radius = LuminaPopup.boxRadius(),
        background = Blitbuffer.COLOR_WHITE,
        content,
    }
    local fh = box:getSize().h
    self.frame_dimen = Geom:new{ x = fx, y = fy, w = fw, h = fh }

    local line_y = fy + border + pad + header:getSize().h + above_line
    local rows_y = line_y + line_h + below_line
    self.toggle_rect = Geom:new{
        x = fx,
        y = line_y,
        w = fw,
        h = (rows_y + row_h) - line_y,
    }
    self.stats_rect = Geom:new{
        x = fx,
        y = rows_y + row_h,
        w = fw,
        h = (fy + fh) - (rows_y + row_h),
    }
    return LuminaPopup.place(self.dimen, fx, fy, box, LuminaPopup.anchor("clock"))
end

function LuminaClockPopup:init()
    local W, H = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = W, h = H }
    self[1] = self:build()
    if Device:hasKeys() then
        self.key_events = { Close = { { Device.input.group.Back } } }
    end
    if Device:isTouchDevice() then
        self.ges_events = {
            TapClock = { GestureRange:new{ ges = "tap", range = self.dimen } },
        }
    end
end

function LuminaClockPopup:refresh()
    local old = self.frame_dimen
    self[1] = self:build()
    local area = old and old:combine(self.frame_dimen) or self.frame_dimen
    UIManager:setDirty(self, "ui", area)
end

-- Tapping the 24-hour row toggles KOReader's clock format, that the bar follows from then on; any other tap closes.
function LuminaClockPopup:onTapClock(_, ges)
    if ges and ges.pos and self.toggle_rect and ges.pos:intersectWith(self.toggle_rect) then
        if G_reader_settings then
            G_reader_settings:saveSetting("twelve_hour_clock", is24Hour())
            LuminaPrefs.set("clock_hour", "auto")
        end
        UIManager:broadcastEvent(Event:new("LuminaSettingsChanged"))
        self:refresh()
        return true
    end
    if ges and ges.pos and self.stats_rect and ges.pos:intersectWith(self.stats_rect) then
        -- the popup closes and the statistics open over the screen below it
        self:onClose()
        UIManager:nextTick(function() require("lumina.ui.general_stats").show() end)
        return true
    end
    return self:onClose()
end

function LuminaClockPopup:onClose()
    LuminaPopup.close(self)
    return true
end

function LuminaClockPopup.show()
    LuminaPopup.show(LuminaClockPopup:new{})
end

return LuminaClockPopup
