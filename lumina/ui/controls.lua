-- lumina/ui/controls.lua — Lumina
-- What the Action center (menu_tab.lua) has in it: the quick settings, in the spirit of Apple's Control Center and the
-- Kindle's. This file reads what each thing switches and sorts them by subject; center_page.lua draws them, one card for
-- each subject:
--
--   Turn on and off   Wi-Fi, night mode, and the reader's actions that were brought here and turn something on and off
--   Light             brightness and warmth (only when the screen has it): - [pill with the icon and the level] +. A tap
--                     on the sun turns the light off and on again; - and + move one step
--   Actions           the reader's own (data/custom_actions.lua), each with its name
--   Device            Library (inside a book only, goes back to Home), Settings, Sleep, Restart, Hide / Show menu
--
-- Each of these can be turned off and moved in Settings > Actions > What it shows (data/center_items.lua).
--
-- menu_tab.lua puts the page in the menu, routes the taps and the drag of the sliders to it, and draws it again when
-- something changes. Library, Settings, Sleep, Restart and Hide are not switches: they only say what was tapped, and
-- menu_tab.lua does the rest.
--
--   Controls.stateSig(ui)        a string that changes when the state of a switch changes
--   Controls.build(ui, inner, opts)   the page: returns the widget and its refs
--                                opts = { actions = { { c = action, on }, ... }, page = the page of them,
--                                         hide_text = "Hide menu" (nil: no such button), max_h, top }
--   Controls.available(id)       whether this device has an item of data/center_items.lua
--   Controls.hit(refs, pos)      what is under a point: { kind = "tile", tile } (a switch),
--                                { kind = "library" }, { kind = "settings" }, { kind = "run", tile }
--                                (Sleep, Restart: tile.run is a KOReader action), { kind = "custom",
--                                tile } (an action of the reader: tile.c), { kind = "slider",
--                                slider }, { kind = "light", slider }, { kind = "step", slider,
--                                dir = -1 | 1 } (the - and +), { kind = "hide" }, { kind = "close" } or nil.
--                                The ones in the card of the actions are in refs.strip (center_page.lua)
--   Controls.sliderAt(refs, pos) the slider whose track is under a point, or nil
--   Controls.tap(refs, hit, pos) runs what a tap on a switch or a slider does

local Blitbuffer     = require("ffi/blitbuffer")
local Device         = require("device")
local Event          = require("ui/event")
local Geom           = require("ui/geometry")
local TextWidget     = require("ui/widget/textwidget")
local UIManager      = require("ui/uimanager")
local Widget         = require("ui/widget/widget")
local ActionIcon     = require("lumina.ui.action_icon")
local CenterItems    = require("lumina.data.center_items")
local CenterPage     = require("lumina.ui.center_page")
local CustomActions  = require("lumina.data.custom_actions")
local LuminaWidgets  = require("lumina.ui.widgets")
local Smooth         = require("lumina.ui.smooth")
local _              = require("lumina.i18n")

local Screen = Device.screen
local BLACK, WHITE = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE
local TRACK = 0xE2   -- the grey of the part of a track that is not filled

local function U(n) return Screen:scaleBySize(n) end

local Controls = {}

-- ── What the tiles switch ──────────────────────────────────────────────────
local function networkMgr()
    local ok, NetworkMgr = pcall(require, "ui/network/manager")
    if ok then return NetworkMgr end
end

-- The Event goes to the reader (inside a book) or the file browser, which pass it on to
-- KOReader's modules, as ui/actions.lua does.
local function sendEvent(ui, name)
    local target = ui
    if not target then
        local ok, Park = pcall(require, "lumina.ui.park")
        target = ok and Park and Park.fm and Park.fm() or nil
    end
    if target then
        target:handleEvent(Event:new(name))
    else
        UIManager:broadcastEvent(Event:new(name))
    end
end

-- Wi-Fi ----------------------------------------------------------------------
local function wifiAvailable()
    return networkMgr() ~= nil and (Device.hasWifiToggle == nil or Device:hasWifiToggle())
end

local function wifiOn()
    local NetworkMgr = networkMgr()
    if not NetworkMgr then return false end
    local ok, on = pcall(NetworkMgr.isWifiOn, NetworkMgr)
    return ok and on and true or false
end

-- The name of the network, when connected and not in the middle of a change.
local function wifiName()
    local NetworkMgr = networkMgr()
    if not (NetworkMgr and wifiOn()) then return nil end
    local ok_c, connected = pcall(function()
        return type(NetworkMgr.isConnected) ~= "function" or NetworkMgr:isConnected()
    end)
    if not (ok_c and connected) then return nil end
    if NetworkMgr.isWifiChanging and NetworkMgr:isWifiChanging() then return nil end
    local ssid = NetworkMgr.lease_ssid
    if type(ssid) == "string" and ssid ~= "" then return ssid end
    local ok, network = pcall(function()
        return NetworkMgr.getCurrentNetwork and NetworkMgr:getCurrentNetwork() or nil
    end)
    if ok and type(network) == "table" and type(network.ssid) == "string" and network.ssid ~= "" then
        return network.ssid
    end
end

local function wifiToggle()
    local NetworkMgr = networkMgr()
    if not NetworkMgr then return end
    UIManager:nextTick(function()
        pcall(function()
            if wifiOn() then
                if NetworkMgr.toggleWifiOff then NetworkMgr:toggleWifiOff(nil, true) else NetworkMgr:turnOffWifi() end
            else
                if NetworkMgr.toggleWifiOn then NetworkMgr:toggleWifiOn(nil, false, true) else NetworkMgr:turnOnWifi() end
            end
        end)
    end)
end

-- Light -----------------------------------------------------------------------
local function frontlightIsOn()
    local ok, res = pcall(function()
        local powerd = Device:getPowerDevice()
        if powerd and type(powerd.frontlightIntensity) == "function" then
            return (tonumber(powerd:frontlightIntensity()) or 0) > 0
        elseif powerd and type(powerd.isFrontlightOn) == "function" then
            return powerd:isFrontlightOn()
        end
    end)
    return ok and res == true
end

-- The level the light goes back to when it is turned on (the last one it had; shared with
-- the Scrubber menu and the brightness popup).
local function lightOnLevel(powerd)
    local lo = (tonumber(powerd.fl_min) or 0) + 1
    local hi = tonumber(powerd.fl_max) or 100
    local last = G_reader_settings and tonumber(G_reader_settings:readSetting("page_scrubber_fl_last"))
    if not last or last < lo then
        last = math.max(lo, math.floor((hi - lo) / 10 + 0.5))
    end
    return math.min(hi, last)
end

-- Writes the light and warmth to KOReader's settings right away (as the brightness popup does).
local function saveLight()
    local powerd = Device:getPowerDevice()
    local ok = powerd and powerd.saveSettings and pcall(powerd.saveSettings, powerd)
    if not ok and powerd and G_reader_settings then
        if powerd.fl_intensity then G_reader_settings:saveSetting("frontlight_intensity", powerd.fl_intensity) end
        if powerd.fl_warmth then G_reader_settings:saveSetting("frontlight_warmth", powerd.fl_warmth) end
    end
    if G_reader_settings and G_reader_settings.flush then
        pcall(G_reader_settings.flush, G_reader_settings)
    end
end

local function toggleLight()
    pcall(function()
        local powerd = Device:getPowerDevice()
        if frontlightIsOn() then
            local cur = tonumber(powerd:frontlightIntensity()) or 0
            if cur > 0 and G_reader_settings then
                G_reader_settings:saveSetting("page_scrubber_fl_last", cur)
            end
            powerd:setIntensity(0)
        else
            powerd:setIntensity(lightOnLevel(powerd))
        end
        if type(powerd.updateResumeFrontlightState) == "function" then
            powerd:updateResumeFrontlightState()
        end
    end)
    saveLight()
end

local function hasLight()
    return Device:getPowerDevice() ~= nil and Device.hasFrontlight ~= nil and Device:hasFrontlight() and true or false
end

local function hasWarmth()
    local powerd = Device:getPowerDevice()
    return powerd ~= nil and Device.hasNaturalLight ~= nil and Device:hasNaturalLight()
        and powerd.fl_warmth_min ~= nil and powerd.fl_warmth_max ~= nil
end

-- What this device can have, of the items of data/center_items.lua.
function Controls.available(id)
    if id == "wifi" then return wifiAvailable() end
    if id == "sleep" then return Device:canSuspend() and true or false end
    if id == "restart" then return Device:canRestart() and true or false end
    if id == "light" then return hasLight() end
    if id == "warmth" then return hasWarmth() end
    return true
end

-- The sliders that are on, in their order: { id, icon, min, max, base, get, set }.
local function sliderSpecs()
    local powerd = Device:getPowerDevice()
    local all = {}
    if hasLight() then
        all.light = {
            id = "light", icon = "brightness", fallback = "brightness", has_switch = true,
            -- the lowest level that really lights the screen is one above the "off" one;
            -- the percentage counts from the off level
            min = (tonumber(powerd.fl_min) or 0) + 1, max = tonumber(powerd.fl_max) or 100,
            base = tonumber(powerd.fl_min) or 0,
            get = function() return tonumber(powerd:frontlightIntensity()) or 0 end,
            set = function(v)
                powerd:setIntensity(v)
                -- if the light stayed off (that level counts as off here), go up until it lights
                local top = tonumber(powerd.fl_max) or 100
                local try = v
                while v > 0 and try < top and (tonumber(powerd:frontlightIntensity()) or 0) <= 0 do
                    try = try + 1
                    powerd:setIntensity(try)
                end
                if type(powerd.updateResumeFrontlightState) == "function" then
                    powerd:updateResumeFrontlightState()
                end
            end,
        }
    end
    if hasWarmth() then
        all.warmth = {
            id = "warmth", icon = "flame", fallback = "sparkles",
            min = powerd.fl_warmth_min, max = powerd.fl_warmth_max,
            get = function() return powerd:toNativeWarmth(powerd:frontlightWarmth()) end,
            set = function(v) powerd:setWarmth(powerd:fromNativeWarmth(v)) end,
        }
    end
    local specs = {}
    for _i, id in ipairs(CenterItems.enabledIds("light")) do specs[#specs + 1] = all[id] end
    return specs
end

-- One of the reader's own actions that was brought to the top (nil for anything else). `state`: nil when it does not
-- turn anything on and off.
local function actionTile(id)
    local c = CustomActions.get(id)
    return c and {
        id = id, action = "custom", c = c, spec = c.icon, state = CustomActions.state(c),
        label = function() return c.name end,
        on = function() return CustomActions.state(c) == true end,
    } or nil
end

-- The tiles that are on, in their order: { id, icon, label, on(), toggle(ui) } for a
-- switch, { id, icon, label, action = "library" | "settings" | "run" } for a button that only opens
-- something or runs a KOReader action (`run`: its id); it is never black. See actionTile too. Library is there only inside a book.
local function tileDefs(ui)
    local all = {}
    if ui and ui.document then
        all.library = {
            id = "library", action = "library",
            icon = function() return "my-books" end,
            label = function() return _("Library") end,
            on = function() return false end,
        }
    end
    if wifiAvailable() then
        all.wifi = {
            id = "wifi",
            icon = function() return wifiOn() and "wifi" or "wifi-off" end,
            label = function() return _("Wi-Fi") end, say = wifiName,
            on = wifiOn,
            toggle = function() wifiToggle() end,
        }
    end
    all.night = {
        id = "night", icon = function() return "contrast" end,
        label = function() return _("Night mode") end,
        on = function() return G_reader_settings:isTrue("night_mode") end,
        toggle = function(ui_) sendEvent(ui_, "ToggleNightMode") end,
    }
    all.settings = {
        id = "settings", action = "settings",
        icon = function() return "settings" end,
        label = function() return _("Settings") end,
        on = function() return false end,
    }
    if Controls.available("sleep") then
        all.sleep = {
            id = "sleep", action = "run", run = "suspend",
            icon = function() return "moon" end,
            label = function() return _("Sleep") end,
            on = function() return false end,
        }
    end
    if Controls.available("restart") then
        all.restart = {
            id = "restart", action = "run", run = "restart",
            icon = function() return "refresh-cw" end,
            label = function() return _("Restart") end,
            on = function() return false end,
        }
    end
    local tiles = {}
    for _i, id in ipairs(CenterItems.enabledIds("tiles", ui and ui.document ~= nil)) do
        tiles[#tiles + 1] = all[id] or actionTile(id)
    end
    return tiles
end

-- A string that changes when a tile changes (its state, or the name of the network).
function Controls.stateSig(ui)
    local parts = {}
    for _i, t in ipairs(tileDefs(ui)) do
        local ok, on = pcall(t.on)
        local extra = ""
        if t.id == "wifi" then extra = tostring(wifiName() or "") end
        parts[#parts + 1] = t.id .. ":" .. ((ok and on) and "1" or "0") .. extra
    end
    return table.concat(parts, ",")
end

-- ── A slider ───────────────────────────────────────────────────────────────
-- - [pill: black up to the value, grey after] +. The icon and the level are inside the pill. No knob: the fill reaches the
-- finger. Tap the track to jump, drag it (or swipe on it) to move; - and + move it one step. A tap on the sun turns the
-- light off, and on again at the level it had.
local Slider = Widget:extend{ spec = nil, width = 0 }

function Slider:init()
    self.h = U(40)
    self.track_h = U(34)
    self.step_w = U(26)   -- the room of the - and of the +
    self.gap = U(8)
    self.icon = ActionIcon.widget("lumina:" .. self.spec.icon, U(20), self.spec.fallback)
    self.minus_icon = ActionIcon.widget("lumina:minus", U(18), "square-minus")
    self.plus_icon = ActionIcon.widget("lumina:plus", U(18), "square-plus")
    self.dimen = Geom:new{ x = 0, y = 0, w = self.width, h = self.h }
    self.track = { x = 0, y = 0, w = 1, h = self.h }
    self.icon_rect = { x = 0, y = 0, w = 0, h = self.h }
    self.minus_rect = { x = 0, y = 0, w = 1, h = self.h }
    self.plus_rect = { x = 0, y = 0, w = 1, h = self.h }
    self:readValue()
end

function Slider:getSize() return self.dimen end

-- The fraction (0..1) the hardware has now, and the drawing of it.
function Slider:readValue()
    local s = self.spec
    local base = s.base or s.min
    local ok, v = pcall(s.get)
    v = ok and tonumber(v) or base
    self.frac = math.max(0, math.min(1, (v - base) / math.max(s.max - base, 1)))
    self:freeDrawing()
    local w, h = self.width - 2 * (self.step_w + self.gap), self.track_h
    self.fill = self.frac > 0 and math.max(h, math.floor(self.frac * w + 0.5)) or 0
    self.picture = Smooth.picture(w, h, function(ink)
        ink:rect(0, 0, w, h, TRACK, h / 2)
        if self.fill > 0 then ink:rect(0, 0, self.fill, h, 0x00, h / 2) end
    end, 0xFF)
    -- the level is at the right end; when the fill gets there, it goes with the end of the fill, in white
    self.label = TextWidget:new{
        text = math.floor(self.frac * 100 + 0.5) .. "%", face = LuminaWidgets.face(15), bold = true,
    }
    local lw = self.label:getSize().w
    local covered = w - self.fill < lw + U(20)
    self.label.fgcolor = covered and WHITE or BLACK
    self.label_x = (covered and self.fill or w) - U(14) - lw
end

function Slider:freeDrawing()
    if self.picture then self.picture:free() end
    if self.label then self.label:free() end
    self.picture, self.label = nil, nil
end

function Slider:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    local function middle(widget, left, w)
        local size = widget:getSize()
        widget:paintTo(bb, left + math.floor((w - size.w) / 2), y + math.floor((self.h - size.h) / 2))
    end
    local tx, tw = x + self.step_w + self.gap, self.picture:getSize().w
    self.track = { x = tx, y = y, w = tw, h = self.h }
    middle(self.minus_icon, x, self.step_w)
    middle(self.plus_icon, x + self.width - self.step_w, self.step_w)
    self.minus_rect = { x = x - U(10), y = y, w = self.step_w + U(10) + math.floor(self.gap / 2), h = self.h }
    self.plus_rect = { x = tx + tw + math.ceil(self.gap / 2), y = y, w = self.step_w + U(10) + self.gap, h = self.h }
    self.picture:paintTo(bb, tx, y + math.floor((self.h - self.track_h) / 2))
    -- the icon in the round end of the track: white on the fill, black when the light is off
    local icon = self.fill > 0 and LuminaWidgets.inverted(self.icon) or self.icon
    middle(icon, tx, self.track_h)
    self.icon_rect = { x = tx, y = y, w = self.spec.has_switch and self.track_h or 0, h = self.h }
    self.label:paintTo(bb, tx + self.label_x, y + math.floor((self.h - self.label:getSize().h) / 2))
end

-- Whether a point is on the track (a little wider than it is drawn, so its ends can be grabbed; the
-- - and + are right beside it, so not much).
function Slider:hit(pos)
    local t = self.track
    local pad = U(4)
    return pos.x >= t.x - pad and pos.x < t.x + t.w + pad and pos.y >= t.y and pos.y < t.y + t.h
end

local function inRect(r, pos)
    return pos.x >= r.x and pos.x < r.x + r.w and pos.y >= r.y and pos.y < r.y + r.h
end

function Slider:hitIcon(pos) return inRect(self.icon_rect, pos) end
function Slider:hitMinus(pos) return inRect(self.minus_rect, pos) end
function Slider:hitPlus(pos) return inRect(self.plus_rect, pos) end

function Slider:repaint(mode)
    UIManager:setDirty("all", function() return mode or "ui", self.dimen end)
end

-- Moves to the x of the finger. `mode`: "fast" while dragging, "ui" when it ends.
function Slider:setFromX(x, mode)
    local s = self.spec
    local base = s.base or s.min
    local frac = math.max(0, math.min(1, (x - self.track.x) / math.max(self.track.w, 1)))
    local v = math.floor(base + frac * (s.max - base) + 0.5)
    v = math.max(s.min, math.min(s.max, v))
    if frac <= 0 and s.base then v = s.base end   -- the very start of the light's track is "off"
    local ok_c, current = pcall(s.get)
    if not (ok_c and tonumber(current) == v) then
        pcall(s.set, v)
        self.changed = true
    end
    self:readValue()
    self:repaint(mode)
end

-- The - and +: one step down or up. Going up from the light being off lights the lowest level;
-- going down stops at the lowest lit level (the sun is what turns the light off).
function Slider:step(dir)
    local s = self.spec
    local ok, cur = pcall(s.get)
    cur = ok and tonumber(cur) or (s.base or s.min)
    local v
    if dir > 0 then
        v = math.min(s.max, math.max(s.min, cur + 1))
    elseif cur <= s.min then
        v = cur
    else
        v = cur - 1
    end
    if v ~= cur then
        pcall(s.set, v)
        self.changed = true
    end
    self:readValue()
    self:repaint("ui")
    self:commit()
end

function Slider:commit()
    if self.changed then
        saveLight()
        self.changed = false
    end
end

function Slider:free()
    self:freeDrawing()
    for _i, w in ipairs({ self.icon, self.minus_icon, self.plus_icon }) do
        if w.free then pcall(function() w:free() end) end
    end
end

-- ── The page ───────────────────────────────────────────────────────────────
-- Each thing goes to the card of its subject, in the order the reader gave them: what turns something on and off, what
-- runs something of the reader (before the other actions), and what is about the device.
function Controls.sort(tiles, actions)
    local switches, runs, device = {}, {}, {}
    for _i, t in ipairs(tiles) do
        local icon = t.icon and "lumina:" .. t.icon() or t.spec
        if t.toggle or t.state ~= nil then
            local ok, on = pcall(t.on)
            on = ok and on == true
            switches[#switches + 1] = {
                icon = icon, name = t.label(), say = on and t.say and t.say() or nil, on = on,
                hit = { kind = t.action or "tile", tile = t },
            }
        elseif t.c then
            runs[#runs + 1] = { c = t.c }
        else
            device[#device + 1] = { icon = icon, name = t.label(), hit = { kind = t.action, tile = t } }
        end
    end
    for _i, e in ipairs(actions) do runs[#runs + 1] = e end
    return switches, runs, device
end

function Controls.build(ui, inner, opts)
    local switches, actions, device = Controls.sort(tileDefs(ui), opts.actions or {})
    if opts.hide_text then
        device[#device + 1] = { icon = "lumina:menu", name = opts.hide_text, hit = { kind = "hide" } }
    end
    local sliders = {}
    for i, spec in ipairs(sliderSpecs()) do
        sliders[i] = function(width) return Slider:new{ spec = spec, width = width } end
    end
    local widget, refs = CenterPage.build{
        width = inner, max_h = opts.max_h, top = opts.top, page = opts.page,
        switches = switches, sliders = sliders, actions = actions, device = device,
    }
    refs.ui = ui
    return widget, refs
end

function Controls.sliderAt(refs, pos)
    for _i, s in ipairs(refs and refs.sliders or {}) do
        if s:hit(pos) then return s end
    end
end

function Controls.hit(refs, pos)
    if not refs then return nil end
    for _i, s in ipairs(refs.sliders or {}) do
        if s:hitMinus(pos) then return { kind = "step", slider = s, dir = -1 } end
        if s:hitPlus(pos) then return { kind = "step", slider = s, dir = 1 } end
        if s:hitIcon(pos) then return { kind = "light", slider = s } end
        if s:hit(pos) then return { kind = "slider", slider = s } end
    end
    return refs.hit(pos)
end

-- Runs the tap on a switch, the sun of the brightness or a slider's track. Library, Settings and
-- Hide belong to the menu (menu_tab.lua).
function Controls.tap(refs, hit, pos)
    if hit.kind == "tile" then
        pcall(hit.tile.toggle, refs.ui)
        return true
    elseif hit.kind == "light" then
        toggleLight()
        hit.slider:readValue()
        hit.slider:repaint("ui")
        return true
    elseif hit.kind == "step" then
        hit.slider:step(hit.dir)
        return true
    elseif hit.kind == "slider" and pos then
        hit.slider:setFromX(pos.x, "ui")
        hit.slider:commit()
        return true
    end
    return false
end

return Controls
