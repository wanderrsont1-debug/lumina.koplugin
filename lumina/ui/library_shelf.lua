-- lumina/ui/library_shelf.lua — Lumina
-- A small take on Bookshelf: covers standing on wooden shelves, one tab at a time
-- (Home, Library, Series, Authors). The tabs are in the card that the black button of
-- the bottom bar opens (tabs_card.lua), so the covers have all the height; or in a row
-- over the books (Settings > Home > Show the tabs, see `tabs_away`).
--
--   Home         one thing at a time (home_pages.lua): your folders, the next volumes of
--                what you are reading, a few picks or your queue. Inside a folder it is
--                a file browser that never goes above the home folder
--   Recent       the books you opened, the last one first; or in parts, with
--                what you are reading apart from the rest (recent_parts.lua)
--   Library      every book, newest file first
--   Series       one card per series (a stack of covers); tap to open it
--   Authors      one card per author; tap to open it
--   Collections  your KOReader collections, one card each
--   Genres       one card per genre (a keyword of the books); off by default
--   Actions      the reader's own actions as tiles (icon and name), with a "+" tile to
--                add one; tap runs it, hold edits it (data/custom_actions.lua,
--                ui/action_flow.lua); off by default
--
-- Every chip has its own layout, Grid or List, picked from Sort & Filter: the adjust
-- button on the right of the chips, or its row in that card. Folders, series, authors, collections and genres show as
-- stacked covers in both layouts.
--
-- Opening a card shows its books, with a Back row on top. Authors and series
-- come from custom metadata first, then the cover browser's book info: the
-- same order of priority Bookshelf uses.

local Alphabet        = require("lumina.data.alphabet")
local _ = require("lumina.i18n")
local Blitbuffer      = require("ffi/blitbuffer")
local Device          = require("device")
local FrameContainer  = require("ui/widget/container/framecontainer")
local Geom            = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan  = require("ui/widget/horizontalspan")
local CenterContainer = require("ui/widget/container/centercontainer")
local LeftContainer   = require("ui/widget/container/leftcontainer")
local RightContainer  = require("ui/widget/container/rightcontainer")
local OverlapGroup    = require("ui/widget/overlapgroup")
local TextWidget      = require("ui/widget/textwidget")
local VerticalGroup   = require("ui/widget/verticalgroup")
local VerticalSpan    = require("ui/widget/verticalspan")
local Widget          = require("ui/widget/widget")
local ReadHistory     = require("readhistory")
local TextBoxWidget   = require("ui/widget/textboxwidget")
local UIManager       = require("ui/uimanager")
local LuminaLibrary   = require("lumina.data.library")
local Review          = require("lumina.data.review")
local lfs             = require("libs/libkoreader-lfs")
local LuminaMetrics   = require("lumina.ui.metrics")
local LuminaPrefs     = require("lumina.data.prefs")
local LuminaDates     = require("lumina.data.dates")
local LuminaStats     = require("lumina.data.stats")
local LuminaTaps      = require("lumina.ui.taps")
local LuminaWidgets   = require("lumina.ui.widgets")
local LuminaNav       = require("lumina.ui.nav")
local OptionSheet     = require("lumina.ui.option_sheet")
local FolderCard      = require("lumina.ui.folder_card")
local GridTimeline    = require("lumina.ui.grid_timeline")
local FilterBadge     = require("lumina.ui.filter_badge")
local GroupCard       = require("lumina.ui.group_card")
local GroupProgress   = require("lumina.ui.group_progress")
local BookRow         = require("lumina.ui.book_row")
local BookState       = require("lumina.ui.book_state")
local CoverBadge      = require("lumina.ui.cover_badge")
local CoverName       = require("lumina.ui.cover_name")
local CoverProgress   = require("lumina.ui.cover_progress")
local CoverRow        = require("lumina.ui.cover_row")
local SeriesCase      = require("lumina.data.series_case")
local Timeline        = require("lumina.data.timeline")
local Pins            = require("lumina.data.pins")
local PinMark         = require("lumina.ui.pin_mark")
local GroupMenu       = require("lumina.ui.group_menu")
local Queue           = require("lumina.data.queue")
local RecentParts     = require("lumina.ui.recent_parts")
local Rounded         = require("lumina.ui.rounded")
local TabPill         = require("lumina.ui.tab_pill")
local TabsCard        = require("lumina.ui.tabs_card")
local Chips           = require("lumina.data.chips")
local Folders         = require("lumina.data.folders")
local HomePages       = require("lumina.ui.home_pages")
local Canvas          = require("lumina.ui.canvas")
local CustomActions   = require("lumina.data.custom_actions")
local ActionIcon      = require("lumina.ui.action_icon")
local BookLang        = require("lumina.data.booklang")
local BookType        = require("lumina.data.booktype")
local Genres          = require("lumina.data.genres")
local GroupOrder      = require("lumina.data.group_order")
local Names           = require("lumina.data.names")
local LuminaBookInfo  = require("lumina.data.bookinfo")
local LuminaPerf      = require("lumina.data.perf")
local MyBooksData     = require("lumina.data.mybooks")
local ViewSheet       = require("lumina.ui.view_sheet")
local UsualRow        = require("lumina.ui.usual_row")
local Clipboard       = require("lumina.data.clipboard")
local OutlinedIcon    = require("lumina.ui.outlined_icon")

local Screen = Device.screen
local COVER_RATIO = 1.5
local MAX_TABS    = Chips.MAX
local MAX_GRID    = 40
local MAX_RECENT  = 60

-- A folder chip's id is "folder:<path>"; this gives the path back.
local function customPath(tab)
    if type(tab) == "string" and tab:sub(1, 7) == "folder:" then return tab:sub(8) end
    return nil
end

-- A collection chip's id is "collection:<name>"; this gives the name back.
local function customCollection(tab)
    if type(tab) == "string" and tab:sub(1, 11) == "collection:" then return tab:sub(12) end
    return nil
end

-- ── Layout per chip ────────────────────────────────────────────────────────
local DEFAULT_LAYOUT = {
    folders = "grid", recents = "grid", home = "grid", recent = "list", oldest = "list",
    series = "grid", authors = "grid", collections = "grid",
    favorites = "grid", tbr = "grid", genres = "grid", actions = "grid",
}
local LAYOUT_KEY = "lumina_shelf_layouts"
local TAB_KEY = "lumina_shelf_tab"         -- the chip that was open last

-- The order and the filters of each chip (Sort & Filter), kept until they are changed:
-- { views = { [chip] = id }, alphas = ..., langs = ..., statuses = ..., kinds = ... }. And "shown", the parts of Recent,
-- which are not a filter: "Clear all" leaves them as they are (see recent_parts.lua).
local FILTERS_KEY = "lumina_shelf_filters"
local FILTER_FIELDS = { "views", "alphas", "langs", "statuses", "kinds", "shown", "group_orders", "group_states" }
local GROUP_CHIPS = { authors = true, series = true, collections = true, genres = true }

local function layoutFor(tab)
    local ok, saved = pcall(function() return G_reader_settings:readSetting(LAYOUT_KEY) end)
    local v = ok and type(saved) == "table" and saved[tab] or nil
    if v == "grid" or v == "list" then return v end
    return DEFAULT_LAYOUT[tab] or "grid"
end

local function setLayout(tab, value)
    pcall(function()
        local saved = G_reader_settings:readSetting(LAYOUT_KEY)
        if type(saved) ~= "table" then saved = {} end
        saved[tab] = value
        G_reader_settings:saveSetting(LAYOUT_KEY, saved)
    end)
end

-- The chips of books and groups that are shown (Actions has tiles, with a view of its own).
local function bookChips()
    local ids = {}
    for _i, c in ipairs(Chips.enabledList()) do
        if c.id ~= "actions" then ids[#ids + 1] = c.id end
    end
    return ids
end

-- The view of a chip put in all of them. look: the format of its list, or nil when it has none to give. (The timeline is not
-- given: it is only for the folders, which keep it.)
local function allLike(value, look)
    for _i, id in ipairs(bookChips()) do
        if layoutFor(id) ~= value or look and BookRow.look(id) ~= look then return false end
    end
    return true
end

local function putInAll(value, look)
    local looks, ids = {}, bookChips()
    for _i, id in ipairs(ids) do
        setLayout(id, value)
        looks[id] = look
    end
    if look then LuminaPrefs.setListLooks(looks) end
    return #ids
end

-- ── Look ───────────────────────────────────────────────────────────────────
-- Greys and metrics follow the reference Kindle-style UI: thin mid-grey
-- outlines, black only for what is chosen, secondary text in dark grey.
local BLACK, WHITE = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE
local C_OUTLINE   = Blitbuffer.Color8(0x99)
local C_SECONDARY = Blitbuffer.Color8(0x55)
local C_TRACK     = Blitbuffer.Color8(0xC4)
local C_FILL      = Blitbuffer.COLOR_BLACK
local C_TAG       = Blitbuffer.Color8(0xDD)

local function U(n) return Screen:scaleBySize(n) end

-- ── Icons ──
-- Drawn by the shared option sheet module.
local iconWidget = OptionSheet.iconWidget

-- ── Book info ──────────────────────────────────────────────────────────────
-- Cached for the session, but only once the cover browser has actually
-- answered: a book it has not indexed yet is asked again next time.
local META = {}
local UNKNOWN_AUTHOR = _("Unknown author")

local function trim(s)
    return (s:gsub("%s+", " "):match("^%s*(.-)%s*$"))
end

local function fileStem(file)
    return ((file:match("([^/]+)$") or file):gsub("%.[^.]+$", ""))
end

-- What the reader (or a plugin acting for them) wrote with KOReader's own
-- metadata editor. It outranks what was extracted from the file.
local function customProps(file)
    local ok, DocSettings = pcall(require, "docsettings")
    if not (ok and DocSettings and DocSettings.findCustomMetadataFile) then return nil end
    local ok2, props = pcall(function()
        local path = DocSettings:findCustomMetadataFile(file)
        if not path then return nil end
        return DocSettings.openSettingsFile(path):readSetting("custom_props")
    end)
    if ok2 and type(props) == "table" then return props end
    return nil
end

local function text(v)
    return (type(v) == "string" and v ~= "") and v or nil
end

-- Splits "Name #3" into the name and the number.
local function splitSeries(s, idx)
    local name, n = s:match("^(.-)%s*#([%d%.]+)$")
    if name and name ~= "" then return name, idx or tonumber(n) end
    return s, idx
end

local function readMeta(file)
    local m = META[file]
    if m then return m end
    m = { authors = {}, title = fileStem(file) }
    -- The cover browser's data for the whole library comes from one query (or
    -- the saved snapshot), the same source as the Library tabs. Asking it book
    -- by book was one SQLite query each: seconds on an e-reader with a big
    -- library, with the screen waiting.
    local info = LuminaBookInfo.get(file)
    local cp = customProps(file)
    if not info and not cp then
        -- Not read by the cover browser yet: remembered as such, so sorting
        -- does not look again at every comparison. forgetMisses() lets the
        -- next look happen once covers were prepared (their data arrives then).
        m.pending = true
        META[file] = m
        return m
    end
    info = info or {}

    m.title = text(cp and cp.title) or text(info.title) or m.title

    local authors = text(cp and cp.authors) or text(info.authors)
    if authors then
        for part in authors:gmatch("[^\n]+") do
            local a = trim(part)
            if a ~= "" then m.authors[#m.authors + 1] = a end
        end
    end

    -- A series emptied on purpose (saved as "") stays empty, whatever the
    -- cover browser read from the book.
    local series
    if cp and cp.series == "" then
        series = nil
    else
        series = text(cp and cp.series) or text(info.series)
    end
    if series then
        local idx = tonumber(text(cp and cp.series_index) or info.series_index)
        series, idx = splitSeries(series, idx)
        series = trim(series)
        if series ~= "" then m.series, m.series_index = series, idx end
    end
    META[file] = m
    return m
end

-- Forget what was read, so edits made in the book information show up.
local function memberLess(kind)
    return function(a, b)
        local ma, mb = readMeta(a), readMeta(b)
        if kind == "series" then
            local ia, ib = ma.series_index or math.huge, mb.series_index or math.huge
            if ia ~= ib then return ia < ib end
        end
        local ta, tb = Alphabet.key(ma.title), Alphabet.key(mb.title)
        if ta ~= tb then return ta < tb end
        return a < b
    end
end

-- ── Shelf board ────────────────────────────────────────────────────────────
-- The board under the books: a dark line at its back, a light top and a dark front. It goes a little past the covers at both
-- sides and is painted before them, so they stand on it and their shadow falls on it.
local CHIP_DP, CHIP_PAD_DP = 41, 8   -- the chips, and the space over and under them
local BOARD_DP = 12
local BOARD_OVER_DP = 10  -- how far it goes past the covers, at each side
local NO_BOARD_DP = 4     -- what is left in its place when the chip draws no boards
local SPARE_DP = 15       -- what each row is counted with besides, when the rows of a page are chosen (see fitScale)
local TOP_DP = 7          -- the least air above a row (the three together decide how big the covers are)
local BUTTON_DP = 150     -- the button of the bottom bar, whatever its name: it does not move when another tab opens

local function boardHeight() return U(BOARD_DP) end

-- What is under the covers of books: the height of what is written there (see cover_name.lua), and the little it keeps over
-- the board. Nothing else goes there: how far a book is, is told on its cover.
local NAME_AIR_DP = 3
local function underCovers()
    local name_h = CoverName.height()
    return name_h, name_h > 0 and U(NAME_AIR_DP) or 0
end

-- The height of the row of the tabs: none when they are away (see tabs_away).
local function chipsHeight(away) return away and 0 or U(CHIP_DP) + 2 * U(CHIP_PAD_DP) end

-- It goes in the page before the row of covers, with no height of its own: `down` is how far under that place it is.
local ShelfBoard = Widget:extend{ width = 0, height = 0, down = 0 }

function ShelfBoard:getSize()
    return Geom:new{ w = self.width, h = 0 }
end

function ShelfBoard:paintTo(bb, x, y)
    local over = U(BOARD_OVER_DP)
    local w, h = self.width + 2 * over, self.height
    local back, front = math.max(2, math.floor(h * 0.14)), math.floor(h * 0.36)
    x, y = x - over, y + self.down
    local night = Screen.night_mode      -- (inverted, the dark front would be the brightest thing of the page)
    bb:paintRoundedRect(x, y, w, h, Blitbuffer.Color8(night and 0x99 or 0x55), U(3))
    bb:paintRect(x, y, w, h - front, Blitbuffer.Color8(0xCC))
    bb:paintRect(x, y, w, back, Blitbuffer.Color8(night and 0xAA or 0x77))
end

-- A thin line across the width.
local Rule = Widget:extend{ width = 0, height = 1, color = nil }

function Rule:getSize()
    return Geom:new{ w = self.width, h = self.height }
end

function Rule:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self.width, h = self.height }
    bb:paintRect(x, y, self.width, self.height, self.color or Blitbuffer.COLOR_LIGHT_GRAY)
end

-- Rounded progress bar, as in the reference rows.
local ProgressBar = Widget:extend{ width = 0, height = 0, percentage = 0 }

function ProgressBar:getSize() return Geom:new{ w = self.width, h = self.height } end

function ProgressBar:paintTo(bb, x, y)
    local radius = math.floor(self.height / 2)
    bb:paintRoundedRect(x, y, self.width, self.height, C_TRACK, radius)
    local fill = math.floor(self.width * self.percentage)
    if fill > 0 then
        bb:paintRoundedRect(x, y, math.max(fill, self.height), self.height, C_FILL, radius)
    end
end

-- A small arrow pointing right (the "opens" mark on folder rows), drawn as two
-- strokes meeting at the right edge.

-- The tile of a custom action (Actions chip): a rounded grey square with the
-- action's icon in the middle, or, for the "+" that adds one, a white square
-- with a thin outline. `icon` is a ready widget. `on`: true when what the action
-- toggles (night mode, the frontlight, Wi-Fi...) is on: the tile is black with a
-- white icon; off, or an action with no such state (nil), it is grey.
local ActionTile = Widget:extend{ size = 0, icon = nil, add = false, on = nil }

function ActionTile:getSize() return Geom:new{ w = self.size, h = self.size } end

function ActionTile:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self.size, h = self.size }
    local radius = math.floor(self.size * 0.22)
    if self.add then
        local line = math.max(1, U(1))
        bb:paintRoundedRect(x, y, self.size, self.size, C_OUTLINE, radius)
        bb:paintRoundedRect(x + line, y + line, self.size - 2 * line, self.size - 2 * line,
            WHITE, math.max(1, radius - line))
    else
        bb:paintRoundedRect(x, y, self.size, self.size, (self.on == true) and BLACK or C_TAG, radius)
    end
    if self.icon then
        local isz = self.icon:getSize()
        local ix, iy = x + math.floor((self.size - isz.w) / 2), y + math.floor((self.size - isz.h) / 2)
        if self.on == true and not self.add then
            -- white icon on black: drawn black on white, then inverted
            bb:paintRect(ix, iy, isz.w, isz.h, WHITE)
            self.icon:paintTo(bb, ix, iy)
            bb:invertRect(ix, iy, isz.w, isz.h)
        else
            self.icon:paintTo(bb, ix, iy)
        end
    end
end

function ActionTile:free() if self.icon and self.icon.free then self.icon:free() end end

-- "Locked Tomb, The" reads as "The Locked Tomb" (calibre's naming). Display
-- only: groups keep the raw name so they sort the way the library files them.
local function flipArticle(name)
    local stem, article = name:match("^(.-),%s+(The)$")
    if not stem then stem, article = name:match("^(.-),%s+(An)$") end
    if not stem then stem, article = name:match("^(.-),%s+(A)$") end
    if stem and stem ~= "" then return article .. " " .. stem end
    return name
end

-- The name a collection shows: its own, or "Favorites" for KOReader's default one.
local function collectionTitle(key)
    local ok, RC = pcall(require, "readcollection")
    if ok and RC and key == (RC.default_collection_name or "favorites") then
        return require("lumina.i18n")("Favorites")
    end
    return key
end

-- The name of a group as it is shown (`kind`: the chip it is on).
local function shownName(name, kind)
    return flipArticle(kind == "collections" and collectionTitle(name) or name)
end

local LibraryShelf = Widget:extend{
    x = 0, y = 0, width = 0, height = 0,
    home = nil,
    files = {},
    onTapFile = nil,
    onHoldFile = nil,
    onTapDetails = nil,      -- (a book whose page is what a tap opens: the next volumes of Home)
    state = nil,  -- { tab, page, drill = { kind, name } } to pick up where it was
}

-- Title, authors (a list), series and series_index of a book, as the shelves
-- read them (the cover browser's data with the corrections made in Metadata).
-- `pending` is true when nothing was read for it yet (the title is then its file name).
function LibraryShelf.bookMeta(file)
    return readMeta(file)
end

-- The name of a group as it is shown (kind: "series", "authors", "collections"...).
LibraryShelf.shownName = shownName

function LibraryShelf.invalidateMeta()
    META = {}
    BookLang.forget()
    Genres.forget()
end

-- Books the cover browser had not read when they were looked at are looked at
-- again next time (background cover extraction has brought their data since).
function LibraryShelf.forgetMisses()
    for file, m in pairs(META) do
        if m.pending then META[file] = nil end
    end
end

function LibraryShelf:init()
    local st = self.state or {}
    -- A fresh shelf (coming back from Library, first start) opens on the chip that
    -- was open last; if there is none, on the first one that is on in Settings > Home > Tabs.
    self.chips = Chips.enabledList()
    local last = G_reader_settings:readSetting(TAB_KEY)
    self.tab  = st.tab or (type(last) == "string" and last) or (self.chips[1] and self.chips[1].id) or "folders"
    -- The view (Recent, Oldest, Newest added, Oldest added), the alphabetical order (az / za) and
    -- the filters (language, reading status, type) are kept per chip: everything opened inside a
    -- chip follows them. A shelf that is built again brings them; a fresh one reads the saved ones.
    self:readFilters(st)
    if st.view and not st.views then self.views[self.tab] = st.view end      -- older saved state
    if self.tab == "recent" then self.tab = "home"; self.views.home = "recent" end  -- older saved state
    self.page = st.page or 1
    self.path, self.loose = st.path, st.loose
    self.home_page = st.home_page
    self.back_pages = st.back_pages or {}   -- the page Back returns to, by folder ("" for the groups of a chip)
    if not self:chipOn(self.tab) then
        -- The open chip was turned off in Settings: open the first one on.
        self.tab = self.chips[1] and self.chips[1].id or "home"
        self.path, self.page = nil, 1
    end

    self.chip_h     = Screen:scaleBySize(CHIP_DP)
    self.chip_pad   = Screen:scaleBySize(CHIP_PAD_DP)
    self.chip_gap   = Screen:scaleBySize(8)
    self.gap        = Screen:scaleBySize(14)
    self.board_h    = boardHeight()
    self.name_h     = 0                      -- what is written under the covers, and its air (see buildShelves)
    self.air_h      = 0
    self.under      = 0                      -- the room of the two in a row, also on a page with nothing written there
    -- The tabs are in the card of the black button of the bottom bar, which then is this shelf's (see buildButton).
    self.tabs_away  = LuminaPrefs.homeTabsAway()
    self.top_min    = Screen:scaleBySize(TOP_DP)
    self.body_w      = self.width
    -- the buttons at the end of the chips go a little into the right margin of
    -- the screen
    self.edge_shift  = Screen:scaleBySize(4)

    self.groups_cache = {}
    self.stamps       = nil
    self.item_rects   = {}
    self.page_items   = {}
    self.page_kinds   = {}
    self.main_chips   = {}
    self.place        = nil      -- what is open inside the tab (see openPlace)
    self.grid_y       = 0
    self.total_pages  = 1

    local open = st.drill
    if open and open.case then open = open.parent end
    if open and open.name then
        for _i, g in ipairs(self:computeGroups(open.kind)) do
            -- (a collection may be called like another one in capitals; the others are one group, see computeGroups)
            if g.name == open.name or open.kind ~= "collections" and Names.lower(g.name) == Names.lower(open.name) then
                self.drill = { kind = open.kind, name = g.name, files = g.files, no_collection = g.no_collection }
                break
            end
        end
    end
    if st.drill and st.drill.case then self:drillCase(st.drill.case, st.drill.name, st.drill.from) end
    -- A selection left over from Library's Files tab does not carry over to a
    -- fresh Home (a rebuild of the same shelf passes its state and keeps it).
    if not self.state and Clipboard.isSelecting() then Clipboard.exitSelect() end
    self:rebuild()
end

function LibraryShelf:readFilters(st)
    local saved = G_reader_settings:readSetting(FILTERS_KEY)
    saved = type(saved) == "table" and saved or {}
    for _i, field in ipairs(FILTER_FIELDS) do
        self[field] = {}
        local from = st[field] or saved[field]
        for chip, id in pairs(type(from) == "table" and from or {}) do
            if type(id) == "string" then self[field][chip] = id end
        end
    end
    -- (up to 1.1.9 a list of groups followed the order and the status of the books that are inside)
    if not (st.group_orders or saved.group_orders) then
        for chip in pairs(GROUP_CHIPS) do
            self.group_orders[chip] = self.views[chip] or self.alphas[chip]
            self.group_states[chip], self.statuses[chip] = GroupOrder.fromOld(self.statuses[chip]), nil
        end
    end
    -- (Recent had a status to choose, one at a time: now it is one of its parts)
    local old = self.statuses.recents
    self.statuses.recents = nil
    if old and old ~= "unread" and not self.shown.recents then self.shown.recents = old end
end

function LibraryShelf:saveFilters()
    local out = {}
    for _i, field in ipairs(FILTER_FIELDS) do
        out[field] = {}
        for chip, id in pairs(self[field]) do out[field][chip] = id end
    end
    G_reader_settings:saveSetting(FILTERS_KEY, out)
end

function LibraryShelf:getState()
    local drill, parent = self.drill, nil
    if drill and drill.case and drill.parent then parent = { kind = drill.parent.kind, name = drill.parent.name } end
    return {
        tab = self.tab, views = self.views, alphas = self.alphas, langs = self.langs,
        statuses = self.statuses, kinds = self.kinds, shown = self.shown,
        group_orders = self.group_orders, group_states = self.group_states,
        page = self.page, path = self.path, loose = self.loose, home_page = self.home_page, back_pages = self.back_pages,
        drill = drill and { kind = drill.kind, name = drill.name, case = drill.case, from = drill.from, parent = parent } or nil,
    }
end

function LibraryShelf:getSize()
    return Geom:new{ w = self.width, h = self.height }
end

function LibraryShelf:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self.width, h = self.height }
    if self.child then self.child:paintTo(bb, x, y) end
    -- Touch zones are registered after painting, when the real positions exist.
    if self.needs_tap_registration then
        self.needs_tap_registration = false
        self:registerTaps()
    end
end

function LibraryShelf:free()
    if self.child and self.child.free then self.child:free() end
end

-- ── What each tab shows ────────────────────────────────────────────────────
-- Groups of books for the Series, Authors, Collections and Genres tabs, in no
-- order (viewGroups gives them one).
function LibraryShelf:computeGroups(kind)
    if self.groups_cache[kind] then return self.groups_cache[kind] end
    local map, list = {}, {}
    local function ensure(name)
        local g = map[name]
        if not g then
            g = { name = name, files = {} }
            map[name] = g
            list[#list + 1] = g
        end
        return g
    end
    local function add(name, file)
        local g = ensure(name)
        g.files[#g.files + 1] = file
    end
    -- Names that differ only in capitals are one group, called as the first of them.
    local by_key = {}
    local function addAny(name, file)
        local key = Names.lower(name)
        by_key[key] = by_key[key] or name
        add(by_key[key], file)
    end
    if kind == "collections" then
        local ok, rc = pcall(require, "readcollection")
        if ok and rc then
            if not rc.coll and rc._read then pcall(rc._read, rc) end
            for name, coll in pairs(rc.coll or {}) do
                -- Favorites / To be read can be hidden (Settings > Home > Tabs > Collections).
                if type(coll) == "table" and not Chips.collectionHidden(rc, name) then
                    -- listed even with no books yet (as in the Library), so a new
                    -- or still empty To be read / Favorites is not missing
                    ensure(tostring(name))
                    for file in pairs(coll) do
                        if type(file) == "string" and lfs.attributes(file, "mode") == "file" then
                            add(tostring(name), file)
                        end
                    end
                end
            end
            -- "Uncollected": the books that are in no collection (it goes
            -- when they all are in one; Settings > Home > Tabs > Collections).
            if Chips.collectionShown(Chips.NO_COLLECTION) then
                local label = _("Uncollected")
                for _i, file in ipairs(Chips.filesWithoutCollection(rc, self.files)) do
                    add(label, file)
                end
                if map[label] then map[label].no_collection = true end
            end
        end
    elseif kind == "genres" then
        -- A book with several keywords stands in each of its genres.
        for _i, file in ipairs(self.files or {}) do
            for _j, name in ipairs(Genres.of(file)) do addAny(name, file) end
        end
    else
        for _i, file in ipairs(self.files or {}) do
            local m = readMeta(file)
            if kind == "series" then
                if m.series then addAny(m.series, file) end
            else
                addAny(m.authors[1] or UNKNOWN_AUTHOR, file)
            end
        end
    end
    local less = memberLess(kind)
    for _i, g in ipairs(list) do table.sort(g.files, less) end
    self.groups_cache[kind] = list
    return list
end

-- Returns "books" with a list of files, or "groups" with a list of groups.
-- The folder Home starts in, and never leaves: KOReader's home folder.
function LibraryShelf:rootDir()
    local root = G_reader_settings and G_reader_settings:readSetting("home_dir") or ""
    if #root > 1 then root = root:gsub("/+$", "") end
    if root == "/" then root = "" end
    return root
end

local function baseName(path)
    return path:match("([^/]+)$") or path
end

-- What the Home chip shows: one of the pages of home_pages.lua or, while books are being selected or are waiting to be pasted,
-- the "files": then every folder is there, one inside the other, and the books of each.
function LibraryShelf:homePage()
    if Clipboard.isSelecting() or Clipboard.hasBoard() then return "files" end
    return LuminaPrefs.choice("home_folders")
end

-- After a change of page: only the folders can be open at another place than their start, and what is on the first page of one
-- is not on the same page of another.
function LibraryShelf:followHomePage()
    local page, root = self:homePage(), self:rootDir()
    local at_start = not self.loose and (self.path == nil or self.path == root)
    if page ~= "files" and page ~= "folders" and not at_start then
        self.path, self.loose, at_start = root, nil, true
        self.page = 1
    end
    if self.home_page and self.home_page ~= page and at_start then self.page = 1 end
    self.home_page = page
end

-- The current folder's subfolders and books, from the library scan (so only
-- folders that hold books appear, and nothing is read from disk here).
function LibraryShelf:computeFolder()
    self:followHomePage()
    local root = self:rootDir()
    local path = self.path
    if not path or path:sub(1, #root) ~= root then path = root end
    self.path = path
    local prefix = path .. "/"
    local folders, by_name, books, all = {}, {}, {}, {}
    for _i, file in ipairs(self.files or {}) do
        if file:sub(1, #prefix) == prefix then
            all[#all + 1] = file
            local seg = file:sub(#prefix + 1):match("^([^/]+)/")
            if seg then
                local f = by_name[seg]
                if not f then
                    f = { name = seg, path = prefix .. seg, files = {} }
                    by_name[seg] = f
                    folders[#folders + 1] = f
                end
                f.files[#f.files + 1] = file
            else
                books[#books + 1] = file
            end
        end
    end
    if self:homePage() ~= "files" then
        -- (with the folder its books are in, when there is only that one inside, and the books by volume)
        folders = Folders.split(path, self.files or {}, function(file) return readMeta(file).series_index end)
    end
    table.sort(folders, function(a, b) return Alphabet.key(a.name) < Alphabet.key(b.name) end)
    folders = Pins.first(folders, "files", function(folder) return folder.path end)
    table.sort(books, function(a, b)
        local fa, fb = Alphabet.key(baseName(a)), Alphabet.key(baseName(b))
        if fa ~= fb then return fa < fb end
        return a < b
    end)
    if self.loose then folders, all = {}, books end
    self.folder_files = all
    return { folders = folders, books = books }
end

-- Last time each book was opened, from KOReader's reading history.
local function lastOpened()
    local when = {}
    for _i, h in ipairs(ReadHistory.hist or {}) do
        if h.file and (when[h.file] or 0) < (h.time or 0) then when[h.file] = h.time or 0 end
    end
    return when
end

-- Recent: the books you opened, most recently opened first.
function LibraryShelf:recentFiles()
    local when, list = lastOpened(), {}
    for file in pairs(when) do
        if lfs.attributes(file, "mode") == "file" then list[#list + 1] = file end
    end
    table.sort(list, function(a, b)
        if when[a] ~= when[b] then return when[a] > when[b] end
        return a < b
    end)
    for i = #list, MAX_RECENT + 1, -1 do list[i] = nil end
    return list
end

-- The Recent chip: the books you opened, the last one first. When that one is finished and its
-- series goes on, the next volume comes right after it (self.next_file: it is marked "Up next").
function LibraryShelf:recentsList()
    self.next_file = nil
    local files = self:recentFiles()
    if self.view or self.alpha then return self:viewFiles(files, true) end
    if self.lang or self.status or self.kind then return self:filtered(files) end
    local data = self.home and self.home.data
    local next_file = data and data.next_book and data.next_book.file
    -- (its part of Recent is not there: a book that was on hold stays in its own)
    if self.parts and not self.parts.reading then return files end
    -- (it is on the Home tab already)
    if next_file and self:chipOn("folders") and HomePages.shows(self, next_file) then return files end
    if next_file and #files > 0 then
        for i = #files, 2, -1 do
            if files[i] == next_file then table.remove(files, i) end
        end
        table.insert(files, 2, next_file)
        self.next_file = next_file
    end
    return files
end

-- The same in parts (see recent_parts.lua). The next volume, when it is there, starts what is being read.
function LibraryShelf:recentParts(files)
    local up_next = self.next_file
    local opened = {}
    for _i, file in ipairs(files) do if file ~= up_next then opened[#opened + 1] = file end end
    if up_next then table.insert(opened, 1, up_next) end
    return RecentParts.split(opened, self.parts)
end

function LibraryShelf:isNext(file)
    return self.tab == "recents" and self.next_file ~= nil and file == self.next_file
end

-- ── Sort / alphabetical / language ─────────────────────────────────────────
-- Four independent choices that combine: reading status and language (they
-- narrow the list first), Sort (Recent, Oldest, ...) and an alphabetical order
-- (A-Z / Z-A). Sort orders what is left; the alphabetical order breaks the
-- ties of Sort, or orders the list by itself when no Sort is chosen.
local function titleKey(file)
    return Alphabet.key(readMeta(file).title)
end

-- True when file a goes before file b in the chosen alphabetical order.
function LibraryShelf:alphaLess(a, b)
    local ta, tb = titleKey(a), titleKey(b)
    if ta ~= tb then
        if self.alpha == "za" then return ta > tb end
        return ta < tb
    end
    return a < b
end

-- Tie-breaker between two books: alphabetical if chosen, else by path.
function LibraryShelf:tie(a, b)
    if self.alpha then return self:alphaLess(a, b) end
    return a < b
end

-- True when a book passes the language and reading status filters.
function LibraryShelf:keepFile(file)
    if self.lang and BookLang.of(file) ~= self.lang then return false end
    if self.kind and BookType.of(file) ~= self.kind then return false end
    if self.status and MyBooksData.statusOf(file) ~= self.status then return false end
    return true
end

-- Keeps only the books that pass the filters (all of them when none is on).
function LibraryShelf:filtered(files)
    if not (self.lang or self.status or self.kind) then return files end
    local out = {}
    for _i, file in ipairs(files) do
        if self:keepFile(file) then out[#out + 1] = file end
    end
    return out
end

-- The distinct languages of the library, sorted (e.g. { "EN", "ES" }).
function LibraryShelf:languages()
    return BookLang.languages(self.files)
end

-- The kinds of file the library has (books, graphic novels, documents), for
-- the Type filter.
function LibraryShelf:kindsOfFiles()
    return BookType.available(self.files)
end

-- The four views (Recent, Oldest, Newest added, Oldest added), applied to any
-- list of books: Library, a folder chip, a series, author or collection.
-- With no view picked, the list keeps its own order (Library and folder chips:
-- newest file first). Recent only lists books that were opened.
-- Modification time of every book, from the library scan (which already has
-- them, newest first), kept for this shelf. Sorting by "added" used to stat
-- every book again on each chip change.
function LibraryShelf:fileStamps()
    if not self.stamps then
        local map = {}
        local ok, books = pcall(LuminaLibrary.scan)
        if ok and type(books) == "table" then
            for _i, b in ipairs(books) do
                if b.file then map[b.file] = b.mtime or 0 end
            end
        end
        self.stamps = map
    end
    return self.stamps
end

function LibraryShelf:viewFiles(files, keep_all)
    local view = self.view
    files = self:filtered(files)
    local list = {}
    if view == "recent" or view == "oldest" then
        local when = lastOpened()
        for _i, file in ipairs(files) do
            -- keep_all (inside a folder or series): books never opened stay, last
            if keep_all or view == "oldest" or (when[file] or 0) > 0 then list[#list + 1] = file end
        end
        table.sort(list, function(a, b)
            local ta, tb = when[a] or 0, when[b] or 0
            if ta ~= tb then
                if view == "recent" then return ta > tb end
                return ta < tb
            end
            return self:tie(a, b)
        end)
        if view == "recent" and not keep_all then
            for i = #list, MAX_RECENT + 1, -1 do list[i] = nil end
        end
        return list
    end
    local stamp = {}
    local known = self:fileStamps()
    for _i, file in ipairs(files) do
        list[#list + 1] = file
        stamp[file] = known[file] or lfs.attributes(file, "modification") or 0
    end
    -- Only an alphabetical order chosen (no Sort): the list is just A-Z / Z-A.
    if not view and self.alpha then
        table.sort(list, function(a, b) return self:alphaLess(a, b) end)
        return list
    end
    local newest_first = (view ~= "added_oldest")
    table.sort(list, function(a, b)
        if stamp[a] ~= stamp[b] then
            if newest_first then return stamp[a] > stamp[b] end
            return stamp[a] < stamp[b]
        end
        return self:tie(a, b)
    end)
    return list
end

-- Books inside a folder, series, author or collection: with no view picked
-- they keep their own order; with one, all of them are re-sorted.
function LibraryShelf:ordered(files)
    if not (self.view or self.alpha or self.lang or self.status or self.kind) then return files end
    return self:viewFiles(files, true)
end

-- The order of the list of groups that is open: the ones read last first, unless another was chosen.
function LibraryShelf:groupOrder()
    return self.group_orders[self:locKey()] or "recent"
end

-- The groups to show, in their order. A language or a type keeps the ones that have at least one book of it, and a state looks
-- only at those books.
function LibraryShelf:viewGroups(groups)
    local list, files = {}, {}
    for _i, g in ipairs(groups) do
        files[g] = self:filtered(g.files)
        if #files[g] > 0 or files[g] == g.files then list[#list + 1] = g end
    end
    return GroupOrder.arrange(list, self:groupOrder(), self.group_state, function(g)
        return { name = shownName(g.name, self.tab), books = files[g],
            last = g.no_collection or (self.tab == "authors" and g.name == UNKNOWN_AUTHOR) }
    end)
end

-- The books under a folder, at any depth (for a folder chip).
function LibraryShelf:filesUnder(path)
    local prefix = (path == "") and "/" or (path .. "/")
    local out = {}
    for _i, file in ipairs(self.files or {}) do
        if file:sub(1, #prefix) == prefix then out[#out + 1] = file end
    end
    return out
end

-- The books of KOReader's Favorites or To be read collection (kind is
-- "favorites" or "tbr"). Books outside the home folder are kept too.
-- `own_name` is given for a collection chip: the books of that collection.
function LibraryShelf:collectionFiles(kind, own_name)
    local files = {}
    local ok, rc = pcall(require, "readcollection")
    if not (ok and rc) then return files end
    if not rc.coll and rc._read then pcall(rc._read, rc) end
    local name = own_name or Chips.collectionKey(rc, kind)
    -- the To be read chip is on and there is no such collection yet: make it,
    -- so the books can be put in it
    if not name and kind == "tbr" then name = Chips.ensureTbr() end
    local coll = name and rc.coll and rc.coll[name]
    if type(coll) == "table" then
        for file, item in pairs(coll) do
            local path = type(item) == "table" and item.file or file
            if type(path) == "string" and lfs.attributes(path, "mode") == "file" then
                files[#files + 1] = path
            end
        end
    end
    return files
end

function LibraryShelf:chipOn(id)
    for _i, c in ipairs(self.chips or {}) do
        if c.id == id then return true end
    end
    return false
end

-- ── The case of a series ───────────────────────────────────────────────────
-- (see data/series_case.lua) Not in the lists whose order or whose books are the point of them: Recent, a series, a
-- collection that is open (its books are chosen and taken out there) and the folders of the Home chip.
function LibraryShelf:hasCases()
    if self.tab == "recents" or self.tab == "folders" or self.tab == "actions" or self.tab == "series" or self.tab == "collections" then
        return false
    end
    if self.tab == "authors" or self.tab == "genres" then return self.drill ~= nil and not self.drill.case end
    return self.drill == nil
end

local function seriesOf(file)
    local m = readMeta(file)
    return m.series, m.series_index
end

-- Opens one: its books are the ones it has in the list that is open now, read again every time (see computeItems).
-- `from`: the page Back goes to.
function LibraryShelf:drillCase(case, name, from)
    self.drill = { kind = "series", case = case, name = name, files = {}, from = from, parent = self.drill }
end

-- What a card is pinned as (see data/pins.lua): its kind and its name; nil for what cannot be (the books with no author, in no
-- collection or in no folder).
function LibraryShelf:pinOf(item)
    if item.path then return "files", item.path end
    if item.case then return "series", item.name end
    if item.loose or item.no_collection or (self.tab == "authors" and item.name == UNKNOWN_AUTHOR) then return nil end
    return self.tab, tostring(item.name)
end

function LibraryShelf:isPinned(item)
    local kind, name = self:pinOf(item)
    return kind ~= nil and Pins.has(kind, name)
end

-- The books of a list with the ones of a series in its case, when that is chosen (see data/series_case.lua).
function LibraryShelf:withCases(kind, items)
    if kind ~= "books" or not SeriesCase.on() or not self:hasCases() or layoutFor(self:layoutKey()) == "list" then return items end
    return Pins.first(SeriesCase.gather(items, seriesOf), "series", function(item) return type(item) == "table" and item.name or nil end)
end

function LibraryShelf:computeItems()
    if self.drill and self.drill.case then
        local drill = self.drill
        self.drill = drill.parent
        local _kind, files = self:computeItems()
        self.drill = drill
        drill.files = SeriesCase.members(files, drill.case, seriesOf)
        return "books", drill.files
    end
    if self.tab == "actions" then
        return "actions", CustomActions.forChip("actions")
    end
    if self.tab == "folders" and not self.drill then
        local content = self:computeFolder()
        -- Folders stay first, as they are; the books after them follow the view.
        content.books = self:ordered(content.books)
        return "mixed", content
    end
    if self.drill then return "books", self:ordered(self.drill.files) end
    if self.tab == "series" or self.tab == "authors" or self.tab == "collections" or self.tab == "genres" then
        return "groups", Pins.first(self:viewGroups(self:computeGroups(self.tab)), self.tab, function(group)
            local _kind, name = self:pinOf(group)
            return name
        end)
    end
    if self.tab == "recents" then
        local files = self:recentsList()
        if not self.parts then return "books", files end
        return "parts", self:recentParts(files)
    end
    if self.tab == "favorites" or self.tab == "tbr" then
        -- (the reader's queue, in its order: only the first ones are on the Home tab)
        if self.tab == "tbr" and Queue.on() and not (self.view or self.alpha) then return "books", self:filtered(Queue.files()) end
        return "books", self:viewFiles(self:collectionFiles(self.tab))
    end
    local custom = customPath(self.tab)
    if custom then
        return "books", self:viewFiles(self:filesUnder(custom))
    end
    local own_collection = customCollection(self.tab)
    if own_collection then
        return "books", self:viewFiles(self:collectionFiles(nil, own_collection))
    end
    -- Library: the whole library
    return "books", self:viewFiles(self.files or {})
end

-- ── Navigation ─────────────────────────────────────────────────────────────
function LibraryShelf:setTab(id)
    -- The selection survives only a tap on Home (Files) while already on it.
    if id ~= "folders" or self.tab ~= "folders" then Clipboard.exitSelect() end
    self.tab, self.drill, self.page, self.path, self.loose = id, nil, 1, nil, nil
    G_reader_settings:saveSetting(TAB_KEY, id)
    self.back_pages = {}
    self:rebuild()
end

-- ── Selection mode ─────────────────────────────────────────────────────────
-- The Home chip (the file browser) and an open collection have what the
-- Library's Files tab and a collection of its Collections tab have: Select,
-- copy / move / delete, Paste here, New Folder, Move to <folder>, Add to
-- <collection>. The work is done by the Library's own methods
-- (mybooks_files.lua, mybooks_collections.lua), see libraryHost.

-- The folders of the Home chip (not inside a series, author...).
function LibraryShelf:inFiles()
    return self.tab == "folders" and not self.drill
end

-- Are there folders in the folder that is open? (Without them its books are shown, whatever is chosen.)
function LibraryShelf:hasFolders()
    local prefix = (self.path or self:rootDir()) .. "/"
    for _i, file in ipairs(self.files or {}) do
        if file:sub(1, #prefix) == prefix and file:find("/", #prefix + 1, true) then return true end
    end
    return false
end

-- The status, the kind and the language chosen inside a folder of the Home chip are for that folder, while it is open. Kept, they
-- left the next ones with no books, and the page of the folders, where they are not to be seen, had no way to take them off.
function LibraryShelf:showWhole()
    if not (self.statuses.folders or self.kinds.folders or self.langs.folders) then return end
    self.statuses.folders, self.kinds.folders, self.langs.folders = nil, nil, nil
    self:saveFilters()
end

-- The Home chip is at its start, with one of its pages (see home_pages.lua) and not inside a folder.
function LibraryShelf:onHomePage()
    return self:inFiles() and not self.loose and (self.path == nil or self.path == self:rootDir()) and self:homePage() ~= "files"
end

-- Inside a real collection of the Collections chip. "Uncollected" is not one.
function LibraryShelf:inCollection()
    return self.tab == "collections" and self.drill ~= nil and not self.drill.no_collection
end

-- Inside "Uncollected" (the books in no collection): it has Select too, to
-- add several books to collections at once.
function LibraryShelf:inUncollected()
    return self.tab == "collections" and self.drill ~= nil and self.drill.no_collection == true
end

function LibraryShelf:selecting()
    return (self:inFiles() or self:inCollection() or self:inUncollected()) and Clipboard.isSelecting()
end

function LibraryShelf:toggleSelect(file)
    Clipboard.toggle(file)
    self:rebuild()
end

function LibraryShelf:exitSelect()
    Clipboard.exitSelect()
    self:rebuild()
end

-- The books Select all ticks: every book of the open folder or collection
-- (with the status / language filters of the chip), as a list of { file }.
function LibraryShelf:selectableList()
    local files = {}
    if self:inCollection() or self:inUncollected() then
        files = self:ordered(self.drill.files)
    elseif self:inFiles() then
        files = self:ordered(self:computeFolder().books)
    end
    local out = {}
    for _i, file in ipairs(files) do out[#out + 1] = { file = file } end
    return out
end

-- Recent, Oldest and the Added views are views of Library, not chips of their own: they share
-- Library's layout, so switching between any of them or none never
-- changes Grid / List.
function LibraryShelf:layoutKey()
    return self.tab
end

-- The view belongs to the chip: every folder, series or author opened inside
-- it shows the same order, and changing it anywhere changes it for the chip.
function LibraryShelf:locKey()
    return self.tab
end

-- The list of authors, series, collections or genres, with none of them open.
function LibraryShelf:showsGroups()
    return GROUP_CHIPS[self.tab] == true and not self.drill
end

-- self.view is the view of the chip being shown. A list of groups has an order and a state of its own (see
-- data/group_order.lua): the ones of the books wait for a group to be opened.
function LibraryShelf:syncView()
    local key, groups = self:locKey(), self:showsGroups()
    self.view  = not groups and self.views[key] or nil
    self.alpha = not groups and self.alphas[key] or nil
    self.lang  = self.langs[key]
    self.status = not groups and self.statuses[key] or nil
    self.group_state = groups and self.group_states[key] or nil
    self.kind  = self.kinds[key]
    self.parts = key == "recents" and RecentParts.read(self.shown[key]) or nil
end

-- One of the parts of Recent was turned on or off.
function LibraryShelf:setPart(id, on)
    local set = RecentParts.read(self.shown.recents) or {}
    set[id] = on or nil
    self.shown.recents = RecentParts.write(set)
    self.page = 1
    self:saveFilters()
    self:rebuild()
end

-- One order at a time: view (Recent, Oldest...) or alpha ("az", "za"), or none.
-- Which order a list of books is in when none was chosen; nil when it is one of its own (a folder, a series, the queue).
function LibraryShelf:usualOrder()
    if self.drill then return self.drill.kind ~= "series" and "az" or nil end
    if self.tab == "recents" then return "recent" end
    if self.tab == "folders" or self.tab == "tbr" and Queue.on() then return nil end
    return "added_newest"
end

function LibraryShelf:setOrder(view, alpha)
    local key = self:locKey()
    self.views[key], self.alphas[key] = view, alpha
    self.page = 1
    self:saveFilters()
    self:rebuild()
end

-- The same for a list of groups, which is always in one of them.
function LibraryShelf:setGroupOrder(id)
    self.group_orders[self:locKey()] = id
    self.page = 1
    self:saveFilters()
    self:rebuild()
end

function LibraryShelf:setGroupState(id)
    self.group_states[self:locKey()] = id  -- nil (the chosen one tapped again): every group
    self.page = 1
    self:saveFilters()
    self:rebuild()
end

function LibraryShelf:setLang(id)
    self.langs[self:locKey()] = id
    self.page = 1
    self:saveFilters()
    self:rebuild()
end

function LibraryShelf:setKind(id)
    self.kinds[self:locKey()] = id  -- nil (the chosen one tapped again): every type
    self.page = 1
    self:saveFilters()
    self:rebuild()
end

-- "Clear" of the filters: no status, type or language for the open chip; one rebuild for all of it.
function LibraryShelf:clearFilters()
    local key = self:locKey()
    self.statuses[key], self.kinds[key], self.langs[key] = nil, nil, nil
    if self:showsGroups() then self.group_states[key] = nil end
    self.page = 1
    self:saveFilters()
    self:rebuild()
end

function LibraryShelf:setStatus(id)
    self.statuses[self:locKey()] = id  -- nil (the chosen one tapped again): every book
    self.page = 1
    self:saveFilters()
    self:rebuild()
end

function LibraryShelf:openGroup(group)
    if group.case then
        self:drillCase(group.case, group.name, self.page)
        self.page = 1
        self:rebuild()
        return
    end
    self.back_pages[self.path or ""] = self.page
    if group.loose or group.path then self:showWhole() end
    if group.loose then  -- (the card of the books that are in no folder)
        self.loose, self.page = true, 1
    elseif group.path then  -- a folder (the selection goes on inside it)
        self.path, self.page = group.path, 1
        if self:homePage() ~= "files" then self.path = Folders.through(group.path, self.files or {}) end
    else
        Clipboard.exitSelect()
        self.drill = { kind = self.tab, name = group.name, files = group.files, no_collection = group.no_collection }
        self.page = 1
    end
    self:rebuild()
end

-- True while there is a step back to take (the Back row is on show): inside a
-- series / author / collection, or in a folder under the home folder.
function LibraryShelf:canGoBack()
    return self.place ~= nil
end

-- One step back: out of a series / author, or up one folder, but never above
-- the home folder.
function LibraryShelf:goBack()
    if self.drill and self.drill.case then
        self.page, self.drill = self.drill.from or 1, self.drill.parent
        self:rebuild()
        return
    end
    if self.drill then
        Clipboard.exitSelect()
        self.drill = nil
    elseif self.loose then
        self.loose = nil
    elseif self.tab == "folders" and self.path then
        local root = self:rootDir()
        local parent = self.path:match("^(.*)/[^/]+$")
        if not parent or #parent < #root then parent = root end
        if self:homePage() ~= "files" then parent = Folders.up(root, self.path, self.files or {}) end
        self.path = parent
    end
    self.page = self.back_pages[self.path or ""] or 1
    self:rebuild()
end

-- What Home shows, or nothing to choose: only on its tab, with folders.
function LibraryShelf:homeChoice()
    if not (self:inFiles() and self:homePage() ~= "files") then return nil end
    local options = {}
    for i, id in ipairs(HomePages.IDS) do options[i] = { id = id, label = HomePages.name(id), icon = HomePages.icon(id) } end
    return {
        icon = "home", name = _("Show"), options = options, selected = LuminaPrefs.choice("home_folders"),
        on_pick = function(id)
            -- (from its start, also when a folder is open)
            self.path, self.loose, self.page = nil, nil, 1
            HomePages.set(self, id)
        end,
    }
end

-- The adjust button opens the sheet of the open chip (view_sheet.lua, the same as in the Library): Grid / List and the
-- format of the list, which are the chip's own; how it is sorted and filtered; and a button that gives its view to all.
function LibraryShelf:openLayoutMenu(_anchor)
    local key, title = self:layoutKey(), nil
    for _i, c in ipairs(Chips.list()) do if c.id == self.tab then title = c.label end end
    local function pickLayout(id)
        setLayout(key, id)
        self.page = 1
        self:rebuild()
    end
    if self.tab == "actions" then
        -- Actions are not books: only Grid / List apply to them.
        ViewSheet.show{ title = title, layout = { selected = layoutFor(key), on_pick = pickLayout } }
        return
    end
    -- (only the shelf changed: Home does not have to be built again for it)
    local function shelfOnly()
        self.page = 1
        self:rebuild()
        if self.home then self.home.shelf_sig = LuminaPrefs.shelfSignature() end
    end
    local function formats() return not self:onHomePage() or self:homePage() == "folders" end
    local function view()
        local value = layoutFor(key)
        return value, value == "list" and formats() and BookRow.look(key) or nil
    end
    local before      -- how every chip was, for Undo
    local groups = self:showsGroups()
    local order = groups and self:groupOrder()
    local by_name = order == "az" or order == "za"
    local has_cases = self:hasCases() or (self.drill ~= nil and self.drill.case ~= nil)
    ViewSheet.show{
        title = title,
        on_clear = function() self:clearFilters() end,
        -- (the pages of Home have their own order and their own books, but the folders when there are none: then, all of them)
        arranges = function() return not self:onHomePage() or self:homePage() == "folders" and not self:hasFolders() end,
        layout = {
            selected = layoutFor(key), on_pick = pickLayout,
            format = {
                selected = BookRow.look(key), applies = formats,
                on_pick = function(id)
                    LuminaPrefs.setListLooks({ [key] = id })
                    shelfOnly()
                end,
            },
            timeline = LuminaPrefs.canHaveTimeline(key) and {
                on = LuminaPrefs.timeline(key), applies = function() return self:showsFolder() end,
                on_pick = function(on)
                    LuminaPrefs.setTimeline(key, on)
                    shelfOnly()
                end,
            } or nil,
            case = has_cases and {
                on = LuminaPrefs.get("series_case") == true,
                on_pick = function(on)
                    LuminaPrefs.set("series_case", on)
                    shelfOnly()
                end,
            } or nil,
            folders = self:homeChoice(),
            all = {
                state = function() return allLike(view()) and "same" or "other" end,
                apply = function()
                    before = { layouts = {}, looks = LuminaPrefs.get("list_looks") }
                    for _i, id in ipairs(bookChips()) do before.layouts[id] = layoutFor(id) end
                    local count = putInAll(view())
                    if self.home then self.home.shelf_sig = LuminaPrefs.shelfSignature() end
                    return count
                end,
                undo = function()
                    for id, value in pairs(before.layouts) do setLayout(id, value) end
                    LuminaPrefs.set("list_looks", before.looks)
                    shelfOnly()
                end,
            },
        },
        state  = groups and { selected = self.group_state, on_pick = function(id) self:setGroupState(id) end } or nil,
        status = not groups and self.tab ~= "recents" and { selected = self.status, on_pick = function(id) self:setStatus(id) end } or nil,
        parts  = self.tab == "recents" and {
            selected = RecentParts.read(self.shown.recents) or {}, on_pick = function(id, on) self:setPart(id, on) end,
        } or nil,
        kind   = { list = self:kindsOfFiles(), selected = self.kind, on_pick = function(id) self:setKind(id) end },
        sort   = groups and { selected = not by_name and order or nil, groups = true } or { selected = self.view },
        alpha  = groups and { selected = by_name and order or nil, always = true } or { selected = self.alpha },
        usual  = not groups and self:usualOrder() or nil,
        on_order = function(sort, alpha)
            if groups then self:setGroupOrder(sort or alpha) else self:setOrder(sort, alpha) end
        end,
        lang   = {
            list = self:languages(), selected = self.lang,
            on_pick = function(id) self:setLang(id) end,
        },
    }
end

function LibraryShelf:nextPage()
    if self.page < self.total_pages then
        self.page = self.page + 1
        self:rebuild()
    end
end

function LibraryShelf:prevPage()
    if self.page > 1 then
        self.page = self.page - 1
        self:rebuild()
    end
end

function LibraryShelf:goToPage(page)
    page = math.max(1, math.min(self.total_pages or 1, page))
    if page == self.page then return end
    self.page = page
    self:rebuild()
end

-- ── Pages ──────────────────────────────────────────────────────────────────
-- "< 1 of 2 >" in the middle of the bottom bar, between its two tabs (home.lua draws it
-- there: self.pager); nothing with a single page. The arrow with nowhere to go is light
-- grey. A swipe up or down on the books turns the page too (see home.lua).
-- With the tabs away and something open on a single page, how many of its books were read is there.
function LibraryShelf:buildPager()
    if self.pager then self.pager:free() end
    self.pager, self.pager_w = nil, nil
    local pages = self.total_pages or 1
    if not self.pager_spot then return end
    if pages <= 1 then
        if self.tabs_away and self.place then
            self.pager = CenterContainer:new{ dimen = self.pager_spot:copy(), LuminaWidgets.fitText(self.place.words, { 14, 13, 12 },
                2 * (Screen:getWidth() / 2 - LuminaNav.buttonSpot().x - U(BUTTON_DP) / 2 - U(6)), { fgcolor = LuminaWidgets.subtitleColor() }) }
        end
        return
    end
    local function arrow(name, on)
        local icon = iconWidget(name, U(22), BLACK)
        return on and icon or LuminaWidgets.faded(icon, U(5))
    end
    local row = HorizontalGroup:new{
        align = "center",
        arrow("chevron-left", self.page > 1),
        HorizontalSpan:new{ width = U(4) },
        TextWidget:new{ text = string.format(_("%d of %d"), self.page, pages), face = LuminaWidgets.face(14) },
        HorizontalSpan:new{ width = U(4) },
        arrow("chevron-right", self.page < pages),
    }
    self.pager_w = row:getSize().w
    self.pager = CenterContainer:new{ dimen = self.pager_spot:copy(), row }
end

-- The area a finger can touch to turn the page, in screen coordinates: wider than the
-- arrows and as tall as the bottom bar.
-- nil with a single page (or before the first draw).
function LibraryShelf:pagerRect()
    local s = self.pager_spot
    if not (s and self.pager_w) then return nil end
    local w = self.pager_w + 2 * U(20)
    return Geom:new{ x = s.x + math.floor((s.w - w) / 2), y = s.y, w = w, h = s.h }
end

-- A tap there: the left half goes back a page, the right half forward. False when
-- the tap was somewhere else. The bottom bar asks it first (see nav.lua).
function LibraryShelf:pagerTap(ges)
    local r = self:pagerRect()
    if not (r and ges and ges.pos and ges.pos:intersectWith(r)) then return false end
    self:goToPage(self.page + (ges.pos.x < r.x + r.w / 2 and -1 or 1))
    return true
end

-- ── The button of the bottom bar ───────────────────────────────────────────
-- With the tabs away, the black button of Home (nav.lua) belongs to the shelf, and home.lua draws it with the pages:
--
--   ( home  Recent  ^ )          the open tab: a tap opens the card with the others, Sort & Filter and More options
--   (<) ( book  Classics  ^ )    something is open inside it: before the button, a round one that goes back
--   (x) ( pen  3 books  ^ )      selection mode: the menu of the selected books, and the round one ends it
--
-- A number in its corner: how many filters are on. With books waiting to be pasted, the icon is a clipboard.
-- self.button: { rect, before (the rect of the round one, or nil), parts }, in screen coordinates.

function LibraryShelf:tabLabel()
    for _i, c in ipairs(self.chips) do
        if c.id == self.tab then return c.label end
    end
    return ""
end

function LibraryShelf:buildButton()
    for _i, p in ipairs(self.button and self.button.parts or {}) do p.widget:free() end
    self.button = nil
    if not self.tabs_away then return end
    local spot, selecting, place = LuminaNav.buttonSpot(), self:selecting(), self.place
    local name, text = "home-filled", self:tabLabel()
    if place then name, text = place.mark or TabsCard.icon(self.tab), place.title end
    if selecting then
        local n = Clipboard.count()
        name, text = "square-pen", n == 0 and _("Select") or n == 1 and _("1 book") or string.format(_("%d books"), n)
    elseif self:inFiles() and Clipboard.hasBoard() then
        name = "clipboard-paste"
    end
    local icon = iconWidget(name, U(20), BLACK)
    -- (a long page number, "123 of 417", takes a little from both its ends)
    local w = math.min(U(BUTTON_DP), 2 * (math.floor(Screen:getWidth() / 2) - math.ceil((self.pager_w or 0) / 2) - U(6) - spot.x))
    local x, h = spot.x - math.floor(w / 2), spot.h
    self.button = {
        rect = Geom:new{ x = x, y = spot.y, w = w, h = h },
        parts = { { x = x, y = spot.y, widget = LuminaNav.button{ icon = icon, text = text, w = w, up = true } } },
    }
    local filters = self:filterCount()
    if filters > 0 and not selecting then
        table.insert(self.button.parts, { x = x + w - U(18), y = spot.y - U(4), widget = FilterBadge.new(filters) })
    end
    if place or selecting then
        local round = Geom:new{ x = math.max(U(8), x - U(8) - h), y = spot.y, w = h, h = h }
        self.button.before = round
        table.insert(self.button.parts, { x = round.x, y = round.y, widget = TabsCard.round(selecting and "x" or "chevron-left", h) })
    end
end

function LibraryShelf:paintButton(bb, x, y)
    for _i, p in ipairs(self.button and self.button.parts or {}) do p.widget:paintTo(bb, x + p.x, y + p.y) end
end

-- A tap on the half of the bottom bar that is Home's.
function LibraryShelf:buttonTap(ges)
    local b = self.button
    if not b then return end
    if b.before and ges.pos.x < b.rect.x - U(4) then
        if self:selecting() then self:exitSelect() else self:goBack() end
    elseif self:selecting() then
        self:libraryHost():showSelectionMenu(b.rect)
    else
        self:openTabs()
    end
end

function LibraryShelf:openTabs()
    local b = self.button
    local from = b.before or Geom:new{ x = b.rect.x - U(8) - b.rect.h, y = b.rect.y, w = b.rect.h, h = b.rect.h }
    local tabs = {}
    for i, c in ipairs(self.chips) do
        tabs[i] = { text = c.label, icon = TabsCard.icon(c.id), on = c.id == self.tab, run = function() self:setTab(c.id) end }
    end
    local anchor = Geom:new{ x = math.max(U(8), from.x), y = from.y, w = b.rect.x + b.rect.w - from.x, h = b.rect.h }
    TabsCard:open{
        anchor = anchor, tabs = tabs,
        rows = {
            { text = _("Sort & Filter"), icon = "adjust", filters = self:filterCount(), run = function() self:openLayoutMenu(b.rect) end },
            { text = _("More options"), icon = self:inFiles() and Clipboard.hasBoard() and "square-plus" or "more",
                run = function() self:openMoreMenu(anchor) end },
        },
    }
end

-- The area the books are in (below the chips and the Back row), in screen
-- coordinates: a vertical swipe there turns the page.
function LibraryShelf:bodyRect()
    if not self.dimen then return nil end
    return Geom:new{
        x = self.dimen.x, y = self.dimen.y + self.grid_y,
        w = self.width, h = self.height - self.grid_y,
    }
end

-- ── Widgets ────────────────────────────────────────────────────────────────
function LibraryShelf:makeChip(label, selected, onClick, font_size, pad_l, pad_r)
    local chip = TabPill:new{
        text = label, selected = selected, size = font_size, height = self.chip_h, pad_l = pad_l, pad_r = pad_r,
    }
    return { widget = chip, width = chip.width, height = self.chip_h, onClick = onClick }
end

-- The buttons at the right end of the chips, left to right (`width` covers
-- all of them; each is { name, widget, width }). Move to <folder> and Add to
-- <collection> are rows of the More menu, not buttons:
--   every chip               adjust, more
--   selection mode           act (the Selection menu) and close (the X)
-- The more button becomes a square-plus while the clipboard holds something
-- to paste (Home chip), as in the Library's Files tab.
-- How many things chosen in Sort & Filter leave books out: the number on its icon. (In Recent, some of its parts are one.)
function LibraryShelf:filterCount()
    return FilterBadge.count(self.status, self.group_state, self.kind, self.lang, self.parts and not RecentParts.all(self.parts))
end

function LibraryShelf:buildAdjustButton()
    local buttons = {}
    local function add(name, icon)
        local is_last = (name == "more" or name == "close")
        local widget = FrameContainer:new{
            bordersize = 0, margin = 0,
            padding_left = U(6), padding_right = is_last and U(4) or U(6),
            padding_top = U(10), padding_bottom = U(10),
            icon,
        }
        buttons[#buttons + 1] = { name = name, widget = widget, width = widget:getSize().w }
    end
    if self:selecting() then
        add("act", iconWidget("square-pen", U(24), BLACK))
        add("close", LuminaWidgets.icon("close", U(24)))
    else
        add("adjust", FilterBadge.over(iconWidget("adjust", U(24)), U(24), self:filterCount()))
        if self:inFiles() and Clipboard.hasBoard() then
            add("more", iconWidget("square-plus", U(24)))
        else
            add("more", LuminaWidgets.customIcon("more", U(24), "appbar.menu"))
        end
    end
    local total = 0
    for _i, b in ipairs(buttons) do total = total + b.width end
    return { buttons = buttons, width = total }
end

-- The chips along the top. When they all fit they sit in one row, as before.
-- When they do not (even at the small size, closer together) they are split in pages: a
-- chevron right after the last chip of a page goes to the next page of
-- chips, and from the second page on a chevron left at the start goes back.
function LibraryShelf:buildChipBar()
    local adjust = self:buildAdjustButton()
    self.adjust = adjust
    self.chips = Chips.enabledList()
    self.chip_nav = {}
    local gap = self.chip_gap

    local right_w = adjust.width
    local avail = self.width - right_w - gap

    -- the chips at one size, `space` apart (the space is part of them: see tab_pill.lua)
    local function build(size, space)
        local all, total = {}, 0
        local half = math.floor(space / 2)
        for i, t in ipairs(self.chips) do
            local chip = self:makeChip(t.label, (self.tab == t.id), function() self:setTab(t.id) end, size,
                i > 1 and half or 0, i < #self.chips and half or 0)
            all[#all + 1] = chip
            total = total + chip.width
        end
        return all, total
    end

    local function finish(row, used)
        -- the action buttons sit at the right edge
        local fill = math.max(gap, self.width + self.edge_shift - used - adjust.width)
        row[#row + 1] = HorizontalSpan:new{ width = fill }
        for _i, b in ipairs(adjust.buttons) do row[#row + 1] = b.widget end
    end

    -- Inside a folder, series, author or collection: the Back row instead.
    local header = self.place and self:buildHeader(avail, self.place)
    if header then
        self.chip_pages = 1   -- no chips to swipe through
        local row = HorizontalGroup:new{ header }
        finish(row, header:getSize().w)
        return row, {}
    end

    -- Everything in one row, at the biggest size that fits.
    gap = 0
    local labels = {}
    for i, c in ipairs(self.chips) do labels[i] = c.label end
    local size, space = TabPill.fit(labels, avail, U(22), U(6))
    local all, total
    if size then all, total = build(size, space) end
    if not all then all, total = build(14, U(14)) end   -- too many for one row
    if total <= avail then
        self.chip_page = 1
        self.chip_pages = 1
        local row = HorizontalGroup:new{}
        for i, chip in ipairs(all) do
            if i > 1 then row[#row + 1] = HorizontalSpan:new{ width = gap } end
            row[#row + 1] = chip.widget
        end
        finish(row, total)
        return row, all
    end

    -- Pages (small size). Each page keeps room for the chevrons it needs.
    local function navButton(name)
        local btn = FrameContainer:new{
            bordersize = 0, margin = 0, padding = U(8), iconWidget(name, U(20), BLACK),
        }
        return { widget = btn, width = btn:getSize().w }
    end
    local prev_nav, next_nav = navButton("chevron-left"), navButton("chevron-right")
    local pages, i, n = {}, 1, #all
    while i <= n do
        local budget = avail - ((#pages > 0) and (prev_nav.width + gap) or 0)
        local need = 0
        for j = i, n do need = need + all[j].width + (j > i and gap or 0) end
        if need > budget then budget = budget - (next_nav.width + gap) end
        local from, used = i, 0
        while i <= n do
            local w = all[i].width + (i > from and gap or 0)
            if i > from and used + w > budget then break end
            used = used + w
            i = i + 1
        end
        pages[#pages + 1] = { from = from, to = i - 1 }
    end

    self.chip_pages = #pages

    -- Which page: the one asked for with a chevron or a swipe, else the one
    -- holding the chip that is open.
    local page = self.chip_page
    if not page or page > #pages then
        page = 1
        for idx, t in ipairs(self.chips) do
            if t.id == self.tab then
                for pi, pg in ipairs(pages) do
                    if idx >= pg.from and idx <= pg.to then page = pi end
                end
            end
        end
    end
    page = math.max(1, math.min(page, #pages))
    self.chip_page = page

    local row, visible, used = HorizontalGroup:new{}, {}, 0
    if page > 1 then
        row[#row + 1] = prev_nav.widget
        used = used + prev_nav.width + gap
        row[#row + 1] = HorizontalSpan:new{ width = gap }
        prev_nav.onClick = function() self.chip_page = page - 1; self:rebuild() end
        self.chip_nav.prev = prev_nav
    end
    local pg = pages[page]
    for idx = pg.from, pg.to do
        local chip = all[idx]
        if idx > pg.from then
            row[#row + 1] = HorizontalSpan:new{ width = gap }
            used = used + gap
        end
        row[#row + 1] = chip.widget
        used = used + chip.width
        visible[#visible + 1] = chip
    end
    if page < #pages then
        row[#row + 1] = HorizontalSpan:new{ width = gap }
        row[#row + 1] = next_nav.widget
        used = used + gap + next_nav.width
        next_nav.onClick = function() self.chip_page = page + 1; self:rebuild() end
        self.chip_nav.next = next_nav
    end
    finish(row, used)
    return row, visible
end

-- The band the chips sit in, in screen coordinates (nil before first draw, and when they are away).
function LibraryShelf:chipBarRect()
    if not self.dimen or self.tabs_away then return nil end
    return Geom:new{
        x = self.dimen.x, y = self.dimen.y,
        w = self.width, h = self.chip_pad + self.chip_h + self.chip_pad,
    }
end

-- A swipe that starts on the chips turns their page, like the chevrons: left
-- goes to the next page of chips, right to the previous one. Returns false
-- when the chips fit in one row (the swipe is then left to the shelf).
function LibraryShelf:swipeChips(direction)
    local pages = self.chip_pages or 1
    if pages <= 1 then return false end
    local page = self.chip_page or 1
    if direction == "west" and page < pages then
        self.chip_page = page + 1
    elseif direction == "east" and page > 1 then
        self.chip_page = page - 1
    else
        return true  -- already at that end: nothing to do, but not a shelf swipe
    end
    self:rebuild()
    return true
end

-- The books with no author, in no collection or in no folder are together only because of what they lack: they are nothing
-- to finish.
local function nothingToFinish(group, tab)
    return group.loose or group.no_collection or (tab == "authors" and group.name == UNKNOWN_AUTHOR)
end

-- What is open inside the tab, a series, an author, a collection or a folder, or nil: its `title`; `words`, how many books it has
-- and how many were read; its `mark` (the icon of a genre); and `trail`, the whole way to a folder.
function LibraryShelf:openPlace()
    local title, files, plain, trail
    if self.drill then
        title, files = shownName(self.drill.name, self.drill.kind), self.drill.files
        plain = nothingToFinish(self.drill, self.drill.kind)
    elseif self.tab == "folders" and self.loose then
        title, files, plain = _("Loose books"), self.folder_files or {}, true
    elseif self.tab == "folders" and self.path and self.path ~= self:rootDir() then
        title, files = flipArticle(baseName(self.path)), self.folder_files or {}
        trail = Folders.trail(self:rootDir(), self.path)
    else
        return nil
    end
    return {
        title = title, trail = trail, mark = self.drill and GroupCard.mark(self.drill.kind, self.drill.name) or nil,
        words = GroupProgress.words(not plain and GroupProgress.of(files) or nil, #files),
    }
end

-- Back row, shown only inside one of those: a plain
-- arrow and word (no box) and the name of what is open. It takes the place of
-- the chips (`w` is the room they have): a row of its own would leave less
-- height for the shelf, and the covers changed size on opening a folder.
function LibraryShelf:buildHeader(w, place)
    local title, trail = place.title, place.trail
    local back = HorizontalGroup:new{
        iconWidget("chevron-left", U(18), BLACK),
        HorizontalSpan:new{ width = U(6) },
        TextWidget:new{ text = _("Back"), face = LuminaWidgets.face(17) },
    }
    local back_w = back:getSize().w + Screen:scaleBySize(28)
    local name_w = math.max(w - back_w - Screen:scaleBySize(20), 50)
    local books = "  \u{00B7}  " .. place.words
    local label
    if trail and trail ~= title then      -- the whole way to the folder, when there is room for it
        label = TextWidget:new{ text = trail .. books, face = LuminaWidgets.face(17), fgcolor = LuminaWidgets.subtitleColor() }
        if label:getSize().w > name_w then
            label:free()
            label = nil
        end
    end
    return HorizontalGroup:new{
        back,
        HorizontalSpan:new{ width = Screen:scaleBySize(28) },
        label or GroupCard.named(place.mark, 18, name_w, function(room)
            return TextWidget:new{
                text = title .. books, face = LuminaWidgets.face(17),
                fgcolor = LuminaWidgets.subtitleColor(), max_width = room,
            }
        end),
    }
end


-- The icon on a card, which tells what kind of group it is.
local function cardIcon(group, tab)
    return GroupCard.icon(group.path and "files" or tab, group.name)
end

-- How much of a group was read, or nil to say only how many books it has.
local function cardProgress(group, tab)
    if nothingToFinish(group, tab) then return nil end
    return GroupProgress.of(group.files, tab == "series")
end

local function emptySlot(w, h)
    return VerticalGroup:new{ HorizontalSpan:new{ width = w }, VerticalSpan:new{ width = h } }
end

-- Sizes of a card (series, author, collection, folder: see folder_card.lua) and
-- of a book cover: the same.
-- `scale` (1 or less) shrinks the covers. The width they free is shared out
-- between them, so a row still spans the whole shelf.
-- A row is as tall for cards as for books, with the room of what is written under the books (self.under) also where there are
-- none, so every chip has the same rows and columns, whatever it holds.
function LibraryShelf:shelfMetrics(scale)
    scale = scale or 1
    -- Columns come from setColumns(): 4 in portrait on a 6" e-reader, more on
    -- a wide screen or in landscape.
    local nb = self.cols_book or 4
    local base_gap = self.gap
    local wb = math.floor((self.body_w - base_gap * (nb - 1)) / nb)
    local bw = math.floor(wb * scale)
    local gap = base_gap
    if self.under > 0 then
        nb, bw, gap = LuminaMetrics.closeRow(self.body_w, base_gap, bw, nb)
    elseif scale < 1 then
        -- The covers got smaller: work the columns out again from their real
        -- width, so another one fits across when there is room for it, instead
        -- of the width they freed turning into wide gaps between the books.
        local fit = LuminaMetrics.fitRow(self.body_w, base_gap, bw, nb)
        if fit > nb then
            nb = fit
        end
        gap = math.floor((self.body_w - nb * bw) / (nb - 1))
    end
    local book = { w = bw, h = math.floor(bw * COVER_RATIO) }
    return { gap = gap, book_cols = nb, card_cols = nb, card = self:cardSize(book), book = book }
end

-- With no books, the picture of a group takes the room that is under them for its own name. (A card has its name on it, and is that
-- much taller: it stands on the board.)
local function namesUnder() return LuminaPrefs.choice("group_picture") ~= "sheets" end
function LibraryShelf:cardSize(book)
    local more = self.name_h == 0 and self.under - self:underAir() or 0
    return { w = book.w, h = book.h + more }
end

-- The part of self.under that is only air.
function LibraryShelf:underAir() return math.min(self.under, U(NAME_AIR_DP)) end

-- How many books (and cards) fit across a row of the shelf, from its width
-- and the height `avail` it has: the covers aim for a set width, and get
-- smaller, with more of them across, when the screen is too short for that.
-- A shelf needs only one row (landscape has little height under the recent
-- row and the chips; the page holds more covers across instead).
function LibraryShelf:setColumns(avail)
    local fixed = self.top_min + self:underAir() + self.board_h + 2
    local nb = LuminaMetrics.gridCols(self.width, self.gap, avail, 0, 0, fixed, 1)
    self.cols_book = nb
end

-- Grid: how much to shrink the covers so one more row fits on a page, worked
-- out from the height of a row of books for every chip (cards use the same row
-- height), so the covers are the same size and a page has the same number of
-- rows in all of them. The columns come from setColumns() and the covers
-- cannot grow: they shrink by
-- up to 20% when that makes the rows fill the page, and up to 45% when that is
-- what it takes for a second row to fit (the list view fits two rows easily, so
-- the grid should too). Otherwise they keep their size and the spare height
-- becomes air and empty shelves, as before.
-- same_cols: never one more column, even with wide gaps (the parts of Recent have less height for the covers already).
function LibraryShelf:fitScale(entries, avail, same_cols)
    local m = self:shelfMetrics(1)
    local fixed, flex = self.top_min + self.under + self.board_h, m.book.h
    -- (the rows are counted with a little more than they take: that height goes to the covers instead of to one more row of
    -- smaller ones)
    local usual = fixed - self:underAir() + U(SPARE_DP)
    local rows = math.ceil(avail / (usual + flex))
    if rows < 1 then return 1 end
    -- 2 px of slack per row, so rounding never pushes the last row off the page
    local sc = (avail / rows - usual - 2) / flex
    local min_scale = (rows == 2) and 0.55 or 0.80
    if sc >= min_scale and sc < 1 then
        sc = math.min(1, (avail / rows - fixed - 2) / flex)
        -- If those smaller covers leave wide gaps and are not far from the size
        -- that lets one more column in, take that size: the covers are only a
        -- little smaller (the rows still fit) and the gaps stay tight.
        local nb = self.cols_book or 4
        if nb > 1 and not same_cols then
            local base_gap = self.gap
            local wb = math.floor((self.body_w - base_gap * (nb - 1)) / nb)
            local bw = math.floor(wb * sc)
            local gap_now = (self.body_w - nb * bw) / (nb - 1)
            if gap_now > base_gap * 2 then
                local bw_next = math.floor((self.body_w - base_gap * nb) / (nb + 1))
                local sn = bw_next / wb
                if sn >= 0.70 and sn < sc then return sn end
            end
        end
        return sc
    end
    return 1
end

-- The sizes for a page of covers of `grid` (Settings > Home > Covers per page, see LuminaPrefs.gridParts):
-- as big as the width and the height let them be, or the part of it that was asked for. Returns the
-- sizes and the rows, one less when that many would leave the covers too small.
function LibraryShelf:fixedMetrics(grid, avail)
    local cols, rows, size, custom = LuminaPrefs.gridParts(grid)
    local wide = math.floor((self.body_w - self.gap * (cols - 1)) / cols)
    local least = custom and LuminaMetrics.minCoverW() or U(56)
    local tall
    while true do
        tall = math.floor((math.floor(avail / rows) - self.top_min - self.under - self.board_h) / COVER_RATIO)
        if rows == 1 or tall >= least then break end
        rows = rows - 1
    end
    local w = math.max(1, math.min(wide, tall))
    w = math.max(math.min(w, least), math.floor(w * size / 100))
    local book = { w = w, h = math.floor(w * COVER_RATIO) }
    local gap = math.floor((self.body_w - cols * w) / (cols - 1))
    if self.under > 0 then
        -- (the text is as wide as its cover: no wide gaps are left for it)
        cols, w, gap = LuminaMetrics.closeRow(self.body_w, self.gap, w, cols)
        book = { w = w, h = math.floor(w * COVER_RATIO) }
    end
    return { gap = gap, book_cols = cols, card_cols = cols, card = LibraryShelf.cardSize(self, book), book = book }, rows
end

-- What `rows` rows of `row_h` leave of a page goes over each of them as air, up to this much. What is still left is under them all: the
-- first one is always right under the tabs.
local function rowAir(avail, rows, row_h)
    return math.min(math.floor(math.max(0, avail - rows * row_h) / rows), U(28))
end

-- The columns and rows of the automatic grid on a shelf that wide, as a shelf counts on them.
-- height: of a shelf with no tabs over it (nil: with them). The covers are then as large as that height lets them be, and there
-- are as many across as fit with that size, or almost: the same for every tab, but for the parts of Recent, which have their
-- names over each row (`over`: how tall they are).
local ALMOST = 0.88
local function automaticGrid(width, gap, height, over)
    local rows = LuminaMetrics.isLandscape() and 1 or 2
    if not height then return math.max(3, math.floor((width + gap) / (U(108) + gap))), rows end
    local name_h, air_h = underCovers()
    local tall = math.max(U(56), (height / rows - (over or 0) - U(TOP_DP) - name_h - air_h - boardHeight()) / COVER_RATIO)
    local cols = 3
    while (width - cols * gap) / (cols + 1) >= ALMOST * tall do cols = cols + 1 end
    return cols, rows
end

-- How a page of covers of `grid` comes out on a shelf of that size (see ui/grid_picker.lua): the
-- covers (w, h), the rows and columns, the space between covers, where the first row starts and how
-- far the next one is, and what is under a cover (tag: its name, then the board).
function LibraryShelf.measureGrid(width, height, grid)
    local name_h, air_h = underCovers()
    local shelf = {
        body_w = width, gap = U(14), top_min = U(TOP_DP), name_h = name_h, under = name_h + air_h, board_h = boardHeight(),
    }
    local away = LuminaPrefs.homeTabsAway()
    if not grid then
        local cols, rows = automaticGrid(width, shelf.gap, away and height)
        grid = LuminaPrefs.gridId(cols, rows, 100)
    end
    local avail = height - chipsHeight(away)
    local m, rows = LibraryShelf.fixedMetrics(shelf, grid, avail)
    local row_h = shelf.top_min + m.book.h + shelf.under + shelf.board_h
    local air = rowAir(avail, rows, row_h)
    return {
        width = width, height = avail, cols = m.book_cols, rows = rows,
        w = m.book.w, h = m.book.h, gap = m.gap,
        first = air + shelf.top_min, pitch = air + row_h, tag = shelf.under, board = shelf.board_h,
    }
end

-- The height a shelf `width` wide needs to show its grid with covers as wide as their
-- columns let them be: what Home leaves for it before the block above grows.
-- `grid`: "5x2" (see LuminaPrefs.homeGrid), or nil for the automatic one.
-- `max_rows`: no more rows than that.
-- It is counted with the tabs over the books, there or not: the cards at the top of Home are as tall either way, and what the
-- tabs leave goes to the covers.
function LibraryShelf.heightFor(width, grid, max_rows)
    local gap = U(14)
    local cols, rows
    if grid then
        cols, rows = LuminaPrefs.gridParts(grid)
    else
        cols, rows = automaticGrid(width, gap)
    end
    if max_rows then rows = math.min(rows, max_rows) end
    local cover_h = math.floor(math.floor((width - gap * (cols - 1)) / cols) * COVER_RATIO)
    local name_h, air_h = underCovers()
    return chipsHeight() + rows * (cover_h + U(TOP_DP) + name_h + air_h + boardHeight() + 2)
end

-- The things to show as one flat list: { kind = "card" | "book", data }.
local function toEntries(kind, items)
    local out = {}
    if kind == "mixed" then
        for _i, f in ipairs(items.folders) do out[#out + 1] = { kind = "card", data = f } end
        for _i, b in ipairs(items.books) do out[#out + 1] = { kind = "book", data = b } end
    elseif kind == "groups" then
        for _i, g in ipairs(items) do out[#out + 1] = { kind = "card", data = g } end
    elseif kind == "parts" then
        for _i, part in ipairs(items) do
            for _j, file in ipairs(part.files) do out[#out + 1] = { kind = "book", data = file, part = part } end
        end
    elseif kind == "actions" then
        -- the actions, then a "+" tile to add one
        for _i, a in ipairs(items) do out[#out + 1] = { kind = "tile", data = a } end
        if #items == 0 or not CustomActions.addTileHidden() then
            out[#out + 1] = { kind = "tile", data = { add = true } }
        end
    else
        for _i, b in ipairs(items) do
            if type(b) == "table" then       -- the case of a series
                out[#out + 1] = { kind = "card", data = { case = b.case, name = b.name, files = b.members } }
            else
                out[#out + 1] = { kind = "book", data = b }
            end
        end
    end
    return out
end

-- How far a book is: a fraction, and whether it is finished.
local function readState(file)
    local ok, info = pcall(LuminaLibrary.getDocInfoCached, file)
    info = (ok and type(info) == "table") and info or {}
    local pct = tonumber(info.percent)
    if info.status == "abandoned" then return pct, false, true end   -- On hold
    if Review.isRead(info, pct) then return 1, true end
    if pct and pct > 0 then return pct, false end
    return nil, false
end

-- The same for a book of a list, where the name of its part tells already if it is on hold or was finished.
local function entryState(e)
    local pct, done, onhold = readState(e.data)
    if not e.part then return pct, done, onhold end
    if e.part.id == "finished" then return nil, false end
    return pct, false
end

-- Where each thing of a row starts and how wide it is ({ x, w } for each), from the width of each one (`w` of the
-- entry).
function LibraryShelf:placeRow(items, gap, cols)
    if LuminaPrefs.choice("cover_look") == "even" and items[1].kind ~= "empty" and items[1].kind ~= "tile" then
        local widths = {}
        for i, e in ipairs(items) do widths[i] = e.w end
        return CoverRow.fit(widths, self.body_w, gap, #items >= cols)
    end
    local out, x = {}, 0
    for i, e in ipairs(items) do
        out[i] = { x = x, w = e.w }
        x = x + e.w + gap
    end
    return out
end

-- The space over a row of covers, with the name of each part over its covers in this row.
local function partNames(slots, places, w, h, names_h)
    local page = Canvas.of(w, h)
    local from = 1
    for k, e in ipairs(slots) do
        local following = slots[k + 1]
        if e.part and not (following and following.part == e.part) then
            local x = places[from].x
            page:heading(e.part.name, #e.part.files, x, h - names_h, places[k].x + places[k].w - x)
            from = k + 1
        end
    end
    return page
end

-- Series, authors, genres or collections that are few enough for cards that fill the page (see group_page.lua), or nil. (The
-- covers per page chosen in Settings come first.)
function LibraryShelf:buildGroupPage(entries, avail)
    if LuminaPrefs.homeGrid(LuminaMetrics.isLandscape()) then return nil end
    for _i, e in ipairs(entries) do
        if e.kind ~= "card" or e.data.case or e.data.path then return nil end
    end
    local GroupPage = require("lumina.ui.group_page")
    local top = U(4)
    local m = GroupPage.measure(self.body_w, avail - top, #entries)
    if not m then return nil end
    local groups = {}
    for i, e in ipairs(entries) do
        local files, titles = e.data.files, {}
        for k, file in ipairs(files) do titles[k] = readMeta(file).title end
        groups[i] = {
            name = shownName(e.data.name, self.tab), count = #files, files = files, titles = titles,
            icon = cardIcon(e.data, self.tab), mark = GroupCard.mark(self.tab, e.data.name), progress = cardProgress(e.data, self.tab),
            pinned = self:isPinned(e.data),
            author = self.tab == "series" and files[1] and readMeta(files[1]).authors[1] or nil,
        }
    end
    local page, places = GroupPage.draw(self.body_w, avail - top, groups, m)
    self.page_items, self.page_kinds, self.item_rects, self.total_pages, self.page = {}, {}, places, 1, 1
    for i, e in ipairs(entries) do
        self.page_items[i], self.page_kinds[i] = e.data, "cards"
        places[i].y = places[i].y + top
    end
    return VerticalGroup:new{ align = "left", VerticalSpan:new{ width = top }, page }
end

-- The books of a series, an author... that is open, when they are so few that covers would leave most of the page empty: rows
-- with the synopsis, as Random picks has them. nil when they are more, or do not fit.
local FEW_BOOKS = 3
function LibraryShelf:buildFewBooks(entries, avail)
    if not self.drill or #entries > FEW_BOOKS or LuminaPrefs.homeGrid(LuminaMetrics.isLandscape()) then return nil end
    for _i, e in ipairs(entries) do if e.kind ~= "book" then return nil end end
    local rows = LuminaMetrics.isLandscape() and math.ceil(#entries / 2) or #entries
    if not BookRow.share("roomy", avail, rows, math.max(1, U(1))) then return nil end
    return self:buildList(entries, avail, "roomy", nil, "all")
end

-- Is a folder open on the Home tab? Its first page is not one (it has what was chosen for it), but for who has no folders: there
-- it has all the books.
function LibraryShelf:showsFolder()
    if self:onHomePage() then return self:homePage() == "folders" and not self:hasFolders() end
    return self.tab == "folders"
end

-- The folder that is open as a timeline, when that is chosen (see grid_timeline.lua), or nil: the usual shelves. The folders and
-- the books in it are together, by when they were read.
function LibraryShelf:buildTimeline(entries, avail)
    if not LuminaPrefs.timeline(self:layoutKey()) or not self:showsFolder() then return nil end
    local top = U(FolderCard.ABOVE_DP)
    local cols, rows = LuminaPrefs.gridParts(LuminaPrefs.homeGrid(LuminaMetrics.isLandscape()))
    local m = GridTimeline.measure(self.body_w, avail - top, { cols = cols, rows = rows })
    if not m then return nil end
    local added, dates = self:fileStamps(), nil
    entries, dates = Timeline.arrange(entries, function(e)
        if e.kind == "card" then return nil, e.data.files end
        return e.data
    end, function(file) return added[file] end)
    self.total_pages = math.max(1, math.ceil(#entries / m.n))
    self.page = math.max(1, math.min(self.page, self.total_pages))
    self.page_items, self.page_kinds = {}, {}
    local progress, selecting, things = LuminaPrefs.progressLook(), self:selecting(), {}
    for i = 1, m.n do
        local e = entries[(self.page - 1) * m.n + i]
        if not e then break end
        self.page_items[i], self.page_kinds[i] = e.data, e.kind == "card" and "cards" or "books"
        if e.kind == "card" then
            local files = e.data.files
            local name = shownName(e.data.name, e.data.case and "series" or self.tab)
            things[i] = { group = {
                name = name, count = #files, files = files, icon = cardIcon(e.data, self.tab), progress = cardProgress(e.data, self.tab),
                pinned = self:isPinned(e.data),
                picture = e.data.case and function(w, h) return GroupCard.series(name, files, w, h) end or nil,
            } }
        else
            local meta, pct, done, onhold = readMeta(e.data), nil, nil, nil
            if progress ~= "off" then pct, done, onhold = entryState(e) end
            things[i] = {
                file = e.data, title = meta.title, pct = pct, done = done, onhold = onhold,
                next = self:isNext(e.data), mark = selecting and self:selectIcon(Clipboard.isSelected(e.data)) or nil,
            }
        end
        things[i].when = dates[e]
    end
    local page, places = GridTimeline.draw(self.body_w, avail - top, things, m, U(24))
    self.item_rects = places
    for _i, p in ipairs(places) do p.y = p.y + top end
    return VerticalGroup:new{ align = "left", VerticalSpan:new{ width = top }, page }
end

-- What is open, for what is written under the covers: the books of a "series" or of an "author", or nil.
function LibraryShelf:coverPlace()
    local kind = self.drill and self.drill.kind
    return kind == "series" and "series" or kind == "authors" and "author" or nil
end

-- What is written under the cover of a book, or nil (see cover_name.lua).
function LibraryShelf:coverName(file, w)
    local m = readMeta(file)
    return CoverName.make(w, {
        title = m.title, author = m.authors[1], series = m.series, volume = m.series_index, place = self:coverPlace(),
    })
end

-- What the labels of its cover may tell (see cover_labels.lua). isFavorite: Review.favorites(), the same for a whole page.
function LibraryShelf:coverBook(file, isFavorite)
    local ok, info = pcall(LuminaLibrary.getDocInfoCached, file)
    info = (ok and type(info) == "table") and info or {}
    return {
        volume = not CoverName.tellsVolume(self:coverPlace()) and readMeta(file).series_index or nil,
        favorite = isFavorite(file),
        pages = info.status ~= "abandoned" and info.pages or nil,      -- (only of what is being read)
    }
end

-- Grid: covers and cards over boards. They flow left to right and a
-- row takes whatever fits, so a lone folder shares its shelf with books
-- instead of leaving the rest of the row empty. Pages are filled row by row,
-- the space left on a page becomes empty shelves, and what remains is shared
-- out as air above each row.
function LibraryShelf:buildShelves(entries, avail)
    local selecting = self:selecting()
    local boards = Chips.shelvesOn(self.tab)   -- false: the boards are not drawn
    -- The parts of Recent have their names over the covers: every row is so much taller. One part alone needs none, and then its
    -- covers say how each book is.
    local top_min = self.top_min
    if self.parts and RecentParts.only(self.parts) then
        for _i, e in ipairs(entries) do e.part = nil end
    end
    local names_h = entries[1] and entries[1].part and Canvas.headingHeight() or 0
    self.top_min = top_min + names_h
    self.board_h = boards and boardHeight() or U(NO_BOARD_DP)
    -- What is written under the covers (Settings > Covers). A list of groups has none, but its rows are as tall (see cardSize).
    self.name_h, self.air_h = 0, 0
    local under_h, under_air = underCovers()
    self.under = self.tab ~= "actions" and under_h + under_air or 0
    for _i, e in ipairs(entries) do
        if e.kind == "book" or e.data and e.data.case then
            self.name_h, self.air_h = under_h, under_air
            break
        end
    end
    if self.under > 0 and namesUnder() then self.air_h = under_air end
    -- The covers per page chosen in Settings, else worked out from the screen. (The
    -- actions are not covers: their names need the room of the automatic size.)
    local grid = self.tab ~= "actions" and LuminaPrefs.homeGrid(LuminaMetrics.isLandscape())
    if self.tab ~= "actions" and not grid and self.tabs_away then
        local cols, n = automaticGrid(self.body_w, self.gap, self.height, names_h)
        grid = LuminaPrefs.gridId(cols, n, 100)
    end
    local m, max_rows
    if grid then
        m, max_rows = self:fixedMetrics(grid, avail)
    else
        self:setColumns(avail)
        m = self:shelfMetrics(self:fitScale(entries, avail, names_h > 0))
    end
    local gap = m.gap
    local look = LuminaPrefs.choice("cover_look")
    -- What is under a book and not under these goes over them, so that a row is as tall on every tab.
    local over = self.under - self.name_h - self.air_h - (m.card.h - m.book.h)
    local function rowHeight(cell_h) return self.top_min + over + cell_h + self.name_h + self.air_h + self.board_h end

    local rows, cur, curw = {}, nil, 0
    for _i, e in ipairs(entries) do
        e.w = (e.kind == "card") and m.card.w or m.book.w
        e.case = e.kind == "card" and e.data.case ~= nil
        if not cur or curw + gap + e.w > self.body_w then
            cur = { items = { e } }
            rows[#rows + 1] = cur
            curw = e.w
        else
            cur.items[#cur.items + 1] = e
            curw = curw + gap + e.w
        end
    end
    for _i, r in ipairs(rows) do
        local has_card, has_book = false, false
        for _j, e in ipairs(r.items) do
            if e.kind == "card" then has_card = true else has_book = true end
        end
        r.cell_h = math.max(has_card and m.card.h or 0, has_book and m.book.h or 0)
        r.h      = rowHeight(r.cell_h)
    end

    -- Greedy page breaks
    local pages, pg, used = {}, nil, 0
    for i, r in ipairs(rows) do
        if not pg or used + r.h > avail or (max_rows and i - pg.first >= max_rows) then
            pg = { first = i, last = i }
            pages[#pages + 1] = pg
            used = r.h
        else
            pg.last = i
            used = used + r.h
        end
    end
    self.total_pages = math.max(1, #pages)
    if self.page > self.total_pages then self.page = self.total_pages end
    if self.page < 1 then self.page = 1 end

    local page_rows = {}
    used = 0
    local cur_page = pages[self.page]
    if cur_page then
        for i = cur_page.first, cur_page.last do
            page_rows[#page_rows + 1] = rows[i]
            used = used + rows[i].h
        end
    end
    if #page_rows > 0 then
        local last = page_rows[#page_rows]
        local only_cards = true
        for _i, e in ipairs(last.items) do if e.kind ~= "card" then only_cards = false end end
        local pad
        if only_cards then
            pad = { items = {}, pad_n = m.card_cols, pad_w = m.card.w, cell_h = m.card.h }
        else
            pad = { items = {}, pad_n = m.book_cols, pad_w = m.book.w, cell_h = m.book.h }
        end
        pad.h = rowHeight(pad.cell_h)
        while boards and avail - used >= pad.h and not (max_rows and #page_rows >= max_rows) do
            local copy = {}
            for k, v in pairs(pad) do copy[k] = v end
            page_rows[#page_rows + 1] = copy
            used = used + pad.h
        end
    end
    -- Spare height becomes a little air above each row, never big gaps: what
    -- is left stays empty at the bottom of the page. With the covers per page chosen in Settings the
    -- rows are where a full page of books has them, also on the last one and on a tab of groups (see rowAir).
    local per = 0
    if max_rows then
        per = rowAir(avail, max_rows, self.top_min + m.book.h + self.under + self.board_h)
    elseif #page_rows > 0 then
        per = math.min(math.floor(math.max(0, avail - used) / #page_rows), U(10) + math.max(0, U(SPARE_DP) - self:underAir()))
    end

    -- A page with no books on it (folders, series) has no empty lines under its covers: they stand on the board, and that
    -- height goes above them.
    local name_h, air_h = 0, self.name_h == 0 and self.air_h or 0
    for _i, r in ipairs(page_rows) do
        for _j, e in ipairs(r.items) do
            if e.kind == "book" or e.case then name_h, air_h = self.name_h, self.air_h end
        end
    end

    local progress, isFavorite = LuminaPrefs.progressLook(), Review.favorites()
    self.page_items, self.page_kinds, self.item_rects = {}, {}, {}
    local slot, y = 0, 0
    local rows_out = {}
    for _i, r in ipairs(page_rows) do
        local top_gap = self.top_min + per + over + (self.name_h - name_h) + (self.air_h - air_h)
        local slots = r.items
        if #slots == 0 then
            slots = {}
            for k = 1, r.pad_n do slots[k] = { kind = "empty", w = r.pad_w } end
        end
        if look == "even" then      -- (only now: a cover has to be read to know how wide it is)
            for _k, e in ipairs(slots) do
                if e.kind == "book" then e.w = CoverRow.width(e.data, m.book.h) end
            end
        end
        local places = self:placeRow(slots, gap, m.book_cols)
        local cells = HorizontalGroup:new{}
        local names = {}  -- what is written between each cover and the board
        for k, e in ipairs(slots) do
            local x, w = places[k].x, places[k].w
            if e.kind == "card" then
                local files = e.data.files
                slot = slot + 1
                self.page_items[slot], self.page_kinds[slot] = e.data, "cards"
                self.item_rects[slot] = { x = x, y = y + top_gap, w = w, h = r.cell_h }
                local card
                if e.case then
                    local series = shownName(e.data.name, "series")
                    card = GroupCard.series(series, files, w, r.cell_h)
                    -- (the series and its author, as under the books beside it)
                    local name = name_h > 0 and CoverName.make(w, { title = series, author = files[1] and readMeta(files[1]).authors[1] })
                    if name then
                        name.overlap_offset = { x, 0 }
                        names[#names + 1] = name
                    end
                else
                    card = GroupCard.build(shownName(e.data.name, self.tab), #files, files, w, r.cell_h,
                        { icon = cardIcon(e.data, self.tab), mark = GroupCard.mark(self.tab, e.data.name), above = true,
                            progress = cardProgress(e.data, self.tab) })
                end
                cells[#cells + 1] = self:isPinned(e.data) and PinMark.over(card, card.pic_w or w) or card
            elseif e.kind == "book" then
                local sw, sh = w, m.book.h      -- all the covers are as tall
                local pct, done, onhold = entryState(e)
                local is_next = self:isNext(e.data)
                local state = progress ~= "off" and CoverProgress.state(pct, done, onhold, is_next) or nil
                -- (in selection mode the corner of the cover is for the square)
                local cover, seal = CoverProgress.cover(e.data, w, sh, not selecting and state or nil, self:coverBook(e.data, isFavorite))
                slot = slot + 1
                self.page_items[slot], self.page_kinds[slot] = e.data, "books"
                self.item_rects[slot] = { x = x, y = y + top_gap + (r.cell_h - sh), w = sw, h = sh + name_h }
                local name = name_h > 0 and self:coverName(e.data, w)
                if name then
                    name.overlap_offset = { x, 0 }
                    names[#names + 1] = name
                end
                cells[#cells + 1] = OverlapGroup:new{
                    dimen = Geom:new{ w = w, h = r.cell_h },
                    VerticalGroup:new{
                        align = "left",
                        VerticalSpan:new{ width = r.cell_h - m.book.h },
                        LeftContainer:new{ dimen = Geom:new{ w = w, h = m.book.h }, cover },
                    },
                    CoverBadge.Overlay:new{
                        w = w, h = r.cell_h,
                        rect = { x = 0, y = r.cell_h - sh, w = sw, h = sh },
                        -- selection mode: a square in the corner (ticked when
                        -- the book is selected). Home's covers have no "..."
                        -- button: holding the book opens its menu. Else, the
                        -- round seal of how far it is, when that is chosen.
                        more = selecting and self:selectIcon(Clipboard.isSelected(e.data)) or seal,
                        more_size = selecting and U(24) or CoverProgress.sealSize(),
                    },
                }
            elseif e.kind == "tile" then
                -- An action: the tile standing on the board, its name under it.
                local item = e.data
                local face = LuminaWidgets.face(14)
                local line_h = math.floor((face.size or U(14)) * 1.3 + 0.5)
                local label_h = 2 * line_h
                local label_gap = U(6)
                local content_h = w + label_gap + label_h
                local icon_size = math.floor(w * 0.5)
                local tile
                if item.add then
                    tile = ActionTile:new{ size = w, add = true, icon = iconWidget("plus", icon_size, C_SECONDARY) }
                else
                    tile = ActionTile:new{ size = w, icon = ActionIcon.widget(item.icon, icon_size), on = CustomActions.state(item) }
                end
                local label = TextBoxWidget:new{
                    text = item.add and _("Add") or item.name, face = face, width = w,
                    alignment = "center", height = label_h, height_adjust = true,
                    height_overflow_show_ellipsis = true,
                }
                slot = slot + 1
                self.page_items[slot], self.page_kinds[slot] = item, "actions"
                self.item_rects[slot] = {
                    x = x, y = y + top_gap + math.max(0, r.cell_h - content_h), w = w, h = content_h,
                }
                cells[#cells + 1] = OverlapGroup:new{
                    dimen = Geom:new{ w = w, h = r.cell_h },
                    VerticalGroup:new{
                        align = "left",
                        VerticalSpan:new{ width = math.max(0, r.cell_h - content_h) },
                        tile,
                        VerticalSpan:new{ width = label_gap },
                        LuminaWidgets.fixed(w, label_h, label),
                    },
                }
            else
                cells[#cells + 1] = emptySlot(w, r.cell_h)
            end
            if k < #slots then
                local space = places[k + 1].x - x - w
                cells[#cells + 1] = HorizontalSpan:new{ width = space }
            end
        end
        rows_out[#rows_out + 1] = names_h > 0 and partNames(slots, places, self.body_w, top_gap, names_h) or VerticalSpan:new{ width = top_gap }
        if boards then
            rows_out[#rows_out + 1] = ShelfBoard:new{ width = self.body_w, height = self.board_h, down = r.cell_h + name_h + air_h }
        end
        rows_out[#rows_out + 1] = cells
        if name_h > 0 then
            names.dimen = Geom:new{ w = self.body_w, h = name_h }
            rows_out[#rows_out + 1] = OverlapGroup:new(names)
        end
        rows_out[#rows_out + 1] = VerticalSpan:new{ width = air_h + self.board_h }
        y = y + top_gap + r.cell_h + name_h + air_h + self.board_h
    end
    rows_out.align = "left"
    self.top_min = top_min
    return VerticalGroup:new(rows_out)
end

-- The books of a page as entries of the library, with their length, by file.
function LibraryShelf:aboutBooks(placed)
    local out, list = {}, {}
    for _i, pl in ipairs(placed) do
        if pl.e.kind == "book" then
            local b = MyBooksData.entryOf(pl.e.data)
            list[#list + 1], out[pl.e.data] = b, b
        end
    end
    UsualRow.fill(list, function() return MyBooksData.resolve(MyBooksData.getBooks()) end)
    return out
end

-- List: the cover on the left and its text beside it (see usual_row.lua for the usual rows, book_row.lua for the others).
-- Cards (folders, series, authors, collections) put their picture where the cover goes and show the name and how much of them
-- was read. A grey line goes under every row, as in the Library: the rows of the two are the same.
-- look: "rows", or the dense and the roomy ones (see book_row.lua), which are for the lists that have books.
-- piece: only some rows, that go somewhere on a page (see recent_parts.lua), all of them: { width, row_h }.
-- fill: few rows share the height of the page. "all": also when they have to be a little lower than usual to be on one page;
-- "grow": only when they are less than what a page holds.
function LibraryShelf:buildList(entries, avail, look, piece, fill)
    local body_w = piece and piece.width or self.body_w
    local selecting = self:selecting()
    local line_h   = math.max(1, U(1))
    -- Landscape: the books and the actions go in two columns (no divider between
    -- them), and the folders keep a whole row of their own, as in one column.
    -- A slot is one row of the page: one entry alone, or two of a kind side by side.
    local two_cols = not piece and Screen:getWidth() > Screen:getHeight()
    local slots = {}
    for _i, e in ipairs(entries) do
        local last = slots[#slots]
        if two_cols and (e.kind == "book" or e.kind == "tile") and last and last.kind == e.kind and not last[2] then
            last[2] = e
        else
            slots[#slots + 1] = { kind = e.kind, e }
        end
    end
    -- The number of rows that fits best is chosen, and the covers grow or
    -- shrink a little so those rows fill the page exactly. A row is the cover
    -- plus a margin of 8% of it above and below (about 1.16 x the cover).
    local base_thumb = U(110)
    local base_row   = base_thumb + 2 * math.floor(base_thumb * 0.08)
    local min_thumb  = math.floor(base_thumb * 0.88)   -- below this the text no longer fits
    local min_row    = min_thumb + 2 * math.floor(min_thumb * 0.08)
    local rows = math.floor((avail + line_h) / (base_row + line_h) + 0.5)
    rows = math.min(rows, math.floor((avail + line_h) / (min_row + line_h)))
    -- At least three rows always: if the page is short, the covers shrink below
    -- the usual minimum and the rows turn compact (see `compact`).
    rows = math.max(3, rows)
    local row_target = math.floor((avail + line_h) / rows) - line_h
    local few
    if fill == "all" or fill == "grow" and #slots < (look == "rows" and rows or BookRow.count(look, avail, line_h)) then
        few = BookRow.share(look, avail, #slots, line_h)
    end
    if piece then rows, row_target = #entries, piece.row_h end
    if few and look == "rows" then rows, row_target = #slots, few end
    local thumb_h  = math.floor(row_target / 1.16)
    local margin   = math.floor((row_target - thumb_h) / 2)
    local book_w   = math.floor(thumb_h * 0.72)
    local card_w   = thumb_h
    local col_w    = math.max(book_w, card_w)
    local row_h    = thumb_h + 2 * margin
    local text_gap = math.floor(thumb_h * 0.15)
    local compact  = thumb_h < min_thumb   -- the title does not get a second line
    local has_cards, has_tiles, has_books = false, false, false
    for _i, e in ipairs(entries) do
        if e.kind == "card" then has_cards = true elseif e.kind == "tile" then has_tiles = true else has_books = true end
    end
    if look == "rows" and not has_tiles then
        -- (the covers are larger than the tiles of the actions, and start at the edge. Over a card there are its sheets)
        margin   = math.max(U(2), math.floor(row_h * 0.026)) + (has_cards and U(4) or 0)
        thumb_h  = row_h - 2 * margin
        book_w   = math.floor(thumb_h / COVER_RATIO)
        col_w    = book_w
        text_gap = U(16)
    end
    if look ~= "rows" then
        rows = piece and #entries or few and #slots or BookRow.count(look, avail, line_h)
        row_h = piece and piece.row_h or few or math.floor((avail + line_h) / rows) - line_h
        margin = BookRow.pad(look)
        thumb_h = row_h - 2 * margin
        book_w = math.floor(thumb_h / COVER_RATIO)
        col_w = book_w
        text_gap = U(16)
        compact = look == "dense"
    end
    local text_w   = body_w - col_w - text_gap
    local arrow_w  = U(36)                       -- room for the arrow on folder rows
    local card_text_w = text_w - arrow_w
    local gap      = look == "dense" and U(1) or compact and U(2) or U(4)

    local col_gap  = U(24)
    local cell_w   = two_cols and math.floor((body_w - col_gap) / 2) or body_w

    if piece then self.page = 1 end
    self.total_pages = math.max(1, math.ceil(#slots / rows))
    if self.page > self.total_pages then self.page = self.total_pages end
    if self.page < 1 then self.page = 1 end

    local start_i = (self.page - 1) * rows + 1
    local count_on_page = math.min(rows, #slots - start_i + 1)
    self.page_items, self.page_kinds, self.item_rects = {}, {}, {}
    -- the entries of this page one by one, each knowing its row and column
    local placed = {}
    for si = 1, count_on_page do
        local slot = slots[start_i + si - 1]
        for ci, e in ipairs(slot) do
            placed[#placed + 1] = { e = e, slot_i = si, col = ci, pair = #slot > 1 }
        end
    end

    local title_face = LuminaWidgets.titleFace(17)
    local tline_h = math.floor((title_face.size or U(17)) * 1.3 + 0.5)
    local function titleWidget(text, w)
        return TextBoxWidget:new{
            text = text, face = title_face, bold = true, width = w or text_w,
            height = (compact and 1 or 2) * tline_h, height_adjust = true, height_overflow_show_ellipsis = true,
        }
    end
    -- `secondary`: the text is in the secondary font (authors, "N books").
    local function grey(text, size, w, secondary)
        local face = secondary and LuminaWidgets.secondaryFace(size) or LuminaWidgets.face(size)
        return TextWidget:new{ text = text, face = face, fgcolor = C_SECONDARY, max_width = w or text_w }
    end

    -- The time left in the books of this page being read, by file (see
    -- LuminaStats.secondsLeft: only for those it can be told from the reading so far).
    local seconds_left = {}
    pcall(function()
        local ask = {}
        for _i, pl in ipairs(placed) do
            local file = pl.e.kind == "book" and pl.e.data
            local info = file and LuminaLibrary.getDocInfoCached(file)
            if type(info) == "table" and info.md5 then
                ask[#ask + 1] = { file = file, md5 = info.md5, pages = info.pages, percent = info.percent }
            end
        end
        local left = LuminaStats.secondsLeft(ask)
        for _i, b in ipairs(ask) do seconds_left[b.file] = left[b.md5] end
    end)

    local about = look == "rows" and self:aboutBooks(placed) or {}      -- what the usual rows tell of each book, by file

    local out = {}
    local y_acc = 0
    local waiting   -- the left book of a pair, until its neighbour on the right is built
    for r = 1, #placed do
        local pl = placed[r]
        local e = pl.e
        -- the width this entry has: half the page for a book in two columns
        local cw = (two_cols and (e.kind == "book" or e.kind == "tile")) and cell_w or body_w
        local text_w = cw - col_w - text_gap
        local pinned = e.kind == "card" and self:isPinned(e.data)
        local end_w = arrow_w + PinMark.room(pinned)
        local card_text_w = text_w - end_w
        local thumb, texts, thumb_box
        if e.kind == "card" then
            local count = #e.data.files
            thumb = GroupCard.build(e.data.name, count, e.data.files, col_w, thumb_h,
                { icon = cardIcon(e.data, self.tab), compact = true, above = true })
            local name, progress = shownName(e.data.name, self.tab), cardProgress(e.data, self.tab)
            local mark = GroupCard.mark(self.tab, e.data.name)
            local author = self.tab == "series" and e.data.files[1] and readMeta(e.data.files[1]).authors[1] or nil
            if look == "rows" then
                texts = UsualRow.group{ w = card_text_w, h = thumb_h, name = name, mark = mark, author = author, progress = progress, total = count }
            else
                texts = BookRow.group(look, {
                    w = card_text_w, h = thumb_h, name = name, mark = mark, files = e.data.files, progress = progress,
                    author = author and function(w) return grey(author, 14, w, true) end or nil,
                })
            end
            thumb_box = CenterContainer:new{ dimen = Geom:new{ w = col_w, h = thumb_h }, thumb }
            self.page_kinds[r] = "cards"
        elseif e.kind == "tile" then
            -- An action: its tile where the cover goes, the name and what it runs.
            local item = e.data
            local side = math.floor(thumb_h * 0.8)
            local icon_size = math.floor(side * 0.5)
            local tile
            if item.add then
                tile = ActionTile:new{ size = side, add = true, icon = iconWidget("plus", icon_size, C_SECONDARY) }
            else
                tile = ActionTile:new{ size = side, icon = ActionIcon.widget(item.icon, icon_size), on = CustomActions.state(item) }
            end
            texts = VerticalGroup:new{
                align = "left",
                titleWidget(item.add and _("Add an action") or item.name, card_text_w),
                VerticalSpan:new{ width = gap },
                grey(item.add and _("Choose what it runs, a name and an icon.")
                    or CustomActions.describe(item), 14, card_text_w, true),
            }
            thumb_box = LeftContainer:new{
                dimen = Geom:new{ w = col_w, h = thumb_h },
                CenterContainer:new{ dimen = Geom:new{ w = col_w, h = thumb_h }, tile },
            }
            self.page_kinds[r] = "actions"
        else
            local file = e.data
            local m = readMeta(file)
            -- in selection mode the box on the right takes the room of the arrow
            local tw_text = selecting and card_text_w or text_w
            thumb = Rounded.cover(file, book_w, thumb_h, { fill = true })
            local pct, done, onhold = entryState(e)
            local function tag(text)
                return FrameContainer:new{
                    bordersize = 0, margin = 0, radius = U(7), background = C_TAG,
                    padding_left = U(12), padding_right = U(12), padding_top = U(3), padding_bottom = U(3),
                    TextWidget:new{ text = text, face = LuminaWidgets.face(13), fgcolor = BLACK },
                }
            end
            -- The reading state: a tag (On hold with how far it got, or Read), or
            -- a bar with its percentage; or an icon or words (see book_state.lua).
            local status
            local status_w = look == "dense" and U(BookRow.STATE_W) or tw_text
            local usual = BookState.usual()
            if look == "rows" then
                -- (the usual row draws it in its own way)
            elseif not usual then
                status = BookState.widget(CoverProgress.state(pct, done, onhold, not pct and self:isNext(file)), status_w, look == "dense")
            elseif onhold then
                status = HorizontalGroup:new{ align = "center", tag(_("On hold")) }
                if pct and pct > 0 and look ~= "dense" then
                    status[#status + 1] = HorizontalSpan:new{ width = U(10) }
                    status[#status + 1] = grey(math.floor(pct * 100 + 0.5) .. "%", 13)
                end
            elseif done then
                status = tag(_("Read"))
            elseif pct then
                -- a bar with its percentage
                local label = grey(math.floor(pct * 100 + 0.5) .. "%", 13)
                local space = U(14)
                local bar_w = math.max(math.min(U(110), status_w - label:getSize().w - space), U(30))
                status = HorizontalGroup:new{
                    align = "center",
                    ProgressBar:new{ width = bar_w, height = math.max(3, U(5)), percentage = pct },
                    HorizontalSpan:new{ width = space },
                    label,
                }
            elseif self:isNext(file) then
                status = tag(_("Up next"))
            end
            -- (a short row has no room for the time left: there the author shares this line)
            if pct and status and not onhold and not done and seconds_left[file] and not compact then
                local left = grey(string.format(_("%s left"), LuminaDates.duration(seconds_left[file])), 13, nil, true)
                local left_gap = tw_text - status:getSize().w - left:getSize().w
                if left_gap < U(12) then
                    left:free()
                else
                    status = HorizontalGroup:new{ align = "center", status, HorizontalSpan:new{ width = left_gap }, left }
                end
            end
            local author = m.authors[1]
            if look == "rows" then
                local b, begun = about[file], pct ~= nil or done or onhold
                texts = UsualRow.build{
                    w = tw_text, h = thumb_h, title = m.title, author = author, series = m.series and shownName(m.series, "series"),
                    series_index = m.series_index, facts = b and UsualRow.facts(b, b.status ~= "unread"),
                    state = { pct = pct, done = done, onhold = onhold, next = not begun and self:isNext(file) },
                    left = seconds_left[file], time = b and b.status == "unread" and b.seconds or nil,
                }
            else
                texts = BookRow.text(look, {
                    w = tw_text, h = thumb_h, title = m.title, file = file, state = status,
                    author = function(w)
                        if not (author or m.series) then return nil end
                        return UsualRow.authorLine({ author = author, series = m.series and shownName(m.series, "series"),
                            series_index = m.series_index, soft = true }, w)
                    end,
                })
            end
            -- A single book is narrower than the column: centre it in the
            -- same column so the gap before the title is shared on both sides.
            thumb_box = CenterContainer:new{ dimen = Geom:new{ w = col_w, h = thumb_h }, thumb }
            self.page_kinds[r] = "books"
        end
        self.page_items[r] = e.data
        local row = HorizontalGroup:new{
            align = "center",
            thumb_box,
            HorizontalSpan:new{ width = text_gap },
            LeftContainer:new{
                dimen = Geom:new{ w = (e.kind == "card" or (e.kind == "book" and selecting)) and card_text_w or text_w, h = thumb_h },
                texts,
            },
        }
        if e.kind == "card" then
            row[#row + 1] = RightContainer:new{
                dimen = Geom:new{ w = end_w, h = thumb_h },
                PinMark.beside(iconWidget("chevron-right", U(16), C_SECONDARY), pinned),
            }
        elseif e.kind == "book" and selecting then
            -- selection mode: a box, ticked when the book is selected
            row[#row + 1] = RightContainer:new{
                dimen = Geom:new{ w = arrow_w, h = thumb_h },
                iconWidget(Clipboard.isSelected(e.data) and "square-dot" or "square", U(26), BLACK),
            }
        end
        self.item_rects[r] = { x = pl.col == 2 and (cell_w + col_gap) or 0, y = y_acc, w = cw, h = row_h }
        if pl.pair and pl.col == 1 then
            waiting = row   -- the right book comes next, in the same row
        else
            local line = row
            if waiting then
                line = HorizontalGroup:new{ align = "top", waiting, HorizontalSpan:new{ width = col_gap }, row }
                waiting = nil
            end
            -- A grey line under every row, but not between the tiles of the actions, nor under the last row of a piece: what
            -- comes next there is a name. (The last row of a page makes room for its line, and so does every row of a piece,
            -- so their height stays the same.)
            local last = pl.slot_i == count_on_page
            local lined = e.kind ~= "tile" and not (piece and last)
            local inside = lined and (piece or last)
            out[#out + 1] = VerticalSpan:new{ width = margin }
            out[#out + 1] = line
            out[#out + 1] = VerticalSpan:new{ width = inside and math.max(0, margin - line_h) or margin }
            y_acc = y_acc + row_h
            if lined then
                -- (not two lines together: this one is not drawn when the list ends right over the one of the bottom bar)
                local twice = last and not piece and avail - y_acc < U(24) and LuminaNav.hasLine() and not self.tabs_away
                out[#out + 1] = Rule:new{ width = body_w, height = line_h, color = twice and WHITE or nil }
                if not inside then y_acc = y_acc + line_h end
            end
        end
    end
    out.align = "left"
    return VerticalGroup:new(out)
end

function LibraryShelf:rebuild()
    local t_all = LuminaPerf.start()
    if self:onHomePage() and (self:homePage() ~= "folders" or self:hasFolders()) then self:showWhole() end
    self:syncView()
    self.needs_tap_registration = true

    local t_items = LuminaPerf.start()
    local kind, items = self:computeItems()
    LuminaPerf.log("shelf items", t_items, "tab=%s", tostring(self.tab))

    local chips_h  = chipsHeight(self.tabs_away)
    local avail    = self.height - chips_h
    self.grid_y    = chips_h

    items = self:withCases(kind, items)
    local entries = toEntries(kind, items)
    -- (the pages of Home with books have theirs, whatever the home folder has)
    local own = kind == "mixed" and self:onHomePage() and self:homePage() ~= "folders" and #(self.files or {}) > 0
    local empty = (#entries == 0) and not own

    local body
    local t_body = LuminaPerf.start()
    if empty then
        self.page_items, self.page_kinds, self.item_rects, self.total_pages = {}, {}, {}, 1
        local msg = _("Nothing here yet")
        if self.lang or self.status or self.kind then
            msg = _("No books match this filter.")
        elseif self.group_state then
            msg = _("Nothing matches this filter.")
        elseif self.tab == "folders" then
            msg = _("No books in this folder.")
        elseif self.tab == "recents" then
            msg = (self.lang or self.parts or self.kind) and msg or _("The books you open show here.")
        elseif self.tab == "series" then
            msg = _("No series found in your books. Your collections are under Collections.")
        elseif self.tab == "authors" then
            msg = _("No authors found yet. Open a book once so its info gets read.")
        elseif self.tab == "collections" and self.drill then
            msg = _("No books in this collection yet. Add one from a book's menu in the file browser.")
        elseif self.tab == "collections" then
            msg = _("No collections yet. Make one from a book's menu in the file browser.")
        elseif self.tab == "genres" then
            msg = _("No genres found. They come from the keywords of your books.")
        elseif self.tab == "favorites" then
            msg = _("No books in Favorites yet. Add one from a book's menu in the file browser.")
        elseif self.tab == "tbr" then
            msg = _("No books in To be read yet. Add one from a book's menu in the file browser.")
        elseif customPath(self.tab) then
            msg = _("No books in this folder.")
        elseif customCollection(self.tab) then
            msg = _("No books in this collection yet. Add one from a book's menu in the file browser.")
        end
        body = require("lumina.ui.empty_page").build(self.body_w, avail, msg)
    else
        local function draw(list, room)
            if layoutFor(self:layoutKey()) == "list" then
                return self:buildList(list, room, kind ~= "actions" and BookRow.look(self:layoutKey()) or "rows", nil,
                    kind == "mixed" and "all" or kind ~= "actions" and "grow" or nil)
            end
            return self:buildTimeline(list, room) or kind == "groups" and self:buildGroupPage(list, room) or kind == "books" and self:buildFewBooks(list, room)
                or self:buildShelves(list, room)
        end
        if kind == "parts" and layoutFor(self:layoutKey()) == "list" then
            body = RecentParts.list(self, items, avail, BookRow.look(self:layoutKey()))
        elseif kind == "mixed" and self:onHomePage() then
            body = HomePages.build(self, items, avail, layoutFor(self:layoutKey()) == "list", draw)
        else
            body = draw(entries, avail)
        end
    end
    LuminaPerf.log("shelf body", t_body, "entries=%d", #entries)

    body = LuminaWidgets.fixed(self.body_w, avail, body)

    local t_chips = LuminaPerf.start()
    self.place = self:openPlace()
    local children = { align = "left" }
    if self.tabs_away then
        self.chips, self.main_chips, self.chip_nav, self.chip_pages, self.adjust = Chips.enabledList(), {}, {}, 1, nil
    else
        local chip_row, main_chips = self:buildChipBar()
        self.main_chips = main_chips
        children[1] = VerticalSpan:new{ width = self.chip_pad }
        children[2] = LeftContainer:new{ dimen = Geom:new{ w = self.width, h = self.chip_h }, chip_row }
        children[3] = VerticalSpan:new{ width = self.chip_pad }
    end
    LuminaPerf.log("shelf chip bar", t_chips)
    children[#children + 1] = body
    self:buildPager()
    self:buildButton()
    self.child = VerticalGroup:new(children)

    LuminaPerf.log("shelf rebuild", t_all, "tab=%s", tostring(self.tab))
    if self.home then
        local UIManager = require("ui/uimanager")
        UIManager:setDirty(self.home, "ui")
    end
end

-- The square of selection mode over a cover: empty, or ticked (square-dot)
-- when the book is selected. The same outline as the Library's.
function LibraryShelf:selectIcon(selected)
    self.select_icons = self.select_icons or {}
    local name = selected and "square-dot" or "square"
    if not self.select_icons[name] then
        self.select_icons[name] = OutlinedIcon:new{ name = name, size = U(24) }
    end
    return self.select_icons[name]
end

-- ── More menu ──────────────────────────────────────────────────────────────
-- The more button of Home. The Home chip and an open collection have the rows
-- of the Library's More menu (Select, New Folder, Paste here, Clear clipboard)
-- and the Collections chip its Add collection; the rows that every chip has
-- are in more_menu.lua. `anchor` is the button's rectangle.
function LibraryShelf:openMoreMenu(anchor)
    local _ = require("lumina.i18n")
    local items = {}
    local function enterSelect()
        Clipboard.enterSelect()
        self:rebuild()
    end
    if self.tab == "actions" then
        -- Actions chip: hide (or show again) the "+" tile at the end; while it
        -- is hidden an "Add an action" row stands in for it.
        local hidden = CustomActions.addTileHidden()
        items[#items + 1] = {
            text = hidden and _("Show Add tile") or _("Hide Add tile"),
            icon = hidden and "square-plus" or "square-minus",
            action = function()
                CustomActions.setAddTileHidden(not hidden)
                self:actionsChanged()
            end,
        }
        if hidden then
            items[#items + 1] = {
                text = _("Add an action"), icon = "plus",
                action = function() self:tapAction({ add = true }) end,
            }
        end
    elseif self:inCollection() then
        -- Inside a collection: Select, to take several books out at once, and
        -- Add to <collection> (the Library's plus).
        items[#items + 1] = { text = _("Select"), icon = "crop", action = enterSelect }
        local group = self:libraryHost().group
        items[#items + 1] = { text = string.format(_("Add to %s"), group and group.name or self.drill.name),
            icon = "square-plus",
            action = function() self:libraryHost():addBookToCollection() end }
    elseif self:inUncollected() then
        -- Uncollected: Select, to add several books to collections at once.
        items[#items + 1] = { text = _("Select"), icon = "crop", action = enterSelect }
    elseif self:inFiles() then
        -- Select only exists while the clipboard is empty: with a pending copy /
        -- move, clear it (or paste) first.
        if not Clipboard.hasBoard() then
            items[#items + 1] = { text = _("Select"), icon = "crop", action = enterSelect }
        end
        -- (the pages of Home with books on them have no folder open)
        if self:homePage() == "files" or self:homePage() == "folders" then
            items[#items + 1] = { text = _("New Folder"), icon = "folder",
                action = function() self:libraryHost():newFolder() end }
            -- Move to <folder> (the Library's plus of the Files tab): books go into
            -- the folder that is open.
            local folder = self:libraryHost():currentFolder()
            items[#items + 1] = { text = string.format(_("Move to %s"), folder:match("([^/]+)/*$") or folder),
                icon = "plus",
                action = function() self:libraryHost():moveToFolder() end }
        end
        if Clipboard.hasBoard() then
            local board = Clipboard.board()
            items[#items + 1] = { text = string.format(_("Paste here (%d)"), #board.paths),
                icon = "clipboard-paste",
                action = function() self:libraryHost():pasteHere() end }
            items[#items + 1] = { text = _("Clear clipboard"), icon = "undo",
                action = function()
                    Clipboard.clear()
                    self:rebuild()
                end }
        end
    elseif self.tab == "collections" and not self.drill then
        -- The Collections chip has no room for a button like the Library's
        -- "Add collection" pill: it is a row here.
        items[#items + 1] = { text = _("Add collection"), icon = "plus",
            action = function() self:libraryHost():newCollection() end }
    end
    require("lumina.ui.more_menu").show{ anchor = anchor, items = items, left = self.tabs_away,
        refresh = function() self:refreshLibrary() end }
end

-- Refresh library: the disk is scanned again and everything Lumina remembered
-- about the books (titles, authors, languages, genres, KOReader's metadata
-- changes) is forgotten and read anew; then Home is drawn again. The chip,
-- view and page of the shelf stay as they were.
function LibraryShelf:refreshLibrary()
    local home = self.home
    if not home then return end
    local _ = require("lumina.i18n")
    local Toast = require("lumina.ui.toast")
    local working = Toast.working(_("Refreshing…"))
    LuminaLibrary.forgetAll()
    LibraryShelf.invalidateMeta()
    home:loadData()
    home:refreshCovers()
    Toast.dismiss(working)
    Toast.show(_("Library refreshed."))
end

-- ── Touch ──────────────────────────────────────────────────────────────────
-- A tap zone that can never fire: parks an unused name off screen so a zone
-- left over from an earlier layout cannot answer taps.
local function park(home, name)
    LuminaTaps.add(home, name, -1000, -1000, 1, 1, function() end)
end
local function parkHold(home, name)
    LuminaTaps.hold(home, name, -1000, -1000, 1, 1, function() end)
end

-- Long-press on a card: the very same menu as holding it in the Library. Only the books that are in no folder have none.
function LibraryShelf:cardHasMenu(item)
    return type(item) == "table" and item.name ~= nil and not item.loose
end

-- The shelf that is on Home now: Home makes a new one whenever it reloads.
function LibraryShelf:live()
    return (self.home and self.home.library_shelf) or self
end

-- The Library's folder, collection and selection actions are methods of its
-- screen (mybooks_files.lua, mybooks_collections.lua) that only need a few
-- things of it; this stands in for that screen, wired to Home and to this
-- shelf: the folder that is open, the open collection (`group`), the books
-- Select all ticks (`list`) and how to redraw.
function LibraryShelf:libraryHost(item)
    local shelf, home = self, self.home
    -- the methods read the "N books" text that mybooks.lua gives them when it loads
    require("lumina.ui.mybooks")
    local host = { is_home_host = true, home_screen = home }   -- (the first: Disable collection turns off Home's switch)
    function host:reload()
        LuminaLibrary.invalidate()
        BookLang.forget()
        Genres.forget()
        if home and home.onLuminaReturn then home:onLuminaReturn() end
    end
    function host:scheduleReload()
        UIManager:nextTick(function() host:reload() end)
    end
    function host:refresh() shelf:live():rebuild() end
    function host:refreshList() shelf:live():rebuild() end
    -- Something was pinned, or a genre has another icon (only the shelf shows it: Home is not built again).
    function host:groupsChanged(to_start)
        local s = shelf:live()
        if to_start then s.page = 1 end
        s:rebuild()
        if home then home.shelf_sig = LuminaPrefs.shelfSignature() end
    end
    function host:inCollection() return shelf:live():inCollection() end
    function host:inUncollected() return shelf:live():inUncollected() end
    function host:openFolder(dir)
        shelf:live():openGroup({ path = dir, name = baseName(dir) })
    end
    function host:openGroup(_group)
        shelf:live():openGroup(item)
    end
    -- A collection was made: Home is built again, now with it, and opens it.
    function host:openCollection(name)
        host:reload()
        local s = shelf:live()
        s.tab, s.drill, s.path, s.page = "collections", nil, nil, 1
        s.groups_cache = {}
        s.stamps = nil
        for _i, g in ipairs(s:computeGroups("collections")) do
            if g.name == name then
                s:openGroup(g)
                return
            end
        end
        s:rebuild()
    end
    -- addBookToCollection reads the library's books; they are loaded only then.
    return setmetatable(host, { __index = function(t, k)
        if k == "books" then
            local books = MyBooksData.getBooks()
            rawset(t, "books", books)
            return books
        elseif k == "list" then
            return shelf:live():selectableList()
        elseif k == "folder" then
            return shelf:live().path
        elseif k == "group" then
            local s = shelf:live()
            if not s:inCollection() then return nil end
            local key = tostring(s.drill.name)
            return { key = key, name = collectionTitle(key) }
        end
        -- the folder and collection actions of the Library screen, as they are
        local files = require("lumina.ui.mybooks_files")
        local collections = require("lumina.ui.mybooks_collections")
        return files[k] or collections[k]
    end })
end

function LibraryShelf:holdCard(item, anchor, near)
    local host = self:libraryHost(item)
    if item.path then
        host:showFolderMenu(item.path, anchor, near, item.files)
    elseif item.case or self.tab ~= "collections" then
        local kind = item.case and "series" or self.tab
        GroupMenu.show(host, {
            kind = kind, name = item.name, title = shownName(item.name, kind),
            -- (a series by volume, and only the books that pass the filters, as when it is open)
            files = item.case and item.files or self:filtered(item.files), all = item.files,
            unknown = kind == "authors" and item.name == UNKNOWN_AUTHOR,
            open = function() host:openGroup(item) end, anchor = anchor, near = near,
        })
    elseif item.no_collection then
        -- "Uncollected" is a list, not a collection: its menu opens it or
        -- disables it (Settings brings it back)
        host:showCollectionOptions(item, anchor, near)
    else
        -- the collection as the Library's group: its key and its shown name
        local key = tostring(item.name)
        host:showCollectionOptions({ key = key, name = collectionTitle(key), files = item.files }, anchor, near)
    end
end

-- Long-press on a book of the Home chip or of an open collection: the same
-- menu as holding it in the Library's Files tab or inside a collection (Read
-- now, View Details, Select, Edit book and, in a collection, Remove from
-- collection). Everywhere else a hold opens the details page directly.
function LibraryShelf:holdBook(file, anchor, near)
    local host = self:libraryHost()
    local on_remove, on_select, on_add_to_collection
    -- Uncollected: add this book to collections without going through Select.
    if self:inUncollected() then
        on_add_to_collection = function() host:addSelectedToCollections({ file }) end
    end
    if self:inCollection() then
        on_remove = function()
            local ok, m = pcall(LibraryShelf.bookMeta, file)
            host:confirmRemoveFromCollection({
                file = file, title = (ok and type(m) == "table" and m.title) or fileStem(file),
            })
        end
    end
    -- Select: on the Home chip (while the clipboard is empty) and inside a collection.
    if (self:inFiles() and not Clipboard.hasBoard()) or self:inCollection() or self:inUncollected() then
        on_select = function()
            Clipboard.enterSelect()
            Clipboard.add(file)
            self:live():rebuild()
        end
    end
    require("lumina.ui.book_menu").show{
        file = file, screen = self.home, anchor = anchor, near = near,
        on_remove = on_remove, on_select = on_select,
        on_add_to_collection = on_add_to_collection,
        koreader = true,   -- Edit book, as in the Library
        on_change = function() host:scheduleReload() end,
    }
end

-- ── Actions chip ───────────────────────────────────────────────────────────
-- Home may have made a new shelf while a screen of the flow was open: the
-- change is drawn on the one that is on Home now.
function LibraryShelf:actionsChanged()
    local shelf = (self.home and self.home.library_shelf) or self
    shelf:rebuild()
    -- Home has now seen this change: it need not build itself again for it.
    if self.home then self.home.actions_sig = CustomActions.signature() end
end

-- The state (on / off / none) of every tile, as one string: it changes when a tile
-- has to be drawn again.
local function actionStates()
    local parts = {}
    for _i, c in ipairs(CustomActions.forChip("actions")) do
        local on = CustomActions.state(c)
        parts[#parts + 1] = c.id .. (on == nil and "-" or (on and "1" or "0"))
    end
    return table.concat(parts, ",")
end

-- After an action that switches something, the tiles look again a few times (Wi-Fi
-- takes seconds to come on) and the shelf is drawn again only if one changed.
function LibraryShelf:followActionState(before)
    local function look()
        local now = actionStates()
        if now ~= before then
            before = now
            self:actionsChanged()
        end
    end
    UIManager:scheduleIn(0.3, look)
    UIManager:scheduleIn(1.5, look)
    UIManager:scheduleIn(4, look)
end

-- A tile was tapped: the "+" starts a new action, any other runs its action.
function LibraryShelf:tapAction(item)
    if item.add then
        require("lumina.ui.action_flow").add(function() self:actionsChanged() end)
    else
        local before = actionStates()
        CustomActions.run(item.id)
        if CustomActions.state(item) ~= nil then self:followActionState(before) end
    end
end

-- A tile was held: the small menu (Rename, Change icon, ..., Delete).
function LibraryShelf:holdAction(item, anchor)
    if item.add then return end
    require("lumina.ui.action_flow").menu{
        screen = self.home, anchor = anchor,
        action = item, on_change = function() self:actionsChanged() end,
    }
end

-- A chip was held (any of them): the small menu with one row that opens the
-- Shelves page of Settings, where the chips are ordered, turned on and added.
function LibraryShelf:holdChip(anchor)
    require("lumina.ui.book_menu").show{
        screen = self.home, anchor = anchor,
        items = {
            { text = _("Configure your shelves"), icon = { "settings-2", "settings" },
              action = function() require("lumina.ui.settings").show("shelves") end },
        },
    }
end

function LibraryShelf:registerTaps()
    local home = self.home
    if not home or not self.dimen then return end

    -- Chips that are on can outnumber MAX_TABS if older settings were saved.
    for i = 1, math.max(MAX_TABS, #(self.chips or {})) do
        local chip = self.main_chips[i]
        local d = chip and chip.widget.dimen
        if d then
            LuminaTaps.add(home, "shelf_mchip_" .. i, d.x, d.y, d.w, d.h, chip.onClick)
            local rect = Geom:new{ x = d.x, y = d.y, w = d.w, h = d.h }
            LuminaTaps.hold(home, "shelf_mchip_hold_" .. i, d.x, d.y, d.w, d.h, function()
                self:holdChip(rect)
            end)
        else
            park(home, "shelf_mchip_" .. i)
            parkHold(home, "shelf_mchip_hold_" .. i)
        end
    end

    -- The chevrons that page through the chips, when there are more than fit.
    for _i, which in ipairs({ "prev", "next" }) do
        local nav = self.chip_nav and self.chip_nav[which]
        local d = nav and nav.widget.dimen
        if d then
            LuminaTaps.add(home, "shelf_chip_" .. which, d.x, d.y, d.w, d.h, nav.onClick)
        else
            park(home, "shelf_chip_" .. which)
        end
    end

    -- The buttons at the right end of the chips (adjust, more, and in
    -- selection mode act and close): each one a zone, the others parked.
    local function rect_of(b) return Geom:new{ x = b.widget.dimen.x, y = b.widget.dimen.y, w = b.widget.dimen.w, h = b.widget.dimen.h } end
    local button_actions = {
        adjust = function(r) self:openLayoutMenu(r) end,
        more = function(r) self:openMoreMenu(r) end,
        act = function(r) self:libraryHost():showSelectionMenu(r) end,
        close = function(_r) self:exitSelect() end,
    }
    local by_name = {}
    for _i, b in ipairs(self.adjust and self.adjust.buttons or {}) do by_name[b.name] = b end
    for _i, name in ipairs({ "adjust", "more", "act", "close" }) do
        local b = by_name[name]
        local d = b and b.widget.dimen
        if d then
            LuminaTaps.add(home, "shelf_btn_" .. name, d.x, d.y, d.w, d.h, function()
                button_actions[name](rect_of(b))
            end)
        else
            park(home, "shelf_btn_" .. name)
        end
    end
    -- (the zones of the two-button version are never used again)
    park(home, "shelf_adjust")
    park(home, "shelf_more")
    park(home, "shelf_btn_plus")   -- there is no plus button on Home

    -- The black button of the bottom bar: a tap on it goes through the bar (see buttonTap); held, as one of the chips.
    local button = self.button and self.button.rect
    if button then
        LuminaTaps.hold(home, "shelf_button_hold", button.x, button.y, button.w, button.h, function() self:holdChip(button) end)
    else
        parkHold(home, "shelf_button_hold")
    end

    -- The whole Back row answers (arrow, word and name), up to the buttons at
    -- its right end, not just its left end.
    if self.place and not self.tabs_away then
        LuminaTaps.add(home, "shelf_back", self.dimen.x, self.dimen.y + self.chip_pad,
            self.width - self.adjust.width - self.chip_gap, self.chip_h,
            function() self:goBack() end)
    else
        park(home, "shelf_back")
    end

    -- The page row under the books.
    local pager = self:pagerRect()
    if pager then
        LuminaTaps.add(home, "shelf_pager", pager.x, pager.y, pager.w, pager.h, function(ges) self:pagerTap(ges) end)
    else
        park(home, "shelf_pager")
    end

    -- Books and cards: rectangles worked out while building, relative to the
    -- top-left of the shelves.
    local ox = self.dimen.x
    local oy = self.dimen.y + self.grid_y
    home.shelf_zones = math.max(MAX_GRID, home.shelf_zones or 0, #self.item_rects)
    for i = 1, home.shelf_zones do
        local rc   = self.item_rects[i]
        local item = self.page_items and self.page_items[i]
        local kind = self.page_kinds and self.page_kinds[i]
        if rc and item then
            local x, y, w, h = ox + rc.x, oy + rc.y, rc.w, rc.h
            if kind == "cards" then
                LuminaTaps.add(home, "shelf_grid_" .. i, x, y, w, h, function(ges)
                    if not self:pagerTap(ges) then self:openGroup(item) end
                end)
                if self:cardHasMenu(item) and not self:selecting() then
                    LuminaTaps.hold(home, "shelf_grid_hold_" .. i, x, y, w, h, function(ges)
                        self:holdCard(item, Geom:new{ x = x, y = y, w = w, h = h }, ges.pos.x)
                    end)
                else
                    parkHold(home, "shelf_grid_hold_" .. i)
                end
            elseif kind == "run" then
                LuminaTaps.add(home, "shelf_grid_" .. i, x, y, w, h, function(ges)
                    if not self:pagerTap(ges) then item(Geom:new{ x = x, y = y, w = w, h = h }) end
                end)
                parkHold(home, "shelf_grid_hold_" .. i)
            elseif kind == "actions" then
                LuminaTaps.add(home, "shelf_grid_" .. i, x, y, w, h, function(ges)
                    if not self:pagerTap(ges) then self:tapAction(item) end
                end)
                if item.add then
                    parkHold(home, "shelf_grid_hold_" .. i)
                else
                    LuminaTaps.hold(home, "shelf_grid_hold_" .. i, x, y, w, h, function()
                        self:holdAction(item, Geom:new{ x = x, y = y, w = w, h = h })
                    end)
                end
            else
                LuminaTaps.add(home, "shelf_grid_" .. i, x, y, w, h, function(ges)
                    if self:pagerTap(ges) then return end
                    -- selection mode: a tap anywhere on a book ticks it
                    if self:selecting() then self:toggleSelect(item) return end
                    if kind == "details" then self.onTapDetails(item) return end
                    if self.onTapFile then self.onTapFile(item) end
                end)
                LuminaTaps.hold(home, "shelf_grid_hold_" .. i, x, y, w, h, function(ges)
                    local anchor = Geom:new{ x = x, y = y, w = w, h = h }
                    if self:selecting() then self:toggleSelect(item) return end
                    -- (the ones on the pages of Home are in any folder: they are not for the actions of this one)
                    if kind == "books" and (self:inFiles() or self:inCollection() or self:inUncollected()) then
                        self:holdBook(item, anchor, ges.pos.x)
                    elseif self.onHoldFile then
                        self.onHoldFile(item, anchor, ges.pos.x)
                    end
                end)
            end
        else
            park(home, "shelf_grid_" .. i)
            parkHold(home, "shelf_grid_hold_" .. i)
        end
    end
end

return LibraryShelf
