-- lumina/ui/power_notice.lua — Lumina
-- The card in the middle of the screen that says KOReader is restarting or going to sleep: an icon and
-- a line of text. KOReader itself shows nothing until it is done, so a tap on Restart or Sleep looked
-- as if it had not been taken. It is painted before the work starts.
--
--   PowerNotice.show(event)   event: the KOReader event about to be sent ("Restart", "RequestSuspend");
--                             nothing happens for any other
--   PowerNotice.close()
--
-- Restarting, it stays until KOReader is gone. Going to sleep, it goes when the sleep screen is up or,
-- if there is none, when the device wakes up. If neither ever comes, it goes by itself.

local Blitbuffer      = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device          = require("device")
local FrameContainer  = require("ui/widget/container/framecontainer")
local Geom            = require("ui/geometry")
local TextWidget      = require("ui/widget/textwidget")
local UIManager       = require("ui/uimanager")
local VerticalGroup   = require("ui/widget/verticalgroup")
local VerticalSpan    = require("ui/widget/verticalspan")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local _               = require("lumina.i18n")
local LuminaWidgets   = require("lumina.ui.widgets")
local OptionSheet     = require("lumina.ui.option_sheet")
local Rounded         = require("lumina.ui.rounded")

local Screen = Device.screen
local BLACK, WHITE = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE
local TIMEOUT_S = 20

local function U(n) return Screen:scaleBySize(n) end

local PowerNotice = {}

local KINDS = {
    Restart = function() return "refresh-cw", _("Restarting…"), _("KOReader will be back in a moment.") end,
    RequestSuspend = function() return "moon", _("Going to sleep…") end,
}

-- (its name does not start with "lumina_": those windows are closed on the way out, see main.lua)
local Notice = WidgetContainer:extend{ name = "power_notice", modal = true, event = nil }

function Notice:init()
    local W, H = Screen:getWidth(), Screen:getHeight()
    local icon, title, text = KINDS[self.event]()
    local max_w = W - U(120)
    local lines = VerticalGroup:new{
        align = "center",
        OptionSheet.iconWidget(icon, U(40), BLACK),
        VerticalSpan:new{ width = U(14) },
        TextWidget:new{ text = title, face = LuminaWidgets.titleFace(22), bold = true, fgcolor = BLACK, max_width = max_w },
    }
    if text then
        lines[#lines + 1] = VerticalSpan:new{ width = U(6) }
        lines[#lines + 1] = TextWidget:new{ text = text, face = LuminaWidgets.face(15), fgcolor = BLACK, max_width = max_w }
    end
    self.card = FrameContainer:new{
        background = WHITE, color = BLACK, bordersize = U(2), margin = 0,
        radius = Rounded.enabled() and U(20) or 0,
        padding = U(24), padding_left = U(32), padding_right = U(32),
        lines,
    }
    self.dimen = Geom:new{ x = 0, y = 0, w = W, h = H }
    self[1] = CenterContainer:new{ dimen = self.dimen, self.card }
    local size = self.card:getSize()
    self.area = Geom:new{
        x = math.floor((W - size.w) / 2), y = math.floor((H - size.h) / 2), w = size.w + 1, h = size.h + 1,
    }
end

-- KOReader is about to sleep. Its sleep screen is already up, unless there is none (then the card is
-- all there is to see, until the device wakes up).
function Notice:onSuspend()
    self:stopTimer()
    local ok, Screensaver = pcall(require, "ui/screensaver")
    if ok and Screensaver.screensaver_widget then
        self.covered = Screensaver.screensaver_widget.covers_fullscreen
        PowerNotice.close()
    end
end

function Notice:onResume()
    PowerNotice.close()
end

function Notice:stopTimer()
    if self.expire then UIManager:unschedule(self.expire) end
    self.expire = nil
end

function Notice:onCloseWidget()
    self:stopTimer()
    if not self.covered then UIManager:setDirty(nil, "ui", self.area) end
end

local current

function PowerNotice.close()
    local notice = current
    current = nil
    if notice then UIManager:close(notice) end
end

function PowerNotice.show(event)
    if not KINDS[event] then return end
    PowerNotice.close()
    local notice = Notice:new{ event = event }
    current = notice
    notice.expire = function()
        notice.expire = nil
        if current == notice then PowerNotice.close() end
    end
    UIManager:show(notice, "ui", notice.area)
    UIManager:scheduleIn(TIMEOUT_S, notice.expire)
    UIManager:forceRePaint()
end

return PowerNotice
