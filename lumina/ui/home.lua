local Blitbuffer      = require("ffi/blitbuffer")
local Device          = require("device")
local FrameContainer  = require("ui/widget/container/framecontainer")
local Geom            = require("ui/geometry")
local GestureRange    = require("ui/gesturerange")
local InputContainer  = require("ui/widget/container/inputcontainer")
local OverlapGroup    = require("ui/widget/overlapgroup")
local TextWidget      = require("ui/widget/textwidget")
local UIManager       = require("ui/uimanager")
local VerticalGroup   = require("ui/widget/verticalgroup")
local VerticalSpan    = require("ui/widget/verticalspan")
local Widget          = require("ui/widget/widget")
local DocSettings     = require("docsettings")
local ReadHistory     = require("readhistory")
local lfs             = require("libs/libkoreader-lfs")
local CurrentBook     = require("lumina.data.current_book")
local LuminaLibrary   = require("lumina.data.library")
local LuminaCovers    = require("lumina.data.covers")
local LuminaHomeData  = require("lumina.data.home")
local LuminaFonts     = require("lumina.data.fonts")
local LuminaPrefs     = require("lumina.data.prefs")
local Rounded        = require("lumina.ui.rounded")
local Chips          = require("lumina.data.chips")
local CustomActions  = require("lumina.data.custom_actions")
local Queue          = require("lumina.data.queue")
local LuminaNav       = require("lumina.ui.nav")
local LuminaMetrics   = require("lumina.ui.metrics")
local LuminaReader    = require("lumina.ui.reader")
local LuminaTaps      = require("lumina.ui.taps")
local LuminaWidgets   = require("lumina.ui.widgets")
local LibraryShelf    = require("lumina.ui.library_shelf")
local HomeSlots       = require("lumina.ui.home_slots")
local Fresh           = require("lumina.ui.home_fresh")
local _               = require("lumina.i18n")
local logger          = require("logger")

local Screen = Device.screen
local COVER_RATIO = 1.5
local TOP_ACROSS  = 4.5   -- the top of Home is as tall as a cover this many of which fill the row

local LuminaHome = InputContainer:extend{
    covers_fullscreen = true,
    dithered = true,
    name = "lumina_home",
    lumina_tab = "home",
}
LuminaWidgets.addScreenEvents(LuminaHome)

-- The grey block behind the top of Home, whatever it shows. Its child is painted on
-- it and cut at its rounded corners.
local PANEL_COLOR = Blitbuffer.COLOR_GRAY_E or Blitbuffer.COLOR_LIGHT_GRAY
-- (dark: with its greys turned around, white letters on black)
local Panel = Widget:extend{ width = 0, height = 0, child = nil, dark = false }

function Panel:getSize() return Geom:new{ w = self.width, h = self.height } end

-- The page of the shelf, over the bottom bar: it draws the one the shelf has now, so
-- turning the page needs no new bar.
local PagerSpot = Widget:extend{ shelf = nil }

function PagerSpot:getSize() return Geom:new{ w = 0, h = 0 } end

function PagerSpot:paintTo(bb, x, y)
    local pager, spot = self.shelf.pager, self.shelf.pager_spot
    if pager then pager:paintTo(bb, x + spot.x, y + spot.y) end
    self.shelf:paintButton(bb, x, y)
end

function Panel:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self.width, h = self.height }
    local r = Screen:scaleBySize(16)
    local snap = Rounded.snapCorners(bb, x, y, self.width, self.height, r)
    bb:paintRect(x, y, self.width, self.height, PANEL_COLOR)
    self.child:paintTo(bb, x, y)
    if self.dark then bb:invertRect(x, y, self.width, self.height) end
    Rounded.finish(bb, x, y, self.width, self.height, r, 0, snap)
end

function Panel:free()
    if self.child and self.child.free then self.child:free() end
end

-- The views of the top of Home that are drawn from the day and the statistics, by their id: each
-- module has build{ w, h, clear, ... } and signature(), a text that changes when the card is not
-- up to date any more.
local TOP_CARDS = {
    goal = "lumina.ui.home_goal", week = "lumina.ui.home_week",
    calendar = "lumina.ui.home_calendar", quote = "lumina.ui.home_quote",
    finish = "lumina.ui.home_finish", year = "lumina.ui.home_year",
    series = "lumina.ui.home_series", month = "lumina.ui.home_month", streak = "lumina.ui.home_streak",
    actions = "lumina.ui.home_actions",
}

-- The highlight of the day, or nil when there is none to show.
local function dailyHighlight()
    local ok, res = pcall(function() return require("lumina.data.daily_highlight").pick() end)
    if not ok then logger.warn("Lumina: the highlight of the day failed:", tostring(res)) end
    return ok and res or nil
end

function LuminaHome:activeTopModes()
    local enabled = LuminaPrefs.homeTopEnabled()
    local current = self.data and self.data.reading and self.data.reading[1]
    local modes = {}
    for _i, id in ipairs(enabled) do
        local has = true
        if id == "current" or id == "finish" then
            has = current and current.file
        elseif id == "series" then
            has = self:seriesPick()
        elseif id == "quote" then
            has = dailyHighlight()
        elseif id == "actions" then
            has = LuminaPrefs.topLayout() ~= "strip"      -- (its buttons need the height of a card)
        end
        if has then
            modes[#modes + 1] = id
        end
    end
    if #modes == 0 then modes[1] = "goal" end   -- no book opened yet: the one that needs none
    return modes
end

-- What the card of the series shows (see home_series.lua), or nil: worked out once, for it reads the whole library, and again
-- when a book or what the card shows changes.
function LuminaHome:seriesPick()
    if self.series_pick == nil then
        local ok, pick = pcall(function()
            return require(TOP_CARDS.series).pick(require("lumina.data.home_picks").open())
        end)
        if not ok then logger.warn("Lumina: the series of Home failed:", tostring(pick)) end
        self.series_pick = ok and pick or false
    end
    return self.series_pick or nil
end

-- The book of that card under `pos`, and where its cover is (nil when it is the one of the whole card).
function LuminaHome:seriesBook(pos)
    local pick = self:seriesPick()
    for _i, spot in ipairs(pick and self.series_spots or {}) do
        if pos and pos:intersectWith(spot.rect) then return spot.file, spot.rect end
    end
    return pick and pick.file or nil
end

-- The same for the card of the current book: one of the two opened before it, with its place, or the book itself.
function LuminaHome:currentCardBook(pos)
    for _i, spot in ipairs(self.card_hits and self.card_hits.others or {}) do
        if pos and pos:intersectWith(spot.rect) then return spot.file, spot.rect end
    end
    return self.card_file
end

-- What the top of Home is: "none" (turned off), a Format with more than one view at a time ("pair", "lead", "trio", "quad",
-- "strip": see home_slots.lua) or, with one, the shape of the Current book card: "cover", "compact" or "showcase". The others
-- are then as tall as that one, so the shelves do not move from one view to the next.
local function topShape()
    if LuminaPrefs.get("home_top_show") == false then return "none" end
    local layout = LuminaPrefs.topLayout()
    if layout ~= "one" then return layout end
    for _i, id in ipairs(LuminaPrefs.homeTopEnabled()) do
        if id == "current" then return LuminaPrefs.choice("current_layout") end
    end
    return "cover"
end

-- The views, as they are shown together: { { "current" }, { "goal" } }, or with a pair
-- { { "current", "goal" }, { "clock" } }.
function LuminaHome:topPages()
    if topShape() == "none" then return {} end
    return HomeSlots.pages(self:activeTopModes(), LuminaPrefs.topLayout())
end

function LuminaHome:setTopIndex(idx)
    local pages = self:topPages()
    if #pages <= 1 then return false end
    idx = math.max(1, math.min(#pages, idx))
    if idx == (self.top_index or 1) then return false end
    self.top_index, self.recent_file = idx, nil
    self:build()
    UIManager:setDirty(self, "ui")
    return true
end

function LuminaHome:init()
    local W, H = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = W, h = H }
    self.top_index = 1
    if Device:isTouchDevice() then
        self.ges_events = self.ges_events or {}
        self.ges_events.SwipeTop = {
            GestureRange:new{ ges = "swipe", range = self.dimen }
        }
        self.ges_events.SwipeShelf = {
            GestureRange:new{ ges = "swipe", range = self.dimen }
        }
    end
    if Device:hasKeys() then
        self.key_events = { Back = { { Device.input.group.Back } } }
    end
    self:loadData()
    self:build()
end

function LuminaHome:readStamp()
    local h = ReadHistory.hist and ReadHistory.hist[1]
    if not h or not h.file then return "none" end
    local side
    local ok, path = pcall(function() return DocSettings:findSidecarFile(h.file) end)
    if ok and path then
        side = lfs.attributes(path, "modification")
    else
        side = LuminaLibrary.sidecarStamp(h.file)
    end
    return tostring(h.file) .. "|" .. tostring(h.time) .. "|" .. tostring(side)
end

-- Title of each library book by file, for the current book card.
-- Looked up when a caption is drawn (from the cover browser's data, or the
-- file name), not built for the whole library at every refresh.
local function bookTitles()
    return setmetatable({}, { __index = function(t, file)
        local ok, title = pcall(LuminaLibrary.getTitle, file)
        if ok and type(title) == "string" and title ~= "" then
            rawset(t, file, title)
            return title
        end
        return nil
    end })
end

function LuminaHome:loadData()
    self.series_pick = nil
    self.data = LuminaHomeData.getHomeData()
    self.read_stamp = self:readStamp()
    self.titles = bookTitles()
    
    -- The whole library, newest file first.
    self.all_books = {}
    local ok, books = pcall(LuminaLibrary.scan)
    if ok and type(books) == "table" then
        for _i, b in ipairs(books) do
            if b.file then self.all_books[#self.all_books + 1] = b.file end
        end
    end

    LuminaCovers.ensure(self.all_books)
end

-- The screen was rotated or resized: build it again at the new size. The
-- shelf keeps its chip, view and page (build reads them from the old shelf).
function LuminaHome:relayout()
    self.dimen.w, self.dimen.h = Screen:getWidth(), Screen:getHeight()
    self:build()
end

-- (the thick outline has another grey in night mode)
local function coversSignature()
    local look = LuminaPrefs.coversSignature()
    return LuminaPrefs.outlineLook() == "thick" and look .. tostring(Screen.night_mode) or look
end

function LuminaHome:paintTo(bb, x, y)
    -- Rotated (or resized) since it was built: lay it out again first.
    if LuminaMetrics.sizeChanged(self) then self:relayout() end
    if self.read_stamp and self:readStamp() ~= self.read_stamp then
        self:loadData()
        self:build()
    end
    -- The outline, the corners or the shadow of the covers were changed in Settings.
    if self.covers_sig ~= nil and coversSignature() ~= self.covers_sig then
        self:build()
    end
    -- The shelf chips were changed in Settings > Home > Tabs.
    if self.chips_sig ~= nil and Chips.signature() ~= self.chips_sig then
        self:build()
    end
    -- The actions were changed in Settings > Actions (their names, their icons).
    if self.actions_sig ~= nil and CustomActions.signature() ~= self.actions_sig then
        self:build()
    end
    -- A font was changed in Settings > Bars and fonts > Fonts.
    if self.font_sig ~= nil and LuminaFonts.signature() ~= self.font_sig then
        self:build()
    end
    -- Settings > Home > Top of Home: ordered toggles (first enabled is the default).
    if self.top_sig ~= nil and LuminaPrefs.homeTopSignature() ~= self.top_sig then
        self.top_index, self.series_pick = 1, nil
        self:build()
    end
    -- Settings > Bars and fonts > Status bar and Bottom bar.
    if self.bars_sig ~= nil and LuminaPrefs.barsSignature() ~= self.bars_sig then
        self:build()
    end
    -- Settings > Grid view, List view, Covers and groups: the covers, their progress, the cards of the groups.
    if self.shelf_sig ~= nil and LuminaPrefs.shelfSignature() ~= self.shelf_sig then
        self:build()
    end
    -- The queue was changed (hold a book, here or in the Library).
    if self.queue_rev ~= nil and Queue.revision() ~= self.queue_rev then
        self:build()
    end
    -- Settings > Home > Covers per page.
    if self.grid_sig ~= nil and tostring(LuminaPrefs.homeGrid(LuminaMetrics.isLandscape())) ~= self.grid_sig then
        self:build()
    end
    -- The Clock card: the font, its line from a book or the 24 hours changed in Settings, the minute turned while Home was
    -- covered (a book, a menu), or the tick was lost: catch up.
    if self.clock_holder then
        if self.clock_sig ~= self:clockSig() then
            self:build()
        elseif self.clock_minute ~= math.floor(os.time() / 60) then
            self:refreshClockCard()
        end
        if self.clock_holder and not self.clock_tick then self:scheduleClock() end
    end
    -- The other cards (TOP_CARDS): the day turned while Home was covered or asleep, a goal was changed in
    -- the Goals screen, the statistics changed since it was drawn...: draw it again.
    for mode, drawn in pairs(self.top_cards) do
        local ok_sig, sig = pcall(require(TOP_CARDS[mode]).signature)
        if ok_sig and drawn and sig ~= drawn then
            self:build()   -- (it starts a new list: this one is done with)
            break
        end
    end
    -- The time in the status bar: whatever makes Home repaint (a swipe, a tap, coming
    -- back from a book) also brings it up to date. Nothing is refreshed for it alone.
    self:refreshStatusClock()
    InputContainer.paintTo(self, bb, x, y)
end

function LuminaHome:onLuminaReturn()
    -- the status of a book may have changed (the books of the year of the Daily goal card)
    pcall(function() require("lumina.ui.home_goal").invalidate() end)
    LibraryShelf.invalidateMeta()  -- the book info may have been edited
    self:loadData()
    self:refreshCovers()
end

-- Also when books were read at last (LuminaCoversUpdated): their titles and series came with the covers.
function LuminaHome:refreshCovers()
    self.titles, self.series_pick = bookTitles(), nil
    if self.data and not self.data.next_book then LuminaHomeData.addNextInSeries(self.data) end
    LibraryShelf.forgetMisses()
    self:build()
    UIManager:setDirty(self, "ui")
end

-- Where the bands of Home are, from the top of the screen down, with the shelf showing `grid`
-- (Settings > Home > Covers per page; nil: the automatic one).
-- `marks`: the marks of the views go under the cards, in the middle.
local function geometry(grid, marks)
    local shape = topShape()
    local W, H = Screen:getWidth(), Screen:getHeight()
    local bar       = LuminaMetrics.statusBar()
    local gap       = Screen:scaleBySize(16)
    local content_w = W - 2 * bar.margin

    -- On a short screen the grid shrinks instead (see fitScale in
    -- library_shelf.lua).
    local margin_top    = bar.top                  -- screen edge to the status bar
    local status_h      = bar.h
    local status_gap    = Screen:scaleBySize(8)    -- status bar to the top card
    local shelf_gap     = Screen:scaleBySize(10)   -- top card to the shelf
    -- What the height of the top is counted with: a cover, a space and a line of text.
    local tight_gap     = Screen:scaleBySize(4)
    local line_h        = TextWidget:new{ text = "Ag", face = LuminaWidgets.face(16) }:getSize().h
    local caption_h     = line_h + Screen:scaleBySize(2)
    local nav_h         = LuminaNav.height()

    -- The top is lower than a row of the shelf, so it takes less height.
    -- On a short screen (landscape) it takes at most ~33% of the height under
    -- the status bar so both the Current book card and the shelves fit cleanly.
    local room_h = H - nav_h - (margin_top + status_h + status_gap) - Screen:scaleBySize(8)
    local top_w = math.floor((content_w - 3 * gap) / TOP_ACROSS)
    local max_top_h = math.floor(room_h * 0.33) - tight_gap - caption_h
    top_w = math.min(top_w, math.floor(max_top_h / COVER_RATIO))
    top_w = math.max(top_w, Screen:scaleBySize(60))
    local top_h = math.floor(top_w * COVER_RATIO)

    -- All Top of Home modes share this exact height, so the shelves below never
    -- move when switching modes. It is at least this, and grows with what the shelf
    -- leaves once its covers are as wide as their columns let them be (up to a point:
    -- a block that takes half the screen would hide what is under it).
    local read_h       = top_h + tight_gap + caption_h
    do
        local both = H - nav_h - (margin_top + status_h + status_gap) - shelf_gap - Screen:scaleBySize(6)
        local shelf_need = LibraryShelf.heightFor(content_w, grid)
        local least = read_h + Screen:scaleBySize(LuminaMetrics.isLandscape() and 0 or 14)
        read_h = math.max(least, math.min(both - shelf_need, math.floor(read_h * 1.25)))
        -- The other shapes of the top (see topShape).
        if shape == "none" then
            read_h, shelf_gap = 0, 0
        elseif shape == "strip" then
            read_h = Screen:scaleBySize(62)
        elseif shape == "compact" then
            local tallest = LuminaMetrics.isLandscape() and 104 or 140
            read_h = math.min(read_h, math.max(Screen:scaleBySize(104), math.min(both - shelf_need, Screen:scaleBySize(tallest))))
        elseif shape == "showcase" then
            -- All that one row of covers leaves. Where that is not enough for a big cover (the screen held
            -- sideways) the card is the usual one.
            local tall = math.min(both - LibraryShelf.heightFor(content_w, grid, 1), Screen:scaleBySize(400))
            if LuminaMetrics.isLandscape() or tall < Screen:scaleBySize(300) then
                shape = "cover"
            else
                read_h = tall
            end
        end
    end

    -- (their height is taken from the cards, so the shelves are where they are without them)
    if marks and read_h > 0 then
        local room = Screen:scaleBySize(LuminaMetrics.isLandscape() and 7 or 12)
        read_h, shelf_gap = read_h - room, shelf_gap + room
    end

    local y_read  = margin_top + status_h + status_gap
    local y_lib   = y_read + read_h + shelf_gap
    return {
        margin_top = margin_top, status_h = status_h, status_gap = status_gap, shelf_gap = shelf_gap, nav_h = nav_h, read_h = read_h, content_w = content_w,
        shape = shape, y_read = y_read, y_lib = y_lib, shelf_h = H - nav_h - y_lib - Screen:scaleBySize(6),
    }
end

-- Were the marks of the views under the cards the last time Home was built?
local marks_under = false

-- How a page of covers comes out with that grid (see ui/grid_picker.lua).
function LuminaHome.measureGrid(grid)
    local G = geometry(grid, marks_under)
    return LibraryShelf.measureGrid(G.content_w, G.shelf_h, grid)
end

function LuminaHome:build()
    local W, H = Screen:getWidth(), Screen:getHeight()
    local data      = self.data
    -- Margins and status bar come from metrics.lua, the same as Library and
    -- Settings, so the status bar does not move between them.
    local bar       = LuminaMetrics.statusBar()
    local margin    = bar.margin
    local content_w = W - 2 * margin

    -- With the new drawings the marks of the views are under the cards; with the classic ones, on them.
    local pages = self:topPages()
    marks_under = #pages > 1 and Fresh.on()
    local G = geometry(LuminaPrefs.homeGrid(LuminaMetrics.isLandscape()), marks_under)
    local margin_top, status_h, nav_h, read_h = G.margin_top, G.status_h, G.nav_h, G.read_h
    local status_gap, shelf_gap = G.status_gap, G.shelf_gap
    local y_read, y_lib, shelf_h = G.y_read, G.y_lib, G.shelf_h

    -- All of them stand on a grey block of that height (see Panel). What is inside
    -- keeps clear of its edges by `pad`.
    local pad     = Screen:scaleBySize(13)

    -- The line at the top of the cards that have one, level with the marks of the modes.
    local hdr_h      = TextWidget:new{ text = "Ag", face = LuminaWidgets.face(18), bold = true }:getSize().h
        + Screen:scaleBySize(2)
    local hdr_top    = Screen:scaleBySize(8)

    local current = data.reading and data.reading[1]
    self.top_index = math.max(1, math.min(self.top_index or 1, #pages))
    local modes = pages[self.top_index] or {}
    -- The marks of the Top of Home modes (one per mode) sit inside the top of
    -- Home, at its top right corner; the status bar has nothing of them. With
    -- a single mode there are none and nothing is left free for them.
    self._lumina_top_dots = nil
    local pager, pager_w, pager_h
    if #pages > 1 then
        pager = LuminaWidgets.topPager(#pages, self.top_index, marks_under)
        local ps = pager:getSize()
        pager_w, pager_h = ps.w, ps.h
    end

    -- Keep the open tab, page and series / author across rebuilds.
    local prev_state = self.library_shelf and self.library_shelf:getState()

    self.library_shelf = LibraryShelf:new{
        x = margin, y = y_lib, width = content_w, height = shelf_h,
        -- where the page number goes: in the bottom bar, between its two tabs
        pager_spot = LuminaNav.middleSpot(),
        home = self,
        files = self.all_books,
        state = prev_state,
        onTapFile = function(file) LuminaReader.tapOpen(self, file) end,
        onTapDetails = function(file) self:openCardDetails(file) end,
        -- Holding a book opens its menu (View Details, View Annotations, Collection, Edit).
        onHoldFile = function(file, anchor, near) self:openBookMenu(file, anchor, near) end,
    }
    self.top_rect   = #modes > 0 and Geom:new{ x = margin, y = y_read, w = content_w, h = read_h } or nil
    self.shelf_rect = Geom:new{ x = margin, y = y_lib, w = content_w, h = shelf_h }

    self.covers_sig = coversSignature()
    self.chips_sig = Chips.signature()
    self.actions_sig = CustomActions.signature()
    self.font_sig = LuminaFonts.signature()

    -- The top: what is on in Settings > Home > Top of Home (see activeTopModes).
    self.top_sig = LuminaPrefs.homeTopSignature()
    self.bars_sig = LuminaPrefs.barsSignature()
    self.shelf_sig = LuminaPrefs.shelfSignature()
    self.queue_rev = Queue.revision()
    self.grid_sig = tostring(LuminaPrefs.homeGrid(LuminaMetrics.isLandscape()))
    self.card_hits, self.card_file, self.series_spots, self.action_spots = nil, nil, nil, nil
    self.card_rect, self.card_again = nil, nil
    -- Whatever the clock card had (and its minute tick) goes: it is made again below if it is on.
    self:cancelClock()
    self.clock_holder, self.clock_args, self.clock_sig = nil, nil, nil
    self.top_cards = {}   -- filled again by buildTopCard
    -- (a short block, in landscape, has less space above and below)
    local pad_y = (read_h < Screen:scaleBySize(170)) and Screen:scaleBySize(8) or pad
    -- The pager is in the same place in every mode (so it does not move when
    -- the mode changes): level with the first line of the cards, at the top right
    -- corner of the block.
    local pager_y = pager and hdr_top + math.max(0, math.floor((hdr_h - pager_h) / 2)) or 0
    -- how far down the marks of the views come, inside a card
    local clear = pager and not marks_under and math.max(0, hdr_top + math.floor((hdr_h + pager_h) / 2) - pad_y) or 0

    -- One view on a grey block of its own, at `slot` (see home_slots.lua) of the top. `marks`: the pager is on it.
    local zones = {}      -- where each view is, for the taps: { mode, x, y, w, h } from the corner of the top
    local function block(mode, slot, shape, marks)
        local x, y, w, h = slot.x, slot.y, slot.w, slot.h
        local pad_y = slot.size == "small" and math.min(pad_y, Screen:scaleBySize(8)) or pad_y
        -- where the inside of the block starts, and its size (the clock keeps its own space above and below)
        local L = {
            x = margin + x + pad, w = w - 2 * pad, y = y_read + y + pad_y, h = h - 2 * pad_y, size = slot.size,
            clear = marks and clear or 0, pager_w = marks and not marks_under and pager_w or nil,
            -- (a card may draw up to them, see Card.sheet)
            edge = { x = pad, y = pad_y, w = w, h = h },
        }
        local card
        if mode == "clock" then
            L.y, L.h, L.pad, L.edge.y = y_read + y, h, pad_y, 0
            card = self:buildClockCard(L)
        elseif TOP_CARDS[mode] then
            card = self:buildTopCard(mode, L)
        else
            card = self:buildCurrentCard(current, L, shape)
        end
        card.overlap_offset = { pad, L.y - y_read - y }
        local inside = OverlapGroup:new{ dimen = Geom:new{ w = w, h = h }, card }
        if marks and not marks_under then
            pager.overlap_offset = { w - pad - pager_w, pager_y }
            inside[2] = pager
        end
        local panel = Panel:new{
            width = w, height = h, child = inside,
            dark = mode == "quote" and LuminaPrefs.choice("quote_look") == "black" and not Fresh.on(),
        }
        panel.overlap_offset = { x, y }
        return panel
    end

    local top_widget
    if G.shape == "strip" then
        local strip
        strip, zones = self:buildStrip(current, modes, { x = margin, y = y_read, w = content_w, h = read_h })
        top_widget = Panel:new{ width = content_w, height = read_h, child = strip }
    elseif #modes > 0 then
        -- (one alone in a Format with more has the whole width)
        local shape = #modes > 1 and "half" or LuminaPrefs.TOP_EACH[G.shape] and "cover" or G.shape
        top_widget = OverlapGroup:new{ dimen = Geom:new{ w = content_w, h = read_h } }
        for i, slot in ipairs(HomeSlots.of(#modes, G.shape, content_w, read_h, Screen:scaleBySize(10))) do
            local mode, x, y, w, h = modes[i], slot.x, slot.y, slot.w, slot.h
            zones[i] = { mode = mode, x = x, y = y, w = w, h = h }
            local function make() top_widget[i] = block(mode, slot, shape, pager ~= nil and i == #modes) end
            make()
            if mode == "current" then      -- (for a swipe over it, see turnBook)
                self.card_rect, self.card_again = Geom:new{ x = margin + x, y = y_read + y, w = w, h = h }, make
            end
        end
    end

    -- Under the cards: the space to the shelf, with the marks in it.
    local under_top = VerticalSpan:new{ width = shelf_gap }
    if marks_under then
        pager.overlap_offset = { math.floor((content_w - pager_w) / 2), math.floor((shelf_gap - pager_h) / 2) }
        under_top = OverlapGroup:new{ dimen = Geom:new{ w = content_w, h = shelf_gap }, pager }
    end

    local body = FrameContainer:new{
        width = W, bordersize = 0, padding = margin, padding_top = margin_top, padding_bottom = 0,
        VerticalGroup:new{
            align = "left",
            LuminaWidgets.sharedStatusBar(self),
            VerticalSpan:new{ width = status_gap },
            top_widget or VerticalSpan:new{ width = 0 },
            under_top,
            self.library_shelf,
        },
    }

    LuminaTaps.topMenu(self)

    -- The pager's touch area (top right corner of the top of Home): the left
    -- half goes to the previous mode, the right half to the next one. The
    -- zones of the top row run under it, so they ask pagerTap() first: which
    -- zone KOReader asks first is not something to count on.
    local reach = Screen:scaleBySize(18)
    local zx, zy, zw, zh, mid
    if marks_under then      -- (the space under the cards, and a little of them)
        reach = Screen:scaleBySize(36)
        zx, zw = margin + math.floor((content_w - pager_w) / 2) - reach, pager_w + 2 * reach
        zy = y_read + read_h - Screen:scaleBySize(12)
        zh = Screen:scaleBySize(12) + shelf_gap
        mid = zx + math.floor(zw / 2)
    elseif pager then
        zx = margin + content_w - pad - pager_w - reach
        zw = pager_w + 2 * reach
        zy = y_read + math.max(0, pager_y - Screen:scaleBySize(14))
        zh = pager_h + Screen:scaleBySize(28)
        mid = zx + math.floor(zw / 2)
    end
    local function inPager(ges)
        if not (pager and ges and ges.pos) then return false end
        local p = ges.pos
        return p.x >= zx and p.x < zx + zw and p.y >= zy and p.y < zy + zh
    end
    local function pagerTap(ges)
        if not inPager(ges) then return false end
        self:setTopIndex((self.top_index or 1) + (ges.pos.x < mid and -1 or 1))
        return true
    end

    if #modes > 0 then
        local function viewAt(ges)
            local z = HomeSlots.at(zones, ges.pos.x - margin, ges.pos.y - y_read)
            return z and z.mode, z
        end
        LuminaTaps.add(self, "LuminaTopRow", margin, y_read, content_w, read_h, function(ges)
            if not pagerTap(ges) then self:topTapped(viewAt(ges), ges.pos) end
        end)
        LuminaTaps.hold(self, "LuminaTopRowHold", margin, y_read, content_w, read_h, function(ges)
            if inPager(ges) then return end
            local mode, z = viewAt(ges)
            if mode == "actions" then return self:holdTopAction(ges.pos) end
            local file = mode == "quote" and self.top_highlight and self.top_highlight.file
                or mode == "finish" and current and current.file
            local cover
            if mode == "series" then file, cover = self:seriesBook(ges.pos) end
            if mode == "current" then file, cover = self:currentCardBook(ges.pos) end
            if not file then return end
            self:openBookMenu(file, cover or Geom:new{ x = margin + z.x, y = y_read + (z.y or 0), w = z.w, h = z.h or read_h }, ges.pos.x)
        end)
    else
        LuminaTaps.add(self, "LuminaTopRow", 0, 0, 0, 0, function() end)
        LuminaTaps.hold(self, "LuminaTopRowHold", 0, 0, 0, 0, function() end)
    end

    -- Its own zone too (registered last, so asked first when KOReader asks
    -- the newest first); at the first / last mode nothing happens.
    if pager then
        LuminaTaps.add(self, "LuminaTopPagerTap", zx, zy, zw, zh, function(ges)
            pagerTap(ges)
        end)
    else
        LuminaTaps.add(self, "LuminaTopPagerTap", 0, 0, 0, 0, function() end)
    end

    self[1] = FrameContainer:new{
        width = W, height = H, bordersize = 0, padding = 0,
        background = Blitbuffer.COLOR_WHITE,
        OverlapGroup:new{
            dimen = Geom:new{ w = W, h = H },
            body,
            LuminaNav.attach(self, W, H, "home", {
                middle = function(ges) return self.library_shelf:pagerTap(ges) end,
                own = self.library_shelf.tabs_away and function(ges) self.library_shelf:buttonTap(ges) end or nil,
            }),
            PagerSpot:new{ shelf = self.library_shelf },
        },
    }
end

-- The tab of Statistics that a card opens, when it is not the first one.
local RANGES = { calendar = "year", month = "month", streak = "all" }

local function spotAt(spots, pos)
    for _i, spot in ipairs(spots or {}) do
        if pos:intersectWith(spot.rect) then return spot end
    end
end

-- A tap at `pos` on one of the views of the top of Home.
function LuminaHome:topTapped(mode, pos)
    if mode == "current" then
        local h = self.card_hits
        if not (h and self.card_file) then return end
        local function on(rect) return rect ~= nil and pos:intersectWith(rect) end
        local before = spotAt(h.others, pos)
        if before then
            LuminaReader.tapOpen(self, before.file)
        elseif on(h.annot) then
            self:openCardDetails(self.card_file, "annotations")
        elseif on(h.edit) then
            self:openCardDetails(self.card_file, "edit")
        elseif on(h.read) then
            LuminaReader.tapOpen(self, self.card_next or self.card_file)
        elseif on(h.cover) then
            LuminaReader.tapOpen(self, self.card_file)
        elseif h.whole then
            LuminaReader.tapOpen(self, self.card_next or self.card_file)
        else
            self:openCardDetails(self.card_file)
        end
    elseif mode == "quote" then
        if self.top_highlight then self:openCardDetails(self.top_highlight.file, "annotations") end
    elseif mode == "finish" then
        local current = self.data.reading and self.data.reading[1]
        if current then self:openCardDetails(current.file) end
    elseif mode == "series" then
        local file = self:seriesBook(pos)
        if file then LuminaReader.tapOpen(self, file) end
    elseif mode == "actions" then
        self:tapTopAction(pos)
    elseif TOP_CARDS[mode] then
        -- the screen of the statistics it is taken from
        UIManager:nextTick(function()
            pcall(function()
                require("lumina.ui.general_stats").show{
                    goals = mode == "goal" or mode == "year" or nil,
                    range = RANGES[mode],
                }
            end)
        end)
    end
    -- (the clock has nothing to open)
end

-- ── The card of the actions (home_actions.lua) ──
local TOP_ACTIONS = "top"

-- An action was made, changed or switched: the card is drawn again, and the whole of Home when a name or an icon changed (the
-- status bar may have one of them).
function LuminaHome:topActionsChanged()
    local all = CustomActions.signature() ~= self.actions_sig
    self:build()
    UIManager:setDirty(self, "ui", not all and self.top_rect or nil)
end

-- Wi-Fi came or went by itself: a button that is black while it is on may have to change.
for _i, event in ipairs({ "onNetworkConnected", "onNetworkDisconnected" }) do
    local plain = LuminaHome[event]
    LuminaHome[event] = function(self)
        plain(self)
        for _j, spot in ipairs(self.action_spots or {}) do
            if spot.action and (CustomActions.state(spot.action) == true) ~= spot.on then
                local stack = UIManager._window_stack
                local top = stack and stack[#stack]
                if top and top.widget == self then return self:topActionsChanged() end
                self.actions_sig = ""      -- (covered: it is drawn again when it is seen, see paintTo)
                return
            end
        end
    end
end

function LuminaHome:tapTopAction(pos)
    local spot = spotAt(self.action_spots, pos)
    if not spot then return end
    local function changed() self:topActionsChanged() end
    if spot.action then
        CustomActions.tap(spot.action, TOP_ACTIONS, changed)
    else
        require("lumina.ui.action_flow").add(changed)
    end
end

function LuminaHome:holdTopAction(pos)
    local spot = spotAt(self.action_spots, pos)
    if not (spot and spot.action) then return end
    require("lumina.ui.action_flow").menu{
        screen = self, anchor = spot.rect, action = spot.action, surface = TOP_ACTIONS, named = spot.bare,
        on_change = function() self:topActionsChanged() end,
    }
end

function LuminaHome:openCardDetails(file, start_view)
    require("lumina.ui.book_details").show(file, self, function()
        if self.onLuminaReturn then self:onLuminaReturn() end
    end, nil, start_view)
end

-- Title shown under a cover: the book's title, or its file name without the
-- extension when none is known.
function LuminaHome:titleOf(item)
    if not item then return "" end
    local title = item.title or (self.titles and self.titles[item.file])
    if title and title ~= "" then return title end
    local name = tostring(item.file or ""):match("([^/]+)$") or ""
    return (name:gsub("%.[^%.]+$", ""))
end

-- What the current book card shows of `item`, the most recent book. Remembers the book, and the next
-- volume, for the taps.
function LuminaHome:currentBook(item)
    local pct, done, onhold = CurrentBook.state(item.file, item.percent)
    local ok, info = pcall(LuminaLibrary.getDocInfoCached, item.file)
    info = (ok and type(info) == "table") and info or {}
    local ok_m, meta = pcall(LibraryShelf.bookMeta, item.file)
    meta = (ok_m and type(meta) == "table") and meta or {}
    -- Minutes left in the chapter: same logic as menu_tab.lua
    local minutes, left_text
    pcall(function()
        local ChapterLeft = require("lumina.data.chapter_left")
        local ReaderUI = package.loaded["apps/reader/readerui"]
        local rui = ReaderUI and ReaderUI.instance
        if rui and rui.document and rui.document.file == item.file then
            local snap = ChapterLeft.snapshot(rui)
            if snap then
                if tonumber(snap.seconds) then
                    minutes = tonumber(snap.seconds) / 60
                end
                if not minutes and type(snap.text) == "string" and snap.text ~= "" then
                    left_text = snap.text
                end
            end
        end
        if not minutes and not left_text then
            local snap = info.chapter_left
            if type(snap) ~= "table" then return end
            local pages_count = tonumber(info.pages) or tonumber(item.pages)
            -- Only the time the reader measured and kept (the figure KOReader's statistics
            -- gave for those pages, the same one shown inside the book). With none, or when
            -- the book has moved since, nothing is guessed: the card says "Read now".
            minutes = ChapterLeft.minutes(snap, pct, pages_count, nil)
            if not minutes then left_text = ChapterLeft.text(snap, pct) end
        end
    end)
    -- The pages of "Page X of Y": the same count as Book details (the Metadata count or KOReader's
    -- stable pages, when the book has them); otherwise the layout's, as before.
    local card_pages = CurrentBook.pages(item.file, item.pages)
    -- the time left in the whole book, from how fast it has been read
    local seconds_left = CurrentBook.secondsLeft(item.file, pct, card_pages)
    -- finished, and its series goes on: the button opens the next volume
    local next_book = done and self.data and self.data.next_book or nil
    self.card_file, self.card_next = item.file, next_book and next_book.file or nil
    return {
        file = item.file, on_panel = true, buttons = LuminaPrefs.currentButtons(),
        title = (not meta.pending and meta.title) or self:titleOf(item),
        authors = meta.authors, series = meta.series, series_index = meta.series_index,
        pct = pct, done = done, onhold = onhold,
        pages = card_pages, minutes_left = minutes, left_text = left_text, seconds_left = seconds_left,
        next_title = next_book and self:titleOf(next_book) or nil,
    }
end

-- The books the card of the current book goes through with a swipe, the last opened first; only that one when it does not.
function LuminaHome:cardBooks()
    local reading = self.data and self.data.reading or {}
    local list = { reading[1] }
    if LuminaPrefs.recentLook() == "swipe" then
        for _i, b in ipairs(LuminaHomeData.others(reading) or {}) do list[#list + 1] = b.book end
    end
    return list
end

-- Which of them it shows: the one it was left at, and the first one again once another book was opened.
local function cardAt(self, list)
    local first = list[1] and list[1].file
    if self.recent_first ~= first then self.recent_first, self.recent_file = first, nil end
    for i, b in ipairs(list) do
        if b.file == self.recent_file then return i end
    end
    return 1
end

-- Another of those books on the card: only the card is drawn again. False when there is no other.
function LuminaHome:turnBook(step)
    local list = self:cardBooks()
    if not self.card_again or #list < 2 then return false end
    self.recent_file = list[require("lumina.ui.home_recent").turn(#list, cardAt(self, list), step)].file
    self.card_again()
    -- (with the shadow of a cover, which falls a little out of it)
    local r, more = self.card_rect, Screen:scaleBySize(6)
    UIManager:setDirty(self, "ui", Geom:new{ x = r.x, y = r.y, w = r.w, h = r.h + more })
    return true
end

-- The current book card for `item`: home_current.lua, or home_book.lua for the shapes other than "cover".
-- L.x, L.y, L.w and L.h say where it goes and how big it is.
-- Remembers the rects of its cover and pills for the taps.
function LuminaHome:buildCurrentCard(item, L, shape)
    local list = self:cardBooks()
    local at = cardAt(self, list)
    if #list > 1 then item = list[at] end
    local o = self:currentBook(item)
    for k, v in pairs(L) do o[k] = v end
    o.others = LuminaPrefs.recentLook() == "covers" and LuminaHomeData.others(self.data.reading) or nil
    local function build(what)
        if shape == "cover" then return require("lumina.ui.home_current").build(what) end
        return require("lumina.ui.home_book").build(shape, what)
    end
    local card
    if o.others and (shape == "cover" or shape == "compact") then
        card, self.card_hits = require("lumina.ui.home_recent").beside(o, build)
    else
        card, self.card_hits = build(o)
    end
    local cover = self.card_hits.cover
    if #list > 1 and cover then
        card = require("lumina.ui.home_recent").marked(card, #list, at, { x = cover.x - L.x, y = cover.y - L.y, w = cover.w, h = cover.h })
    end
    return card
end

-- The top of Home in one line (home_strip.lua). Returns it and its zones.
function LuminaHome:buildStrip(item, modes, L)
    local o = { w = L.w, h = L.h, modes = modes, now = os.time() }
    for _i, mode in ipairs(modes) do
        if mode == "current" then o.book = self:currentBook(item) end
        if mode == "series" then o.series = self:seriesPick() end
        if TOP_CARDS[mode] then self:rememberCard(mode) end
    end
    o.highlight, o.file = self.top_highlight, item and item.file
    local strip, zones, clock = require("lumina.ui.home_strip").build(o)
    self.card_hits = { whole = true }
    if clock then
        self:keepClock(clock.holder, { x = L.x + clock.x, y = L.y, w = clock.w, h = L.h, line = true }, o.now)
    end
    return strip, zones
end

-- The Clock card (home_clock.lua) at the top of Home. It remembers what it
-- needs to be drawn again each minute (clock_args) and sits in a holder whose
-- only child is swapped, so a new minute does not build the whole of Home.
function LuminaHome:buildClockCard(L)
    local now = os.time()
    local o = { x = L.x, y = L.y, w = L.w, h = L.h, pad = L.pad, size = L.size, edge = L.edge, now = now }
    local holder = LuminaWidgets.fixed(L.w, L.h, require("lumina.ui.home_clock").build(o))
    self:keepClock(holder, o, now)
    return holder
end

function LuminaHome:keepClock(holder, args, now)
    self.clock_holder, self.clock_args = holder, args
    self.clock_minute = math.floor(now / 60)
    self.clock_sig = self:clockSig()
    self:scheduleClock()
end

-- The menu of holding a book anywhere on Home (the current book card, the shelf), next to where it is: see
-- book_menu.lua for `anchor` and `near`. After it changed something Home loads its data again.
function LuminaHome:openBookMenu(file, anchor, near)
    require("lumina.ui.book_menu").show{
        file = file, screen = self, anchor = anchor, near = near,
        on_change = function()
            if self.onLuminaReturn then self:onLuminaReturn() end
        end,
    }
end

-- What one of TOP_CARDS is drawn from: paintTo draws it again when it is not the same.
function LuminaHome:rememberCard(mode)
    local ok, sig = pcall(require(TOP_CARDS[mode]).signature)
    self.top_cards[mode] = ok and sig or false
    if mode == "quote" then self.top_highlight = dailyHighlight() end
end

-- One of TOP_CARDS, on the whole height of the top of Home.
function LuminaHome:buildTopCard(mode, L)
    local Card = require(TOP_CARDS[mode])
    self:rememberCard(mode)
    local current = self.data.reading and self.data.reading[1]
    local ok, card, pending, spots = pcall(Card.build, {
        w = L.w, h = L.h, clear = L.clear, pager_w = L.pager_w, edge = L.edge, size = L.size, highlight = self.top_highlight,
        file = current and current.file, pick = mode == "series" and self:seriesPick() or nil,
    })
    if not ok or not card then
        logger.warn("Lumina: the", mode, "card of Home failed:", tostring(card))
        card = VerticalSpan:new{ width = 0 }
    elseif pending then
        self:loadTopCard(mode)
    end
    if ok and spots then      -- (where the covers of the series, or the buttons of the actions, are on the screen, for the taps)
        local list = {}
        for i, spot in ipairs(spots) do
            list[i] = { file = spot.file, action = spot.action, on = spot.on, bare = spot.bare, rect = Geom:new{ x = L.x + spot.x, y = L.y + spot.y, w = spot.w, h = spot.h } }
        end
        self[mode == "actions" and "action_spots" or "series_spots"] = list
    end
    return LuminaWidgets.fixed(L.w, L.h, card)
end

local function inWindowStack(widget)
    for _i, entry in ipairs(UIManager._window_stack or {}) do
        if entry.widget == widget then return true end
    end
    return false
end

-- A card was drawn without its slow numbers: they are read once Home is on the screen, and it is
-- drawn again with them.
function LuminaHome:loadTopCard(mode)
    if self.top_card_loading then return end
    self.top_card_loading = true
    UIManager:scheduleIn(0.5, function()
        self.top_card_loading = nil
        if self.top_cards[mode] == nil or not inWindowStack(self) then return end
        pcall(require(TOP_CARDS[mode]).load)
        self:build()
        UIManager:setDirty(self, "ui", self.top_rect)
    end)
end

-- What the card depends on besides the minute, to notice a change in Settings.
function LuminaHome:clockSig()
    return require("lumina.ui.home_clock").signature()
end

-- Draws the card again for the current minute, in place. False when it cannot.
-- The time of the status bar is brought up to date with it.
function LuminaHome:refreshClockCard()
    if not (self.clock_holder and self.clock_args) then return false end
    local a = self.clock_args
    local now = os.time()
    local HomeClock = require("lumina.ui.home_clock")
    local ok, card
    if a.line then
        ok, card = pcall(HomeClock.line, now, a.w)
    else
        ok, card = pcall(HomeClock.build, { w = a.w, h = a.h, now = now, pad = a.pad, size = a.size, edge = a.edge })
    end
    if not ok or not card then return false end
    local old = self.clock_holder[1]
    self.clock_holder[1] = card
    if old and old.free then pcall(old.free, old) end
    self.clock_minute = math.floor(now / 60)
    self:refreshStatusClock()
    return true
end

-- Puts the status bar's time right for the current minute, without asking for a
-- refresh: the caller is painting, or is already refreshing the screen around it.
function LuminaHome:refreshStatusClock()
    local minute = math.floor(os.time() / 60)
    if self.status_minute == minute then return end
    self.status_minute = minute
    local s = self._lumina_status
    if s and s.frame then
        local ok, bar = pcall(LuminaWidgets.statusBar, s.dimen.w, self._lumina_top_dots, self.lumina_tab)
        if ok and bar then s.frame[1] = bar end
    end
end

-- The card changes at the start of each minute, only while Home is what the
-- reader sees (a book, a menu or the screensaver on top keep it from
-- refreshing the e-ink for nothing; paintTo catches up when Home comes back).
function LuminaHome:scheduleClock()
    self:cancelClock()
    if not self.clock_holder then return end
    local delay = 60 - (os.time() % 60) + 1
    self.clock_tick = function() self:onClockTick() end
    UIManager:scheduleIn(delay, self.clock_tick)
end

function LuminaHome:cancelClock()
    if self.clock_tick then
        UIManager:unschedule(self.clock_tick)
        self.clock_tick = nil
    end
end

function LuminaHome:onClockTick()
    self.clock_tick = nil
    if not self.clock_holder or not inWindowStack(self) then return end
    local stack = UIManager._window_stack
    local top = stack and stack[#stack] and stack[#stack].widget
    if top == self and not Device.screen_saver_mode and self:refreshClockCard() then
        -- The card changes, so the status bar's time goes with it in the same refresh:
        -- one region from the top of the bar down to the bottom of the card.
        local c, s = self.clock_args, self._lumina_status
        UIManager:setDirty(self, function()
            local y0 = s and s.dimen and math.min(s.dimen.y, c.y) or c.y
            local x0 = s and s.dimen and math.min(s.dimen.x, c.x) or c.x
            local x1 = s and s.dimen and math.max(s.dimen.x + s.dimen.w, c.x + c.w) or (c.x + c.w)
            return "ui", Geom:new{ x = x0, y = y0, w = x1 - x0, h = c.y + c.h - y0 }
        end)
    end
    -- Not on top (a book, a menu): no more wakeups every minute for a card
    -- nobody sees. paintTo starts the tick again when Home is painted.
    if top ~= self then return end
    self:scheduleClock()
end

function LuminaHome:onSwipeTop(_, ges)
    if self.top_rect and ges.pos:intersectWith(self.top_rect) then
        local step = ges.direction == "west" and 1 or ges.direction == "east" and -1
        if step and self.card_rect and ges.pos:intersectWith(self.card_rect) and self:turnBook(step) then return true end
        if ges.direction == "west" then
            self:setTopIndex((self.top_index or 1) + 1)
        elseif ges.direction == "east" then
            self:setTopIndex((self.top_index or 1) - 1)
        end
        return true
    end
    return false
end

function LuminaHome:onSwipeShelf(_, ges)
    if not self.library_shelf or not self.shelf_rect then return false end
    if not ges.pos:intersectWith(self.shelf_rect) then return false end
    -- A swipe that starts on the chips turns the page of chips.
    local chips = self.library_shelf:chipBarRect()
    if chips and (ges.direction == "west" or ges.direction == "east")
        and ges.pos:intersectWith(chips) and self.library_shelf:swipeChips(ges.direction) then
        return true
    end
    -- Like scrolling: swipe up for the next page, down for the previous one
    -- (the row under the shelf shows where you are). Sideways swipes do not
    -- turn pages, and neither does a swipe that starts on the chips or the
    -- Back row: those are left to whatever else answers them.
    local body = self.library_shelf:bodyRect()
    if body and ges.pos:intersectWith(body) then
        if ges.direction == "north" then
            self.library_shelf:nextPage()
            return true
        elseif ges.direction == "south" then
            self.library_shelf:prevPage()
            return true
        end
    end
    return false
end

-- The Back key (or gesture): one step back, not out of Lumina. In selection
-- mode it leaves that mode. Inside a
-- series, author, collection or folder of the shelf it goes up one level; from
-- the top of Home it leaves Lumina.
function LuminaHome:onBack()
    local shelf = self.library_shelf
    -- In selection mode Back only leaves selection mode.
    if shelf and shelf.selecting and shelf:selecting() then
        shelf:exitSelect()
        return true
    end
    if shelf and shelf.canGoBack and shelf:canGoBack() then
        shelf:goBack()
        return true
    end
    -- Back from the top of Home would leave Lumina for KOReader: ask first.
    local _ = require("lumina.i18n")
    require("lumina.ui.confirm_sheet").show{
        title = _("Leave Lumina?"),
        message = _("You will go back to KOReader."),
        confirm_text = _("Leave"),
        on_confirm = function() self:onClose() end,
    }
    return true
end

function LuminaHome:onClose()
    self:cancelClock()
    require("lumina.ui.park").closeScreen(self)
    return true
end

return LuminaHome
