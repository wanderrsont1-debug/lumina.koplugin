-- lumina/ui/cover_splash.lua — Lumina
-- The cover of a book, large and centred on a white screen, with a round close button under it: what a tap on the
-- cover in Book Details shows. A tap anywhere (or Back) closes it.
--
--   CoverSplash.show(file)
--   CoverSplash.close()

local Blitbuffer      = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device          = require("device")
local FrameContainer  = require("ui/widget/container/framecontainer")
local Geom            = require("ui/geometry")
local InputContainer  = require("ui/widget/container/inputcontainer")
local OverlapGroup    = require("ui/widget/overlapgroup")
local UIManager       = require("ui/uimanager")
local Rounded         = require("lumina.ui.rounded")
local LuminaTaps      = require("lumina.ui.taps")
local LuminaWidgets   = require("lumina.ui.widgets")

local Screen = Device.screen

local CoverSplash = {}

local Splash = InputContainer:extend{ modal = true, name = "lumina_cover_splash", file = nil }

function Splash:init()
    local W, H = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = W, h = H }
    -- The largest cover (2:3) that leaves room around it and for the button.
    local cover_h = math.min(math.floor(H * 0.6), math.floor(W * 0.74 * 1.5))
    local cover_w = math.floor(cover_h / 1.5)
    local cover = Rounded.cover(self.file, cover_w, cover_h, { outline = true })
    local sw, sh = LuminaWidgets.coverBox(self.file, cover_w, cover_h)
    sw, sh = math.min(sw or cover_w, cover_w), math.min(sh or cover_h, cover_h)
    local d = Screen:scaleBySize(48)
    local button = FrameContainer:new{
        bordersize = 0, margin = 0, padding = 0, radius = math.floor(d / 2),
        background = Blitbuffer.COLOR_GRAY_E or Blitbuffer.COLOR_LIGHT_GRAY,
        CenterContainer:new{
            dimen = Geom:new{ w = d, h = d },
            LuminaWidgets.icon("close", Screen:scaleBySize(20)),
        },
    }
    local gap = Screen:scaleBySize(28)
    local top = math.floor((H - (sh + gap + d)) / 2)
    cover.overlap_offset = { math.floor((W - sw) / 2), top }
    button.overlap_offset = { math.floor((W - d) / 2), top + sh + gap }
    self[1] = FrameContainer:new{
        bordersize = 0, margin = 0, padding = 0,
        background = Blitbuffer.COLOR_WHITE,
        OverlapGroup:new{ dimen = Geom:new{ w = W, h = H }, cover, button },
    }
    LuminaTaps.add(self, "LuminaSplashClose", 0, 0, W, H, function() self:onClose() end)
    if Device:hasKeys() then
        self.key_events = { Close = { { Device.input.group.Back } } }
    end
end

function Splash:onClose()
    CoverSplash.close()
    return true
end

local current = nil

function CoverSplash.show(file)
    CoverSplash.close()
    current = Splash:new{ file = file }
    UIManager:show(current, "ui", current.dimen)
end

function CoverSplash.close()
    if current then
        local w = current
        current = nil
        UIManager:close(w)
    end
end

return CoverSplash
