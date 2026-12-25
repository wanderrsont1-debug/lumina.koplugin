-- lumina/ui/controls.lua — Lumina
-- What the Action center (menu_tab.lua) shows: the quick settings, in the
-- spirit of Apple's Control Center and the Kindle's quick settings. Quiet, simple, no
-- borders: rounded tiles that are black when what they switch is on and grey when it
-- is off (the same rule as the round buttons of the actions).
--
--   [Library] [Wi-Fi] [Night mode] [Settings] [Sleep] [Restart]   the tiles (Library only inside a
--                                                              book), in two rows when they do not fit in one
--   (sun) - [██████████░░░░░░░░░] +  60%                       brightness (tap the sun: light on / off; the
--                                                              sun is a black round switch when the light is
--                                                              on and a grey one when it is off; - and + move
--                                                              the level one step, with no pill)
--   (flame) - [█████░░░░░░░░░░░░░] +  25%                      warmth (only when the screen has it)
--   ( ) ( ) ( ) ( ) >                       Hide (sliders)     the custom actions (menu_tab.lua's
--                                                              Strip) and, at the right end, Hide / Show
--                                                              KOReader menu
--
-- Each of these can be turned off and moved in Settings > Actions > What it shows
-- (data/center_items.lua).
--
-- This file builds the page and reads what it switches; menu_tab.lua puts it in the
-- menu, routes the taps and the drag of the sliders to it, and draws it again when
-- something changes. Library, Settings, Sleep, Restart and Hide are not switches: they only say what was
-- tapped, and menu_tab.lua does the rest.
--
--   Controls.stateSig(ui)        a string that changes when the state of a tile changes
--   Controls.build(touch_menu, ui, inner, opts)
--                                the page: returns the widget and its refs (rects of the parts)
--                                opts = { make_strip = function(width) -> Strip or nil,
--                                         hide_text = "Hide" (nil: no such button) }
--   Controls.available(id)       whether this device has an item of data/center_items.lua
--   Controls.hit(refs, pos)      what is under a point: { kind = "tile", tile } (a switch),
--                                { kind = "library" }, { kind = "settings" }, { kind = "run", tile }
--                                (Sleep, Restart: tile.run is a KOReader action), { kind = "custom",
--                                tile } (an action of the reader: tile.c), { kind = "slider",
--                                slider }, { kind = "light", slider }, { kind = "step", slider,
--                                dir = -1 | 1 } (the - and +), { kind = "hide" } or nil
--   Controls.sliderAt(refs, pos) the slider whose track is under a point, or nil
--   Controls.tap(touch_menu, refs, hit, pos)   runs what a tap on a switch or a slider does

local Blitbuffer     = require("ffi/blitbuffer")
local Device         = require("device")
local Event          = require("ui/event")
local Geom           = require("ui/geometry")
local TextBoxWidget  = require("ui/widget/textboxwidget")
local TextWidget     = require("ui/widget/textwidget")
local UIManager      = require("ui/uimanager")
local VerticalGroup  = require("ui/widget/verticalgroup")
local VerticalSpan   = require("ui/widget/verticalspan")
local Widget         = require("ui/widget/widget")
local FrameContainer = require("ui/widget/container/framecontainer")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local ActionIcon     = require("lumina.ui.action_icon")
local CenterItems    = require("lumina.data.center_items")
local CustomActions  = require("lumina.data.custom_actions")
local LuminaWidgets  = require("lumina.ui.widgets")
local OptionSheet    = require("lumina.ui.option_sheet")
local _              = require("lumina.i18n")

local Screen = Device.screen
local BLACK, WHITE = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE
local C_TAG = Blitbuffer.Color8(0xDD)   -- grey of a tile / a track that is off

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

-- One of the reader's own actions as a tile (nil for anything else): black while what it
-- switches is on, as its round button would be.
local function actionTile(id)
    local c = CustomActions.get(id)
    return c and {
        id = id, action = "custom", c = c, spec = c.icon,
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
            label = function() return wifiName() or _("Wi-Fi") end,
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

-- ── The tiles ──────────────────────────────────────────────────────────────
local TileRow = Widget:extend{ tiles = nil, width = 0 }

function TileRow:init()
    self.gap = U(10)
    self.tile_h = U(70)
    self.radius = U(16)
    self.isz = U(26)
    self.widgets = {}
    local n = #self.tiles
    self.tile_w = math.floor((self.width - (n - 1) * self.gap) / math.max(1, n))
    self.cells = {}
    for i, t in ipairs(self.tiles) do
        local ok_on, on = pcall(t.on)
        local icon = ActionIcon.widget(t.icon and "lumina:" .. t.icon() or t.spec, self.isz, "sparkles")
        local label = TextWidget:new{
            text = t.label(), face = LuminaWidgets.face(13),
            max_width = self.tile_w - 2 * U(5), truncate_with_ellipsis = true,
        }
        self.widgets[#self.widgets + 1] = icon
        self.widgets[#self.widgets + 1] = label
        self.cells[i] = { tile = t, on = ok_on and on == true, icon = icon, label = label }
    end
    self.dimen = Geom:new{ x = 0, y = 0, w = self.width, h = self.tile_h }
end

function TileRow:getSize() return self.dimen end

function TileRow:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    for i, cell in ipairs(self.cells) do
        local left = x + (i - 1) * (self.tile_w + self.gap)
        bb:paintRoundedRect(left, y, self.tile_w, self.tile_h, cell.on and BLACK or C_TAG, self.radius)
        local isz = cell.icon:getSize()
        local lsz = cell.label:getSize()
        local content_h = isz.h + U(6) + lsz.h
        local top = y + math.floor((self.tile_h - content_h) / 2)
        local ix = left + math.floor((self.tile_w - isz.w) / 2)
        local lx = left + math.floor((self.tile_w - lsz.w) / 2)
        local ly = top + isz.h + U(6)
        if cell.on then
            -- white on black: drawn black on white, then inverted
            bb:paintRect(ix, top, isz.w, isz.h, WHITE)
            cell.icon:paintTo(bb, ix, top)
            bb:invertRect(ix, top, isz.w, isz.h)
            bb:paintRect(lx, ly, lsz.w, lsz.h, WHITE)
            cell.label:paintTo(bb, lx, ly)
            bb:invertRect(lx, ly, lsz.w, lsz.h)
        else
            cell.icon:paintTo(bb, ix, top)
            cell.label:paintTo(bb, lx, ly)
        end
    end
end

function TileRow:hit(pos)
    local x, y = self.dimen.x, self.dimen.y
    if pos.y < y or pos.y >= y + self.tile_h or pos.x < x or pos.x >= x + self.width then return nil end
    local step = self.tile_w + self.gap
    local i = math.floor((pos.x - x) / step) + 1
    local cell = self.cells[i]
    if cell and pos.x < x + (i - 1) * step + self.tile_w + math.floor(self.gap / 2) then return cell.tile end
end

function TileRow:free()
    for _i, w in ipairs(self.widgets or {}) do
        if w.free then pcall(function() w:free() end) end
    end
    self.widgets = {}
end

-- The tiles in rows, as many in each as let every name fit (3 to 6). The rows are filled evenly,
-- the longer ones first.
local function splitTiles(tiles, width)
    local n = #tiles
    local widest = 0
    for _i, t in ipairs(tiles) do
        -- the name of a network can be long and comes and goes: it is cut instead
        local label = TextWidget:new{ text = t.id == "wifi" and _("Wi-Fi") or t.label(), face = LuminaWidgets.face(13) }
        widest = math.max(widest, label:getSize().w)
        label:free()
    end
    local cols = math.min(n, 6)
    while cols > 3 and math.floor((width - (cols - 1) * U(10)) / cols) - 2 * U(5) < widest do cols = cols - 1 end
    local rows, count = {}, math.ceil(n / cols)
    local next_i = 1
    for r = 1, count do
        rows[r] = {}
        for _i = 1, math.ceil((n - next_i + 1) / (count - r + 1)) do
            rows[r][#rows[r] + 1] = tiles[next_i]
            next_i = next_i + 1
        end
    end
    return rows
end

-- ── A slider ───────────────────────────────────────────────────────────────
-- [switch or icon] [-] [pill: black up to the value, grey after] [+] [60%]. No knob: the fill
-- reaches the finger. Tap the track to jump, drag it (or swipe on it) to move; - and + (just
-- icons, no pill) move it one step. The brightness has a round switch at the left: black with
-- a white sun when the light is on, grey with a black one when it is off (tap it to switch);
-- the warmth has its icon alone in the same place, so the tracks line up.
local Slider = Widget:extend{ spec = nil, width = 0 }

function Slider:init()
    self.h = U(40)
    self.track_h = U(26)
    self.gap = U(10)
    self.slot = U(36)     -- the round switch (or the room of the icon)
    self.isz = U(20)      -- the icon in it
    self.step_sz = U(20)  -- the - and +
    self.icon = ActionIcon.widget("lumina:" .. self.spec.icon, self.isz, self.spec.fallback)
    self.minus_icon = ActionIcon.widget("lumina:minus", self.step_sz, "square-minus")
    self.plus_icon = ActionIcon.widget("lumina:plus", self.step_sz, "square-plus")
    local probe = TextWidget:new{ text = "100%", face = LuminaWidgets.face(14) }
    self.pct_w = probe:getSize().w
    probe:free()
    self.dimen = Geom:new{ x = 0, y = 0, w = self.width, h = self.h }
    self.track = { x = 0, y = 0, w = 1, h = self.h }
    self.icon_rect = { x = 0, y = 0, w = 1, h = self.h }
    self.minus_rect = { x = 0, y = 0, w = 1, h = self.h }
    self.plus_rect = { x = 0, y = 0, w = 1, h = self.h }
    self:readValue()
end

function Slider:getSize() return self.dimen end

-- The fraction (0..1) the hardware has now, whether the light is on (the brightness) and the
-- text beside the track.
function Slider:readValue()
    local s = self.spec
    local base = s.base or s.min
    local ok, v = pcall(s.get)
    v = ok and tonumber(v) or base
    self.frac = math.max(0, math.min(1, (v - base) / math.max(s.max - base, 1)))
    if s.has_switch then self.on = frontlightIsOn() end
    if self.label and self.label.free then self.label:free() end
    self.label = TextWidget:new{
        text = math.floor(self.frac * 100 + 0.5) .. "%",
        face = LuminaWidgets.face(14), fgcolor = LuminaWidgets.subtitleColor(),
    }
end

function Slider:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    -- the switch (or the icon alone) at the left
    local sy = y + math.floor((self.h - self.slot) / 2)
    local isz = self.icon:getSize()
    local ix = x + math.floor((self.slot - isz.w) / 2)
    local iy = y + math.floor((self.h - isz.h) / 2)
    if self.spec.has_switch then
        bb:paintRoundedRect(x, sy, self.slot, self.slot, self.on and BLACK or C_TAG, math.floor(self.slot / 2))
        if self.on then
            -- white on black: drawn black on white, then inverted
            bb:paintRect(ix, iy, isz.w, isz.h, WHITE)
            self.icon:paintTo(bb, ix, iy)
            bb:invertRect(ix, iy, isz.w, isz.h)
        else
            self.icon:paintTo(bb, ix, iy)
        end
    else
        self.icon:paintTo(bb, ix, iy)
    end
    self.icon_rect = { x = x - U(6), y = y, w = self.slot + U(6), h = self.h }
    -- - [track] + and the percentage
    local msz = self.minus_icon:getSize()
    local mx = x + self.slot + self.gap
    local tx = mx + self.step_sz + self.gap
    local tw = self.width - self.slot - self.gap - 2 * (self.step_sz + self.gap) - self.gap - self.pct_w
    local px = tx + tw + self.gap
    self.minus_icon:paintTo(bb, mx + math.floor((self.step_sz - msz.w) / 2), y + math.floor((self.h - msz.h) / 2))
    local psz = self.plus_icon:getSize()
    self.plus_icon:paintTo(bb, px + math.floor((self.step_sz - psz.w) / 2), y + math.floor((self.h - psz.h) / 2))
    self.minus_rect = { x = mx - self.gap, y = y, w = self.step_sz + 2 * self.gap, h = self.h }
    self.plus_rect = { x = px - self.gap, y = y, w = self.step_sz + 2 * self.gap, h = self.h }
    local ty = y + math.floor((self.h - self.track_h) / 2)
    local r = math.floor(self.track_h / 2)
    self.track = { x = tx, y = y, w = tw, h = self.h }
    bb:paintRoundedRect(tx, ty, tw, self.track_h, C_TAG, r)
    if self.frac > 0 then
        bb:paintRoundedRect(tx, ty, math.max(self.track_h, math.floor(self.frac * tw + 0.5)), self.track_h, BLACK, r)
    end
    local lsz = self.label:getSize()
    self.label:paintTo(bb, x + self.width - lsz.w, y + math.floor((self.h - lsz.h) / 2))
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
    for _i, w in ipairs({ self.icon, self.minus_icon, self.plus_icon, self.label }) do
        if w and w.free then pcall(function() w:free() end) end
    end
    self.icon, self.minus_icon, self.plus_icon, self.label = nil, nil, nil, nil
end

-- ── The page ───────────────────────────────────────────────────────────────
-- The Hide / Show button: a text in italics with an icon after it and no pill (the same look
-- as the one on the book card).
local function hideButton(text)
    local ok, italic = pcall(function() return require("ui/font"):getFace("NotoSans-Italic.ttf", 15) end)
    local label = TextWidget:new{ text = text, face = (ok and italic) or LuminaWidgets.face(14), fgcolor = BLACK }
    return FrameContainer:new{
        bordersize = 0, padding = 0, margin = 0,
        HorizontalGroup:new{
            align = "center",
            label,
            HorizontalSpan:new{ width = U(8) },
            OptionSheet.iconWidget("adjust", U(18), BLACK),
        },
    }
end

-- opts.make_strip(width): the row of the custom actions (menu_tab.lua's Strip) as wide as it is
--   told, or nil when there are none
-- opts.hide_text: "Hide" or "Show", or nil for no such button
function Controls.build(touch_menu, ui, inner, opts)
    opts = opts or {}
    local refs = { sliders = {}, ui = ui }
    local group = VerticalGroup:new{ align = "left" }
    group[#group + 1] = VerticalSpan:new{ width = U(2) }

    local tiles = tileDefs(ui)
    refs.tile_rows = {}
    if #tiles > 0 then
        for i, row_tiles in ipairs(splitTiles(tiles, inner)) do
            if i > 1 then group[#group + 1] = VerticalSpan:new{ width = U(10) } end
            local row = TileRow:new{ tiles = row_tiles, width = inner }
            refs.tile_rows[i] = row
            group[#group + 1] = row
        end
        group[#group + 1] = VerticalSpan:new{ width = U(12) }
    end

    for _i, spec in ipairs(sliderSpecs()) do
        local slider = Slider:new{ spec = spec, width = inner }
        refs.sliders[#refs.sliders + 1] = slider
        group[#group + 1] = slider
        group[#group + 1] = VerticalSpan:new{ width = U(4) }
    end
    if #refs.sliders > 0 then group[#group + 1] = VerticalSpan:new{ width = U(8) } end

    -- The last row: the custom actions and, flush with the right edge, Hide / Show. The actions
    -- give up the room it takes (they scroll when they do not fit).
    local hide_w, gap = 0, 0
    if opts.hide_text then
        refs.hide = hideButton(opts.hide_text)
        hide_w, gap = refs.hide:getSize().w, U(14)
    end
    refs.strip = opts.make_strip and opts.make_strip(math.max(U(60), inner - hide_w - gap)) or nil
    if refs.strip or refs.hide then
        local row = HorizontalGroup:new{ align = "center" }
        if refs.strip then row[#row + 1] = refs.strip end
        if refs.hide then
            local strip_w = refs.strip and refs.strip:getSize().w or 0
            row[#row + 1] = HorizontalSpan:new{ width = math.max(0, inner - strip_w - hide_w) }
            row[#row + 1] = refs.hide
        end
        group[#group + 1] = row
        group[#group + 1] = VerticalSpan:new{ width = U(6) }
    elseif #tiles == 0 and #refs.sliders == 0 then
        group[#group + 1] = TextBoxWidget:new{
            text = _("Nothing to show here. Choose what goes here in Settings > Actions > What it shows."),
            face = LuminaWidgets.secondaryFace(14), width = inner, fgcolor = LuminaWidgets.subtitleColor(),
        }
        group[#group + 1] = VerticalSpan:new{ width = U(6) }
    end
    return group, refs
end

local function inside(rect, pos, pad)
    pad = pad or 0
    return rect and pos.x >= rect.x - pad and pos.x < rect.x + rect.w + pad
        and pos.y >= rect.y - pad and pos.y < rect.y + rect.h + pad
end

function Controls.sliderAt(refs, pos)
    for _i, s in ipairs(refs and refs.sliders or {}) do
        if s:hit(pos) then return s end
    end
end

function Controls.hit(refs, pos)
    if not refs then return nil end
    for _i, row in ipairs(refs.tile_rows or {}) do
        local tile = row:hit(pos)
        if tile then return { kind = tile.action or "tile", tile = tile } end
    end
    for _i, s in ipairs(refs.sliders or {}) do
        if s:hitMinus(pos) then return { kind = "step", slider = s, dir = -1 } end
        if s:hitPlus(pos) then return { kind = "step", slider = s, dir = 1 } end
        if s:hit(pos) then return { kind = "slider", slider = s } end
        if s.spec.has_switch and s:hitIcon(pos) then return { kind = "light", slider = s } end
    end
    if refs.hide and inside(refs.hide.dimen, pos, U(10)) then return { kind = "hide" } end
end

-- Runs the tap on a switch, the sun of the brightness or a slider's track. Library, Settings and
-- Hide belong to the menu (menu_tab.lua).
function Controls.tap(touch_menu, refs, hit, pos)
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
