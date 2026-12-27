-- lumina/ui/popup.lua — Lumina
-- Placement and refresh for the small status bar popups (brightness, Wi-Fi,
-- battery, clock): a box with rounded corners and a thin outline, floating
-- just under the status bar (no pointer towards the icon that opened it).
-- Showing and closing refresh only the box.

local Device          = require("device")
local Geom            = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan  = require("ui/widget/horizontalspan")
local OverlapGroup    = require("ui/widget/overlapgroup")
local UIManager       = require("ui/uimanager")
local VerticalGroup   = require("ui/widget/verticalgroup")
local VerticalSpan    = require("ui/widget/verticalspan")
local LuminaPrefs     = require("lumina.data.prefs")
local LuminaMetrics   = require("lumina.ui.metrics")
local Refresh         = require("lumina.ui.refresh")

local Screen = Device.screen

local LuminaPopup = {}

-- Corner radius of the status bar popups: the same rounding as the book menu
-- (book_menu.lua) and the sheets.
function LuminaPopup.boxRadius()
    return Screen:scaleBySize(14)
end

-- Corner radius of the large panels (Lumina Settings, About, book details):
-- square, as on the e-reader.
function LuminaPopup.radius()
    return 0
end

-- Screen area of a large panel (Lumina Settings, About): inset from the
-- screen edges, so the screen below shows around it.
function LuminaPopup.panelRect()
    local W, H = Screen:getWidth(), Screen:getHeight()
    local side = Screen:scaleBySize(22)
    local top = Screen:scaleBySize(36)
    return Geom:new{ x = side, y = top, w = W - 2 * side, h = H - top - side }
end

function LuminaPopup.width()
    return math.floor(Screen:getWidth() / 2)
end

-- Gap between the status bar and the box.
local function topGap() return Screen:scaleBySize(8) end

-- Top-left corner for the popup of the clock, `fw` wide: left-aligned under the status bar, or under the clock
-- when that is in the middle of the bar.
function LuminaPopup.originClock(fw)
    local bar = LuminaMetrics.statusBar()
    local x, middle = bar.margin, LuminaPopup.anchor("clock")
    if middle and LuminaPrefs.choice("clock_place") == "center" then
        x = math.max(x, math.min(middle - math.floor(fw / 2), Screen:getWidth() - bar.margin - fw))
    end
    return x, bar.bottom + topGap()
end

-- Top-left corner of a box `fw` wide: its right edge lines up with the right
-- edge of the status bar.
function LuminaPopup.origin(fw)
    local bar = LuminaMetrics.statusBar()
    local x = Screen:getWidth() - bar.margin - fw
    local y = bar.bottom + topGap()
    return x, y
end

-- Screen x of the middle of each status bar item, recorded when the bar is
-- built (widgets.lua): "clock", "brightness", "wifi", "battery", "search".
local anchors = {}

function LuminaPopup.setAnchor(name, x)
    anchors[name] = x
end

function LuminaPopup.anchor(name)
    return anchors[name]
end

-- Top-left corner of a menu of w x h for what is at `a` (a Geom; nil: the middle of the screen): under it, over it or beside
-- it, where there is room. near: the x of the finger, for something wider than the menu.
function LuminaPopup.beside(a, w, h, near)
    local floor, max, min = math.floor, math.max, math.min
    local W, H, edge, air = Screen:getWidth(), Screen:getHeight(), Screen:scaleBySize(8), Screen:scaleBySize(4)
    if not a then return floor((W - w) / 2), floor((H - h) / 2) end
    local x = a.x + a.w / 2 <= W / 2 and a.x or a.x + a.w - w
    if near and a.w > w then x = near - w / 2 end
    local y = a.y + a.h + air
    if y + h > H - edge then y = a.y - air - h end
    if y < edge then
        -- (no room under it nor over it)
        y = a.y + (a.h - h) / 2
        if a.x + a.w + air + w <= W - edge then
            x = a.x + a.w + air
        elseif a.x - air - w >= edge then
            x = a.x - air - w
        end
    end
    return floor(max(edge, min(x, W - edge - w))), floor(max(edge, min(y, H - edge - h)))
end

-- Full-screen transparent layer with `box` drawn at (fx, fy). (Older callers
-- still pass an anchor for a pointer; there is none now and it is ignored.)
function LuminaPopup.place(dimen, fx, fy, box)
    return OverlapGroup:new{
        dimen = dimen,
        VerticalGroup:new{
            align = "left",
            VerticalSpan:new{ width = fy },
            HorizontalGroup:new{ HorizontalSpan:new{ width = fx }, box },
        },
    }
end

-- The part of the screen to refresh for `popup`: its box, with a little
-- around it so the rounded outline is drawn and cleared completely.
local function region(popup)
    local d = popup.frame_dimen
    if not d then return nil end
    local m = Screen:scaleBySize(2)
    return Geom:new{ x = d.x - m, y = d.y - m, w = d.w + 2 * m, h = d.h + 2 * m }
end

-- Shows `popup` and refreshes only its box (popup.frame_dimen).
function LuminaPopup.show(popup)
    UIManager:show(popup, "ui", region(popup))
    -- Once more when the panel is free, in case this first update is lost.
    Refresh.settle(popup, function() return region(popup) end)
end

-- Closes `popup`. The screen below is repainted and the box area refreshed,
-- so no trace of the box is left on e-ink.
function LuminaPopup.close(popup)
    UIManager:close(popup, "ui", region(popup))
end

return LuminaPopup
