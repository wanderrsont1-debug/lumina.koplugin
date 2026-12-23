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
local LuminaLibrary   = require("lumina.data.library")
local LuminaCovers    = require("lumina.data.covers")
local LuminaHomeData  = require("lumina.data.home")
local LuminaFonts     = require("lumina.data.fonts")
local LuminaPrefs     = require("lumina.data.prefs")
local Rounded        = require("lumina.ui.rounded")
local Chips          = require("lumina.data.chips")
local CustomActions  = require("lumina.data.custom_actions")
local LuminaNav       = require("lumina.ui.nav")
local LuminaMetrics   = require("lumina.ui.metrics")
local LuminaReader    = require("lumina.ui.reader")
local LuminaTaps      = require("lumina.ui.taps")
local LuminaWidgets   = require("lumina.ui.widgets")
local LibraryShelf    = require("lumina.ui.library_shelf")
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
local Panel = Widget:extend{ width = 0, height = 0, child = nil }

function Panel:getSize() return Geom:new{ w = self.width, h = self.height } end

-- The page of the shelf, over the bottom bar: it draws the one the shelf has now, so
-- turning the page needs no new bar.
local PagerSpot = Widget:extend{ shelf = nil }

function PagerSpot:getSize() return Geom:new{ w = 0, h = 0 } end

function PagerSpot:paintTo(bb, x, y)
    local pager, spot = self.shelf.pager, self.shelf.pager_spot
    if pager then pager:paintTo(bb, x + spot.x, y + spot.y) end
end

function Panel:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self.width, h = self.height }
    local r = Screen:scaleBySize(16)
    local snap = Rounded.snapCorners(bb, x, y, self.width, self.height, r)
    bb:paintRect(x, y, self.width, self.height, PANEL_COLOR)
    self.child:paintTo(bb, x, y)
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
        if id == "current" then
            has = current and current.file
        elseif id == "quote" then
            has = dailyHighlight()
        end
        if has then
            modes[#modes + 1] = id
        end
    end
    if #modes == 0 then modes[1] = "goal" end   -- no book opened yet: the one that needs none
    return modes
end

function LuminaHome:setTopIndex(idx)
    local modes = self:activeTopModes()
    if #modes <= 1 then return false end
    idx = math.max(1, math.min(#modes, idx))
    if idx == (self.top_index or 1) then return false end
    self.top_index = idx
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

function LuminaHome:paintTo(bb, x, y)
    -- Rotated (or resized) since it was built: lay it out again first.
    if LuminaMetrics.sizeChanged(self) then self:relayout() end
    if self.read_stamp and self:readStamp() ~= self.read_stamp then
        self:loadData()
        self:build()
    end
    -- The Rounded corners setting was changed in Settings: redraw the covers.
    -- (same for the Cover outline setting)
    if (self.corners_on ~= nil and Rounded.enabled() ~= self.corners_on)
        or (self.outline_w ~= nil and LuminaWidgets.outlineWidth() ~= self.outline_w) then
        self:build()
    end
    -- The shelf chips were changed in Settings > Shelves.
    if self.chips_sig ~= nil and Chips.signature() ~= self.chips_sig then
        self:build()
    end
    -- The actions were changed in Settings > Actions Manager (or which ones Home shows).
    if self.actions_sig ~= nil and CustomActions.signature() ~= self.actions_sig then
        self:build()
    end
    -- A font was changed in Settings > Appearance > Fonts.
    if self.font_sig ~= nil and LuminaFonts.signature() ~= self.font_sig then
        self:build()
    end
    -- Settings > Home > Top of Home: ordered toggles (first enabled is the default).
    if self.top_sig ~= nil and LuminaPrefs.homeTopSignature() ~= self.top_sig then
        self.top_index = 1
        self:build()
    end
    -- Settings > Covers per page.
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
    if self.top_card_sig ~= nil then
        local ok_sig, sig = pcall(require(TOP_CARDS[self.top_card]).signature)
        if ok_sig and sig ~= self.top_card_sig then self:build() end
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

function LuminaHome:refreshCovers()
    if self.data and not self.data.next_book then LuminaHomeData.addNextInSeries(self.data) end
    LibraryShelf.forgetMisses()
    self:build()
    UIManager:setDirty(self, "ui")
end

-- Where the bands of Home are, from the top of the screen down, with the shelf showing `grid`
-- (Settings > Covers per page; nil: the automatic one).
local function geometry(grid)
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
    end

    local y_read  = margin_top + status_h + status_gap
    local y_lib   = y_read + read_h + shelf_gap
    return {
        margin_top = margin_top, status_h = status_h, status_gap = status_gap, shelf_gap = shelf_gap, nav_h = nav_h, read_h = read_h, content_w = content_w,
        y_read = y_read, y_lib = y_lib, shelf_h = H - nav_h - y_lib - Screen:scaleBySize(6),
    }
end

-- How a page of covers comes out with that grid (see ui/grid_picker.lua).
function LuminaHome.measureGrid(grid)
    local G = geometry(grid)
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

    local G = geometry(LuminaPrefs.homeGrid(LuminaMetrics.isLandscape()))
    local margin_top, status_h, nav_h, read_h = G.margin_top, G.status_h, G.nav_h, G.read_h
    local status_gap, shelf_gap = G.status_gap, G.shelf_gap
    local y_read, y_lib, shelf_h = G.y_read, G.y_lib, G.shelf_h

    -- All of them stand on a grey block of that height (see Panel). What is inside
    -- keeps clear of its edges by `pad`.
    local pad     = Screen:scaleBySize(13)
    local inner_w = content_w - 2 * pad

    -- The line at the top of the cards that have one, level with the marks of the modes.
    local hdr_h      = TextWidget:new{ text = "Ag", face = LuminaWidgets.face(18), bold = true }:getSize().h
        + Screen:scaleBySize(2)
    local hdr_top    = Screen:scaleBySize(8)

    local current = data.reading and data.reading[1]
    local modes = self:activeTopModes()
    self.top_index = math.min(math.max(self.top_index or 1, 1), #modes)
    local top_mode = modes[self.top_index]
    local clock_mode = top_mode == "clock"
    -- The marks of the Top of Home modes (one per mode) sit inside the top of
    -- Home, at its top right corner; the status bar has nothing of them. With
    -- a single mode there are none and nothing is left free for them.
    self._lumina_top_dots = nil
    local pager, pager_w, pager_h
    if #modes > 1 then
        pager = LuminaWidgets.topPager(#modes, self.top_index)
        local ps = pager:getSize()
        pager_w, pager_h = ps.w, ps.h
    end

    -- Keep the open tab, page and series / author across rebuilds.
    local prev_state = self.library_shelf and self.library_shelf:getState()

    self.library_shelf = LibraryShelf:new{
        x = margin, y = y_lib, width = content_w, height = shelf_h,
        -- where the page number goes: in the bottom bar, between its two tabs
        pager_spot = Geom:new{
            x = math.floor(W / 2) - Screen:scaleBySize(80), y = H - nav_h + Screen:scaleBySize(3),
            w = Screen:scaleBySize(160), h = nav_h - Screen:scaleBySize(3),
        },
        home = self,
        files = self.all_books,
        state = prev_state,
        onTapFile = function(file) LuminaReader.tapOpen(self, file) end,
        -- Holding a book opens its menu (View Details, View Annotations, Collection, Edit).
        onHoldFile = function(file, _anchor) self:openBookMenu(file) end,
    }
    self.top_rect   = Geom:new{ x = margin, y = y_read, w = content_w, h = read_h }
    self.shelf_rect = Geom:new{ x = margin, y = y_lib, w = content_w, h = shelf_h }

    local L = { pager_w = pager_w }
    self.corners_on = Rounded.enabled()
    self.outline_w = LuminaWidgets.outlineWidth()
    self.chips_sig = Chips.signature()
    self.actions_sig = CustomActions.signature()
    self.font_sig = LuminaFonts.signature()

    -- The top: what is on in Settings > Home > Top of Home (see activeTopModes).
    self.top_sig = LuminaPrefs.homeTopSignature()
    self.grid_sig = tostring(LuminaPrefs.homeGrid(LuminaMetrics.isLandscape()))
    self.card_hits, self.card_file = nil, nil
    -- Whatever the clock card had (and its minute tick) goes: it is made again below if it is on.
    self:cancelClock()
    self.clock_holder, self.clock_args, self.clock_sig = nil, nil, nil
    self.top_card, self.top_card_sig = nil, nil   -- set again by buildTopCard when one of those is the top
    local top_widget
    -- where the inside of the block starts, and its size (the clock keeps its own
    -- space above and below)
    L.x, L.w = margin + pad, inner_w
    -- (a short block, in landscape, has less space above and below)
    local pad_y = (read_h < Screen:scaleBySize(170)) and Screen:scaleBySize(8) or pad
    L.y, L.h = y_read + pad_y, read_h - 2 * pad_y
    if clock_mode then
        L.y, L.h = y_read, read_h
        top_widget = self:buildClockCard(L)
    elseif TOP_CARDS[top_mode] then
        -- how far down the marks of the views come, inside the block
        L.clear = pager and math.max(0, hdr_top + math.floor((hdr_h + pager_h) / 2) - (L.y - y_read)) or 0
        top_widget = self:buildTopCard(top_mode, L)
    else
        top_widget = self:buildCurrentCard(current, L)
    end
    top_widget.overlap_offset = { L.x - margin, L.y - y_read }
    local inside = OverlapGroup:new{ dimen = Geom:new{ w = content_w, h = read_h }, top_widget }
    -- The pager is in the same place in every mode (so it does not move when
    -- the mode changes): level with the first line of the cards, at the top right
    -- corner of the block.
    local pager_y = 0
    if pager then
        pager_y = hdr_top + math.max(0, math.floor((hdr_h - pager_h) / 2))
        pager.overlap_offset = { content_w - pad - pager_w, pager_y }
        inside[#inside + 1] = pager
    end
    top_widget = Panel:new{ width = content_w, height = read_h, child = inside }

    local body = FrameContainer:new{
        width = W, bordersize = 0, padding = margin, padding_top = margin_top, padding_bottom = 0,
        VerticalGroup:new{
            align = "left",
            LuminaWidgets.sharedStatusBar(self),
            VerticalSpan:new{ width = status_gap },
            top_widget,
            VerticalSpan:new{ width = shelf_gap },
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
    if pager then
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

    if clock_mode then
        -- The clock card has nothing to tap: only the marks of the top of Home answer.
        LuminaTaps.add(self, "LuminaTopRow", margin, y_read, content_w, read_h, function(ges)
            pagerTap(ges)
        end)
        LuminaTaps.hold(self, "LuminaTopRowHold", margin, y_read, content_w, read_h, function() end)
    elseif TOP_CARDS[top_mode] then
        -- A tap anywhere on them opens what they are taken from: a screen of the statistics or, for
        -- the highlight, the annotations of its book.
        local quote_file = top_mode == "quote" and self.top_highlight and self.top_highlight.file
        LuminaTaps.add(self, "LuminaTopRow", margin, y_read, content_w, read_h, function(ges)
            if pagerTap(ges) then return end
            if quote_file then
                require("lumina.ui.book_details").show(quote_file, self, function()
                    if self.onLuminaReturn then self:onLuminaReturn() end
                end, nil, "annotations")
                return
            end
            UIManager:nextTick(function()
                pcall(function()
                    require("lumina.ui.general_stats").show{
                        goals = top_mode == "goal" or nil,
                        range = top_mode == "calendar" and "year" or nil,
                    }
                end)
            end)
        end)
        LuminaTaps.hold(self, "LuminaTopRowHold", margin, y_read, content_w, read_h, function(ges)
            if quote_file and not inPager(ges) then self:openBookMenu(quote_file) end
        end)
    else
        -- One zone for the whole card.
        local function openDetails(start_view)
            require("lumina.ui.book_details").show(self.card_file, self, function()
                if self.onLuminaReturn then self:onLuminaReturn() end
            end, nil, start_view)
        end
        LuminaTaps.add(self, "LuminaTopRow", margin, y_read, content_w, read_h, function(ges)
            if pagerTap(ges) then return end
            local h, pos = self.card_hits, ges.pos
            if not (h and self.card_file) then return end
            if pos:intersectWith(h.annot) then
                openDetails("annotations")
            elseif pos:intersectWith(h.edit) then
                openDetails("edit")
            elseif pos:intersectWith(h.read) then
                LuminaReader.tapOpen(self, self.card_next or self.card_file)
            elseif pos:intersectWith(h.cover) then
                LuminaReader.tapOpen(self, self.card_file)
            else
                openDetails()
            end
        end)
        LuminaTaps.hold(self, "LuminaTopRowHold", margin, y_read, content_w, read_h, function(ges)
            if inPager(ges) then return end
            if self.card_file then self:openBookMenu(self.card_file) end
        end)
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
            }),
            PagerSpot:new{ shelf = self.library_shelf },
        },
    }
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

-- How far a book is, as the shelves read it: a fraction, and whether it is
-- finished (the same rule as library_shelf.lua, so both say the same).
local function readState(item)
    local ok, info = pcall(LuminaLibrary.getDocInfoCached, item.file)
    info = (ok and type(info) == "table") and info or {}
    local pct = tonumber(info.percent) or tonumber(item.percent)
    if info.status == "abandoned" then return pct, false, true end   -- On hold
    if info.status == "complete" or (pct and pct >= 1) then return 1, true end
    local ReaderUI = package.loaded["apps/reader/readerui"]
    local rui = ReaderUI and ReaderUI.instance
    if rui and rui.document and rui.document.file == item.file then
        pcall(function()
            local mod = rui.rolling or rui.paging
            local live = mod and mod.getLastPercent and mod:getLastPercent()
            if tonumber(live) then pct = tonumber(live) end
        end)
        if pct and pct >= 1 then return 1, true end
    end
    if pct and pct > 0 then return pct, false end
    return nil, false
end

-- The current book card (home_current.lua) for `item`, the most recent book.
-- L.x, L.y, L.w and L.h say where it goes and how big it is.
-- Remembers the book and the rects of its cover and pills for the taps.
function LuminaHome:buildCurrentCard(item, L)
    local pct, done, onhold = readState(item)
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
    local card_pages = tonumber(info.pages) or tonumber(item.pages)
    local ok_p, shown = pcall(function() return require("lumina.data.stable_pages").shown(item.file) end)
    if ok_p and tonumber(shown) then card_pages = tonumber(shown) end
    -- the time left in the whole book, from how fast it has been read
    local seconds_left
    if info.md5 then
        local ok_l, left = pcall(function()
            return require("lumina.data.stats").secondsLeft({
                { md5 = info.md5, pages = card_pages, percent = pct },
            })
        end)
        seconds_left = ok_l and left[info.md5] or nil
    end
    -- finished, and its series goes on: the button opens the next volume
    local next_book = done and self.data and self.data.next_book or nil
    local card, hits = require("lumina.ui.home_current").build{
        file = item.file, x = L.x, y = L.y, w = L.w, h = L.h, on_panel = true,
        title = (not meta.pending and meta.title) or self:titleOf(item),
        authors = meta.authors, series = meta.series, series_index = meta.series_index,
        pct = pct, done = done, onhold = onhold,
        pages = card_pages, minutes_left = minutes, left_text = left_text, seconds_left = seconds_left,
        pager_w = L.pager_w,
        next_title = next_book and self:titleOf(next_book) or nil,
    }
    self.card_file, self.card_hits = item.file, hits
    self.card_next = next_book and next_book.file or nil
    return card
end

-- The Clock card (home_clock.lua) at the top of Home. It remembers what it
-- needs to be drawn again each minute (clock_args) and sits in a holder whose
-- only child is swapped, so a new minute does not build the whole of Home.
function LuminaHome:buildClockCard(L)
    self.clock_args = { x = L.x, y = L.y, w = L.w, h = L.h }
    local args = { w = L.w, h = L.h, now = os.time() }
    local card = require("lumina.ui.home_clock").build(args)
    self.clock_holder = LuminaWidgets.fixed(L.w, L.h, card)
    self.clock_minute = math.floor(args.now / 60)
    self.clock_sig = self:clockSig()
    self:scheduleClock()
    return self.clock_holder
end

-- The menu of holding a book anywhere on Home (the current book card, the shelf): View Details,
-- View Annotations, Collection and Edit. After it changed something Home loads
-- its data again.
function LuminaHome:openBookMenu(file)
    require("lumina.ui.book_menu").show{
        file = file, screen = self,
        on_change = function()
            if self.onLuminaReturn then self:onLuminaReturn() end
        end,
    }
end

-- One of TOP_CARDS, on the whole height of the top of Home.
function LuminaHome:buildTopCard(mode, L)
    local Card = require(TOP_CARDS[mode])
    -- what the card was drawn from: paintTo draws it again when it is not the same
    local ok_sig, sig = pcall(Card.signature)
    self.top_card, self.top_card_sig = mode, ok_sig and sig or nil
    self.top_highlight = mode == "quote" and dailyHighlight() or nil
    local ok, card, pending = pcall(Card.build, { w = L.w, h = L.h, clear = L.clear, highlight = self.top_highlight })
    if not ok or not card then
        logger.warn("Lumina: the", mode, "card of Home failed:", tostring(card))
        card = VerticalSpan:new{ width = 0 }
    elseif pending then
        self:loadTopCard(mode)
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
        if self.top_card ~= mode or not inWindowStack(self) then return end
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
    local ok, card = pcall(require("lumina.ui.home_clock").build, { w = a.w, h = a.h, now = now })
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
        local ok, bar = pcall(LuminaWidgets.statusBar, s.dimen.w, self._lumina_top_dots)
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
