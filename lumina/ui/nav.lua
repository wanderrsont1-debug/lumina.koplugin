-- lumina/ui/nav.lua — Lumina
-- Bottom navigation bar shared by the Lumina screens: Home and Library.
-- Settings is not here; it opens from the menu of the three dots (more_menu.lua).
-- Settings > Bars and fonts > Bottom bar has four looks for it ("nav_look"), all of the same height:
--   named   the selected tab is a black button with its icon and its name, like the tabs of the Library and of Home's
--           shelf; the other one is only its icon. A thin line over the bar tells it from the books
--   icons   a short bar under its icon marks the selected tab
--   names   the name of each tab under its icon, in bold for the selected one
--   pill    the tabs together in the middle, inside an outline; the selected one is black
-- It can also be turned off ("nav_show"): the tabs go to the status bar (see statusIcons in widgets.lua).
-- Between the two tabs there is room for the page of Home's shelf (see middleSpot and `opts.middle`).
-- With the look "named" the black button of Home can be the shelf's own: it says which tab of the shelf is open and opens the
-- card with the others (see `opts.own`, buttonSpot, and tabs_card.lua).
--
--   LuminaNav.button{ icon, text, w, most, up }   the black button, with the icon and the name in white. icon: a black one, U(20)
--                                                 wide; w: how wide it is, or nil for as much as its name needs, up to `most`;
--                                                 up: with an arrow at the end, for what it opens
--   LuminaNav.buttonSpot()                        the middle of the one of Home (x), its top (y) and its height (h)
-- The selected tab uses the filled version of its icon (home-filled.svg,
-- my-books-filled.svg).

local _ = require("lumina.i18n")
local Blitbuffer      = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device          = require("device")
local FrameContainer  = require("ui/widget/container/framecontainer")
local Geom            = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan  = require("ui/widget/horizontalspan")
local LineWidget      = require("ui/widget/linewidget")
local OverlapGroup    = require("ui/widget/overlapgroup")
local TextWidget      = require("ui/widget/textwidget")
local VerticalGroup   = require("ui/widget/verticalgroup")
local VerticalSpan    = require("ui/widget/verticalspan")
local lfs             = require("libs/libkoreader-lfs")
local LuminaMeta      = require("lumina.meta")
local LuminaMetrics   = require("lumina.ui.metrics")
local LuminaPrefs     = require("lumina.data.prefs")
local LuminaRouter    = require("lumina.ui.router")
local LuminaTaps      = require("lumina.ui.taps")
local LuminaWidgets   = require("lumina.ui.widgets")
local Smooth          = require("lumina.ui.smooth")

local Screen = Device.screen
local BLACK, WHITE = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE

local LuminaNav = {}

local function U(n) return Screen:scaleBySize(n) end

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

-- The icon of the tab `id`, for the status bar.
function LuminaNav.icon(id, selected, size)
    for _i, tab in ipairs(TABS) do
        if tab.id == id then return tabIcon(tab, selected, size) end
    end
end

local function shown() return LuminaPrefs.get("nav_show") ~= false end

-- (turned off, a little white is left under the last row)
function LuminaNav.height()
    return U(shown() and 50 or 8)
end

-- Is there a line over the bar? (a list that ends right over it leaves its own out)
function LuminaNav.hasLine() return shown() and LuminaPrefs.choice("nav_look") == "named" end

local PILL_TOP, PILL_H = 1, 43     -- the pill, from the top of the bar

-- Where the page of Home's shelf goes, between the two tabs; nil without the bar.
function LuminaNav.middleSpot()
    if not shown() then return nil end
    local W, H, nav_h = Screen:getWidth(), Screen:getHeight(), LuminaNav.height()
    local y, h = U(3), nav_h - U(3)
    if LuminaPrefs.choice("nav_look") == "pill" then y, h = U(PILL_TOP), U(PILL_H) end
    return Geom:new{ x = math.floor(W / 2) - U(80), y = H - nav_h + y, w = U(160), h = h }
end

-- ── The black button ──
local BUTTON_TOP, BUTTON_H = 8, 37     -- from the top of the bar

function LuminaNav.buttonSpot()
    local y = Screen:getHeight() - LuminaNav.height() + U(BUTTON_TOP)
    return { x = math.floor(Screen:getWidth() / #TABS / 2), y = y, h = U(BUTTON_H) }
end

function LuminaNav.button(o)
    local h, side, gap = U(BUTTON_H), U(14), U(7)
    local arrow = o.up and LuminaWidgets.customIcon("chevron-up", U(16), "chevron.up")
    local inside = HorizontalGroup:new{
        align = "center",
        LuminaWidgets.inverted(o.icon),
        HorizontalSpan:new{ width = gap },
        LuminaWidgets.fitText(o.text, o.up and { 15, 14, 13 } or { 15 }, (o.w or o.most) - 2 * side - U(20) - gap - (arrow and U(4) + U(16) or 0),
            { bold = true, fgcolor = WHITE, bgcolor = BLACK }),
    }
    if arrow then
        inside[#inside + 1] = HorizontalSpan:new{ width = U(4) }
        inside[#inside + 1] = LuminaWidgets.inverted(arrow)
    end
    local w = o.w or math.max(U(120), inside:getSize().w + 2 * side)
    return OverlapGroup:new{
        dimen = Geom:new{ w = w, h = h },
        Smooth.picture(w, h, function(ink) ink:rect(0, 0, w, h, 0x00, h / 2) end, 0xFF),
        CenterContainer:new{ dimen = Geom:new{ w = w, h = h }, inside },
    }
end

-- ── The four looks: a widget W wide and as tall as the bar ──

local LOOKS = {}

-- (`own`: the button is drawn by the shelf. No line over the bar then: the books end right over it)
function LOOKS.named(W, active, _middle, own)
    local nav_h, tab_w, h = LuminaNav.height(), math.floor(W / #TABS), U(BUTTON_H)
    local row = HorizontalGroup:new{}
    for i, tab in ipairs(TABS) do
        local content
        if tab.id == active then
            content = own and HorizontalSpan:new{ width = 0 }
                or LuminaNav.button{ icon = tabIcon(tab, true, U(20)), text = tab.text, most = tab_w - U(5) }
        else
            content = tabIcon(tab, false, U(25))
        end
        row[i] = CenterContainer:new{ dimen = Geom:new{ w = tab_w, h = h }, content }
    end
    row.overlap_offset = { 0, U(BUTTON_TOP) }
    local bar = OverlapGroup:new{ dimen = Geom:new{ w = W, h = nav_h }, row }
    if not own then
        local margin = LuminaMetrics.statusBar().margin
        local rule = LineWidget:new{ dimen = Geom:new{ w = W - 2 * margin, h = math.max(1, U(1)) }, background = Blitbuffer.Color8(0xCC) }
        rule.overlap_offset = { margin, U(3) }
        table.insert(bar, 1, rule)
    end
    return bar
end

local function iconsOrNames(W, active, names)
    local nav_h, bar_h = LuminaNav.height(), U(3)
    local icon_size = U(names and 24 or 26)
    local tab_w = math.floor(W / #TABS)
    local row = HorizontalGroup:new{}
    for i, tab in ipairs(TABS) do
        local selected = tab.id == active
        local content = tabIcon(tab, selected, icon_size)
        if names then
            content = VerticalGroup:new{
                align = "center", content,
                TextWidget:new{
                    text = tab.text, face = LuminaWidgets.face(13), bold = selected, max_width = tab_w,
                    fgcolor = not selected and LuminaWidgets.subtitleColor() or nil,
                },
            }
        end
        local cell = OverlapGroup:new{
            dimen = Geom:new{ w = tab_w, h = nav_h },
            VerticalGroup:new{
                VerticalSpan:new{ width = names and 0 or bar_h },
                CenterContainer:new{ dimen = Geom:new{ w = tab_w, h = nav_h - bar_h }, content },
            },
        }
        if selected and not names then
            local mark = LineWidget:new{ dimen = Geom:new{ w = icon_size, h = bar_h }, background = BLACK }
            mark.overlap_offset = { math.floor((tab_w - icon_size) / 2), nav_h - U(4) - bar_h }
            cell[#cell + 1] = mark
        end
        row[i] = cell
    end
    return row
end

function LOOKS.icons(W, active) return iconsOrNames(W, active, false) end
function LOOKS.names(W, active) return iconsOrNames(W, active, true) end

-- (`middle`: with room for the page of the shelf between the two)
function LOOKS.pill(W, active, middle)
    local h, line, inset = U(PILL_H), U(2), U(4)
    local w = math.min(U(middle and 330 or 190), W - U(20))
    local cell_w, cell_h = U(78), h - 2 * (line + inset)
    local row = HorizontalGroup:new{ align = "center" }
    for i, tab in ipairs(TABS) do
        local selected = tab.id == active
        local icon = tabIcon(tab, selected, U(25))
        if i > 1 then row[#row + 1] = HorizontalSpan:new{ width = w - 2 * (line + inset) - #TABS * cell_w } end
        row[#row + 1] = FrameContainer:new{
            bordersize = 0, padding = 0, radius = math.floor(cell_h / 2), background = selected and BLACK or WHITE,
            CenterContainer:new{
                dimen = Geom:new{ w = cell_w, h = cell_h }, selected and LuminaWidgets.inverted(icon) or icon,
            },
        }
    end
    local pill = FrameContainer:new{
        bordersize = line, padding = 0, radius = math.floor(h / 2), background = WHITE, color = Blitbuffer.Color8(0x33),
        CenterContainer:new{ dimen = Geom:new{ w = w - 2 * line, h = h - 2 * line }, row },
    }
    return VerticalGroup:new{
        VerticalSpan:new{ width = U(PILL_TOP) },
        CenterContainer:new{ dimen = Geom:new{ w = W, h = h }, pill },
    }
end

-- Registers the tab tap zones on `screen` (sized W x H) and returns the nav
-- widget, pushed to the bottom edge. Use it inside an OverlapGroup.
-- `opts.middle(ges)` is asked first about every tap on the bar: true when it took it
-- (Home: the arrows that turn the page, between the two tabs).
-- `opts.own(ges)`: what a tap on the tab that is already open does, when its button is the shelf's own.
function LuminaNav.attach(screen, W, H, active, opts)
    local nav_h, on = LuminaNav.height(), shown()
    local tab_w = math.floor(W / #TABS)
    local nav_top = H - nav_h
    local middle, own = opts and opts.middle, opts and opts.own

    for i, tab in ipairs(TABS) do
        if on then
            LuminaTaps.add(screen, tab.event, (i - 1) * tab_w, nav_top, tab_w, nav_h, function(ges)
                if middle and middle(ges) then return end
                if own and tab.id == active then return own(ges) end
                LuminaRouter.show(tab.id, screen)
            end)
        else
            LuminaTaps.clear(screen, tab.event)
        end
    end

    local stack = OverlapGroup:new{ dimen = Geom:new{ w = W, h = H } }
    -- A solid white backing under the whole bar, so nothing of the list or grid behind it shows through
    -- the icons, in any orientation.
    local back = LineWidget:new{
        dimen = Geom:new{ w = W, h = nav_h },
        background = WHITE,
    }
    back.overlap_offset = { 0, nav_top }
    stack[#stack + 1] = back
    -- A thin white line just above the bar, so a book cut by the edge of the
    -- shelf does not run into them.
    local sep_h = U(3)
    local sep = LineWidget:new{
        dimen = Geom:new{ w = W, h = sep_h },
        background = WHITE,
    }
    sep.overlap_offset = { 0, nav_top - sep_h }
    stack[#stack + 1] = sep
    if on then
        local bar = LOOKS[LuminaPrefs.choice("nav_look")](W, active, middle ~= nil, own ~= nil)
        bar.overlap_offset = { 0, nav_top }
        stack[#stack + 1] = bar
    end
    return stack
end

return LuminaNav
