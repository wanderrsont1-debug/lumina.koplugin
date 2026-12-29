-- lumina/ui/bar_items.lua — Lumina
-- What the status bar can have besides the clock, the brightness, the Wi-Fi, the battery and the search (widgets.lua): each one
-- is off until it is turned on in Settings > Bars and fonts > What the bar shows.
--
--   today     how long was read today; opens the statistics
--   library   how many books the library has; it only tells, and a tap does nothing
--   memory    the memory that is free          } both open a box with the two of them, and a row
--   storage   the space that is free           } that lets go of what Lumina keeps in memory
--   night     night mode, on or off with a tap
--   action    one of the reader's own actions, the one of `bar_action` (the first one until it is chosen)
--
--   BarItems.IDS                 in the order they have in the bar
--   BarItems.make(id, size)      -> its width and a function that makes its widget; nil when there is nothing to show
--   BarItems.open(id)            what a tap does
--   BarItems.row(id)             the same thing as a row of the single button (quick_popup.lua); nil: nothing to show
--   BarItems.action()            the action it runs, or nil

local Device          = require("device")
local Event           = require("ui/event")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan  = require("ui/widget/horizontalspan")
local TextWidget      = require("ui/widget/textwidget")
local UIManager       = require("ui/uimanager")
local _               = require("lumina.i18n")
local DeviceInfo      = require("lumina.data.device_info")
local LuminaFonts     = require("lumina.data.fonts")
local LuminaPrefs     = require("lumina.data.prefs")

local Screen = Device.screen

local BarItems = { IDS = { "today", "library", "memory", "storage", "action", "night" } }

function BarItems.action()
    local CustomActions = require("lumina.data.custom_actions")
    local chosen = LuminaPrefs.get("bar_action")
    return chosen and CustomActions.get(chosen) or CustomActions.list()[1]
end

local function amount(ask)
    local free = ask()
    return free and DeviceInfo.text(free) or nil
end

-- (the box is the one of the single button, with these rows)
local function showDevice()
    require("lumina.ui.quick_popup").show{
        { text = _("Free memory"), icon = "memory-stick", now = function() return amount(DeviceInfo.memory) or _("Unknown") end },
        { text = _("Free storage"), icon = "hard-drive", now = function() return amount(DeviceInfo.storage) or _("Unknown") end },
        { text = _("Free up memory"), icon = "refresh-cw", open = function()
            local now = DeviceInfo.freeMemory()
            if now then require("lumina.ui.toast").show(string.format(_("Free memory: %s"), DeviceInfo.text(now))) end
            UIManager:broadcastEvent(Event:new("LuminaSettingsChanged"))      -- (the bar tells the new number)
        end },
    }
end

local function toggleNight() UIManager:broadcastEvent(Event:new("ToggleNightMode")) end

local ITEMS = {
    today = {
        icon = "timer", name = function() return _("Read today") end,
        text = function()
            local ok, seconds = pcall(function() return require("lumina.data.stats").secondsSince(1) end)
            return require("lumina.data.dates").duration(ok and seconds or 0)
        end,
        open = function() require("lumina.ui.general_stats").show() end,
    },
    library = {
        icon = "library-big", name = function() return _("Books") end,      -- (a short name: a longer one leaves no room for the number)
        text = function()
            local count = require("lumina.data.library").count()
            return count and tostring(count) or nil
        end,
    },
    memory = { icon = "memory-stick", name = function() return _("Free memory") end, text = function() return amount(DeviceInfo.memory) end, open = showDevice },
    storage = { icon = "hard-drive", name = function() return _("Free storage") end, text = function() return amount(DeviceInfo.storage) end, open = showDevice },
    night = {
        icon = "contrast", name = function() return _("Night mode") end, open = toggleNight,
        state = function() return G_reader_settings:isTrue("night_mode") and _("On") or "" end,
    },
}

function BarItems.make(id, size)
    local Widgets = require("lumina.ui.widgets")
    if id == "action" then
        local action = BarItems.action()
        if not action then return nil end
        return size, function() return require("lumina.ui.action_icon").widget(action.icon, size) end
    end
    local item = ITEMS[id]
    if not item.text then return size, function() return Widgets.customIcon(item.icon, size) end end
    local text = item.text()
    if not text then return nil end
    -- the number, beside its icon, as the one of the battery
    local gap = Screen:scaleBySize(4)
    local function label() return TextWidget:new{ text = text, face = LuminaFonts.face("primary", 14) } end
    local t = label()
    local w = size + gap + t:getSize().w
    t:free()
    return w, function()
        return HorizontalGroup:new{ align = "center", Widgets.customIcon(item.icon, size), HorizontalSpan:new{ width = gap }, label() }
    end
end

function BarItems.open(id)
    if id ~= "action" then
        local open = ITEMS[id].open
        return open and open()
    end
    local action = BarItems.action()
    if action then require("lumina.data.custom_actions").run(action.id) end
end

function BarItems.row(id)
    if id == "action" then
        local action = BarItems.action()
        if not action then return nil end
        return { text = action.name, make = function(size) return require("lumina.ui.action_icon").widget(action.icon, size) end,
            open = function() BarItems.open("action") end }
    end
    local item = ITEMS[id]
    return { text = item.name(), icon = item.icon, now = item.state or item.text, open = item.open }
end

return BarItems
