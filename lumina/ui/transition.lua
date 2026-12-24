-- lumina/ui/transition.lua — Lumina
-- The strip along the foot of the screen that tells what KOReader is busy with: "Opening" while a book opens and
-- "Closing" while it closes, with the name of the book. The page stays in view over it. It is painted at once, so
-- it is on screen during the slow part, and nothing else can be tapped until it goes. Lumina Settings turn it on
-- and off (General > Opening and closing).
--
--   Transition.opening(file)   shows it for the book that is about to open. The area it covers, or nil when it is off
--   Transition.closing(file)   the same for a book that closes (file: nil when it is not known)
--   Transition.region()        the area it covers, or nil when none is shown
--   Transition.close()         takes it away

local Blitbuffer      = require("ffi/blitbuffer")
local Device          = require("device")
local Geom            = require("ui/geometry")
local InputContainer  = require("ui/widget/container/inputcontainer")
local TextWidget      = require("ui/widget/textwidget")
local UIManager       = require("ui/uimanager")
local _               = require("lumina.i18n")
local LuminaPrefs     = require("lumina.data.prefs")
local LuminaWidgets   = require("lumina.ui.widgets")

local Screen = Device.screen
local function U(n) return Screen:scaleBySize(n) end

local LuminaTransition = {}

local HEIGHT, SIDE = 44, 20      -- dp

-- The window covers the screen, so it gets the taps; `box_dimen` is the strip, the only part it draws.
local Strip = InputContainer:extend{ name = "lumina_transition", text = nil }

function Strip:init()
    local W, H, h = Screen:getWidth(), Screen:getHeight(), U(HEIGHT)
    self.dimen = Geom:new{ x = 0, y = 0, w = W, h = H }
    self.box_dimen = Geom:new{ x = 0, y = H - h, w = W, h = h }
    self.label = TextWidget:new{
        text = self.text, face = LuminaWidgets.face(17), bold = true, fgcolor = Blitbuffer.COLOR_WHITE,
        max_width = W - 2 * U(SIDE),
    }
end

function Strip:paintTo(bb)
    local b, size = self.box_dimen, self.label:getSize()
    bb:paintRect(b.x, b.y, b.w, b.h, Blitbuffer.COLOR_BLACK)
    self.label:paintTo(bb, b.x + math.floor((b.w - size.w) / 2), b.y + math.floor((b.h - size.h) / 2))
end

function Strip:onCloseWidget() self.label:free() end

local current = nil

-- True when it is turned on (off by default). On, KOReader's "Opening file" message is hidden; off, opening and
-- closing look exactly as in KOReader.
function LuminaTransition.enabled()
    return LuminaPrefs.get("transition") == true
end

local function titleOf(file)
    if not file then return nil end
    local ok, meta = pcall(function() return require("lumina.ui.library_shelf").bookMeta(file) end)
    return ok and meta and meta.title or file:match("([^/]+)%.[^%.]+$") or file:match("[^/]+$")
end

local function show(text, file, modal)
    if not LuminaTransition.enabled() then return nil end
    LuminaTransition.close()
    local title = titleOf(file)
    current = Strip:new{ text = title and text .. "  \u{00B7}  " .. title or text, modal = modal }
    UIManager:show(current, "ui", current.box_dimen)
    UIManager:forceRePaint()
    -- It gets the taps, so it never stays longer than this even if the book never reports back.
    local shown = current
    UIManager:scheduleIn(15, function()
        if current == shown then LuminaTransition.close() end
    end)
    return current.box_dimen
end

-- (not over every window: KOReader may have something to ask before the book opens, as its password)
function LuminaTransition.opening(file) return show(_("Opening"), file, false) end

function LuminaTransition.closing(file) return show(_("Closing"), file, true) end

function LuminaTransition.region() return current and current.box_dimen or nil end

function LuminaTransition.close()
    if current then
        local strip = current
        current = nil
        UIManager:close(strip)
    end
end

return LuminaTransition
