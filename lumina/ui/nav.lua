-- lumina/ui/nav.lua — Lumina
-- Bottom navigation bar shared by the Lumina screens: Home and Library.
-- Settings is not here; it opens from the button beside the shelf chips.
-- A short bar under its icon marks the selected tab, like the one under the tabs of the Library and of
-- Home's shelf.
-- Between the two tabs there is room for the page of Home's shelf (see `opts.middle`).
-- The selected tab uses the filled version of its icon (home-filled.svg,
-- my-books-filled.svg).

local _ = require("lumina.i18n")
local Blitbuffer      = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device          = require("device")
local Geom            = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local LineWidget      = require("ui/widget/linewidget")
local OverlapGroup    = require("ui/widget/overlapgroup")
local VerticalGroup   = require("ui/widget/verticalgroup")
local VerticalSpan    = require("ui/widget/verticalspan")
local lfs             = require("libs/libkoreader-lfs")
local LuminaMeta      = require("lumina.meta")
local LuminaRouter    = require("lumina.ui.router")
local LuminaTaps      = require("lumina.ui.taps")
local LuminaWidgets   = require("lumina.ui.widgets")

local Screen = Device.screen

local LuminaNav = {}

-- `icon` is one of Lumina's own icons; `fallback` is the KOReader icon used
-- when that file is missing.
local TABS = {
    { id = "home",  text = _("Home"),    icon = "home",     fallback = "home",    event = "NavHome" },
    { id = "books", text = _("Library"), icon = "my-books", fallback = "library", event = "NavBooks" },
}

-- The icon of a tab: the filled one (`<icon>-filled.svg`) when the tab is
-- selected and the file exists, the regular one otherwise.
local function tabIcon(tab, selected, size)
    if selected then
        local ok, path = pcall(LuminaMeta.icon, tab.icon .. "-filled.svg")
        if ok and path and lfs.attributes(path, "mode") == "file" then
            return LuminaWidgets.customIcon(tab.icon .. "-filled", size, tab.fallback)
        end
    end
    return LuminaWidgets.customIcon(tab.icon, size, tab.fallback)
end

function LuminaNav.height()
    return Screen:scaleBySize(50)
end

-- Registers the tab tap zones on `screen` (sized W x H) and returns the nav
-- widget, pushed to the bottom edge. Use it inside an OverlapGroup.
-- `opts.middle(ges)` is asked first about every tap on the bar: true when it took it
-- (Home: the arrows that turn the page, between the two tabs).
function LuminaNav.attach(screen, W, H, active, opts)
    local nav_h = LuminaNav.height()
    local bar_h = Screen:scaleBySize(3)
    local icon_size = Screen:scaleBySize(26)
    local tab_w = math.floor(W / #TABS)
    local nav_top = H - nav_h

    local row = HorizontalGroup:new{}
    for i, tab in ipairs(TABS) do
        local id = tab.id
        local selected = tab.id == active
        LuminaTaps.add(screen, tab.event, (i - 1) * tab_w, nav_top, tab_w, nav_h, function(ges)
            if opts and opts.middle and opts.middle(ges) then return end
            LuminaRouter.show(id, screen)
        end)
        local cell = OverlapGroup:new{
            dimen = Geom:new{ w = tab_w, h = nav_h },
            VerticalGroup:new{
                VerticalSpan:new{ width = bar_h },
                CenterContainer:new{
                    dimen = Geom:new{ w = tab_w, h = nav_h - bar_h },
                    tabIcon(tab, selected, icon_size),
                },
            },
        }
        if selected then
            local mark = LineWidget:new{
                dimen = Geom:new{ w = icon_size, h = bar_h }, background = Blitbuffer.COLOR_BLACK,
            }
            mark.overlap_offset = { math.floor((tab_w - icon_size) / 2), nav_h - Screen:scaleBySize(4) - bar_h }
            cell[#cell + 1] = mark
        end
        row[#row + 1] = cell
    end
    row.overlap_offset = { 0, nav_top }

    local stack = OverlapGroup:new{ dimen = Geom:new{ w = W, h = H } }
    -- A solid white backing under the whole bar, so nothing of the list or grid behind it shows through
    -- the icons, in any orientation.
    local back = LineWidget:new{
        dimen = Geom:new{ w = W, h = nav_h },
        background = Blitbuffer.COLOR_WHITE,
    }
    back.overlap_offset = { 0, nav_top }
    stack[#stack + 1] = back
    -- A thin white line just above the bar, so a book cut by the edge of the
    -- shelf does not run into them.
    local sep_h = Screen:scaleBySize(3)
    local sep = LineWidget:new{
        dimen = Geom:new{ w = W, h = sep_h },
        background = Blitbuffer.COLOR_WHITE,
    }
    sep.overlap_offset = { 0, nav_top - sep_h }
    stack[#stack + 1] = sep
    stack[#stack + 1] = row
    return stack
end

return LuminaNav
