-- lumina/ui/tabs_card.lua — Lumina
-- The tabs of Home, when they are not in a row over its shelf (Settings > Home > Show the tabs): a small card (small_card.lua)
-- over the black button of the bottom bar, which says which one is open. Under the tabs, what was at the end of their row.
--
--   +---------------------------------+
--   |  Home            (Recent)       |      the open one is in white on black, as in the row
--   |  Library          Series        |
--   |  Authors          Collections   |
--   |  -----------------------------  |
--   |  Sort & Filter    More options  |
--   +---------------------------------+
--   (<) ( Recent ^ )
--
--   TabsCard:open{ anchor, tabs = { { text, icon, on, run }, ... }, rows = { { text, icon, dot, run }, ... } }
--                               what is tapped runs once the card is closed. dot: see below
--   TabsCard.icon(tab)          the icon of a tab of Home, by its id (data/chips.lua): the one its groups have everywhere else
--   TabsCard.dotted(icon, side, whole)  that icon, `side` wide, with a dot in its corner: a filter is on. whole: the size of the
--                               widget covers the dot too, which LuminaWidgets.inverted needs
--   TabsCard.round(name, side)  the round button beside the black one: an icon inside a circle
--
-- What is drawn here is black on white: the card opens in the panel's quickest mode (see small_card.lua).

local Blitbuffer      = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device          = require("device")
local FrameContainer  = require("ui/widget/container/framecontainer")
local Geom            = require("ui/geometry")
local OverlapGroup    = require("ui/widget/overlapgroup")
local TextWidget      = require("ui/widget/textwidget")
local VerticalSpan    = require("ui/widget/verticalspan")
local LuminaWidgets   = require("lumina.ui.widgets")
local GroupCard       = require("lumina.ui.group_card")
local OptionSheet     = require("lumina.ui.option_sheet")
local SmallCard       = require("lumina.ui.small_card")
local Smooth          = require("lumina.ui.smooth")

local Screen = Device.screen
local BLACK, WHITE = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE
local ceil, floor, max, min = math.ceil, math.floor, math.max, math.min
local function U(n) return Screen:scaleBySize(n) end

local TabsCard = SmallCard:extend{ name = "lumina_tabs_card", tabs = nil, rows = nil }

-- ── Its pieces, also for the button ──

local ICONS = { folders = "folder", recents = "history", home = "my-books", favorites = "like", tbr = "book-plus", actions = "zap" }

function TabsCard.icon(tab)
    if ICONS[tab] then return ICONS[tab] end
    if tab:sub(1, 7) == "folder:" then return "folder-open" end
    return GroupCard.icon(tab)
end

function TabsCard.dotted(icon, side, whole)
    local dot = FrameContainer:new{
        bordersize = U(2), color = WHITE, background = BLACK, margin = 0, padding = U(4), radius = U(6),
        VerticalSpan:new{ width = 0 },
    }
    local out = whole and U(4) or 0
    dot.overlap_offset = { side - U(8), out - U(4) }
    icon.overlap_offset = { 0, out }
    local w = whole and max(side, side - U(8) + dot:getSize().w) or side
    return OverlapGroup:new{ dimen = Geom:new{ w = w, h = side + 2 * out }, icon, dot }
end

function TabsCard.round(name, side)
    local line = U(2)
    return OverlapGroup:new{
        dimen = Geom:new{ w = side, h = side },
        Smooth.picture(side, side, function(ink)
            ink:rect(0, 0, side, side, 0x00, side / 2)
            ink:rect(line, line, side - 2 * line, side - 2 * line, 0xFF, side / 2 - line)
        end, 0xFF),
        CenterContainer:new{ dimen = Geom:new{ w = side, h = side }, OptionSheet.iconWidget(name, U(20), BLACK) },
    }
end

-- ── The card ──

local PAD, GAP, ACROSS = 9, 4, 2       -- dp, dp, columns
local TALL, LOW, LINE = 42, 30, 11     -- dp: a row, the least it can be, and the line with its air
local ICON, SIDE, BESIDE = 20, 13, 10  -- dp: an icon, what is before it, and from it to its name

function TabsCard:measure()
    self.lines_of = { ceil(#self.tabs / ACROSS), ceil(#self.rows / ACROSS) }
    local n = self.lines_of[1] + self.lines_of[2]
    -- (over the button: with many tabs on a low screen the rows are lower)
    local fixed = 2 * self.border + 2 * U(PAD) + (n - 2) * U(GAP) + U(LINE)
    local room = self.anchor.y - U(4) - U(8) - fixed
    self.row_h = max(U(LOW), min(U(TALL), floor(room / n)))
    return min(Screen:getWidth() - 2 * U(8), U(352)), fixed + n * self.row_h
end

-- The room of a name in something `w` wide, and the size of the letters: the same for all of `list`, as large as they all fit in.
local SIZES = { 16, 15, 14, 13 }
local function nameRoom(w) return w - U(SIDE) - U(ICON) - U(BESIDE) - U(10) end

local function sizesFor(list, w)
    local first = 1
    for _i, o in ipairs(list) do
        while first < #SIZES do
            local t = TextWidget:new{ text = o.text, face = LuminaWidgets.face(SIZES[first]), bold = o.on }
            local fits = t:getSize().w <= nameRoom(w)
            t:free()
            if fits then break end
            first = first + 1
        end
    end
    return { unpack(SIZES, first) }
end

-- One of the things to tap: its icon and its name, in white when it is the open one.
function TabsCard:entry(x, y, w, o, sizes)
    local h = self.row_h
    self:spot(x, y, w, h, o.text, function()
        self:onClose()
        o.run()
    end)
    if o.on then
        self:put(Smooth.picture(w, h, function(ink) ink:rect(0, 0, w, h, 0x00, h / 2) end, 0xFF), x, y)
    end
    local icon = OptionSheet.iconWidget(o.icon, U(ICON), BLACK)
    if o.dot then icon = TabsCard.dotted(icon, U(ICON)) end
    self:put(o.on and LuminaWidgets.inverted(icon) or icon, x + U(SIDE), y + floor((h - U(ICON)) / 2))
    local left = U(SIDE) + U(ICON) + U(BESIDE)
    local name = LuminaWidgets.fitText(o.text, sizes, nameRoom(w),
        { bold = o.on, fgcolor = o.on and WHITE or BLACK, bgcolor = o.on and BLACK or nil })
    self:put(name, x + left, y + floor((h - name:getSize().h) / 2))
end

function TabsCard:build()
    local pad, gap, step = U(PAD), U(GAP), self.row_h + U(GAP)
    local w = floor((self.box.w - 2 * self.border - 2 * pad - (ACROSS - 1) * gap) / ACROSS)
    local function put(list, top)
        local sizes = sizesFor(list, w)
        for i, o in ipairs(list) do
            self:entry(pad + (i - 1) % ACROSS * (w + gap), top + floor((i - 1) / ACROSS) * step, w, o, sizes)
        end
    end
    put(self.tabs, pad)
    local under = pad + self.lines_of[1] * step - gap
    self:line(under + floor(U(LINE) / 2))
    put(self.rows, under + U(LINE))
end

return TabsCard
