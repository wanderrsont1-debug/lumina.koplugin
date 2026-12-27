-- lumina/ui/mybooks.lua — Lumina
-- My Books screen, laid out like the e-reader's own library: the shared status bar, the
-- Books / Authors / Series / Collections / Genres / Files tabs (which of them
-- are on, and in what order, is set in Settings > Library > Tabs; see
-- data/tabs.lua) over a light rule, a row of
-- pills, then a page of rows (a thin separator under each folder row). Swipe the list
-- up or down, or tap the arrows beside the page number, to move through the list. Bottom nav is shared with the other
-- screens.
--
-- Views:
--   Books tab         book rows; the adjust button opens the View sheet
--                     (view_sheet.lua, the same as on Home): Grid / List, and
--                     Sort & Filter (status, sort, A-Z, language)
--   other tabs        author / series / collection / genre rows; adjust has
--                     Grid / List and A-Z / Z-A
--   Files tab         the folders one inside the other, or an index of them
--                     beside the books (folder_index.lua)
--   a tapped group    that group's book rows; the tabs give their place to a
--                     header with a back button and the group's name
-- Filters that are on show as black pills after a round X button that turns
-- them all off: beside the grey pill on Files, in its place elsewhere (it goes
-- to More). They page with a chevron or a swipe when they do not fit.
-- A book row opens the book; its "…" opens KOReader's own book menu (status,
-- delete, and so on), the same menu as a long-press in the file browser.
-- A long-press on a collection or a folder opens Lumina's own row of options
-- (book_menu.lua): rename, add books, remove / set as home, delete; renaming
-- uses rename_prompt.lua and every confirmation uses confirm_sheet.lua.
--
-- Split in three files: this one (the screen: layout, tabs, lists, grid, taps,
-- selection mode, the More menu), mybooks_collections.lua (what collections
-- can do) and mybooks_files.lua (the Files tab: folders, copy / move / delete).

local Blitbuffer      = require("ffi/blitbuffer")
local ButtonDialog    = require("ui/widget/buttondialog")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device          = require("device")
local FrameContainer  = require("ui/widget/container/framecontainer")
local Geom            = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan  = require("ui/widget/horizontalspan")
local InputContainer  = require("ui/widget/container/inputcontainer")
local InputDialog     = require("ui/widget/inputdialog")
local LeftContainer   = require("ui/widget/container/leftcontainer")
local LineWidget      = require("ui/widget/linewidget")
local OverlapGroup    = require("ui/widget/overlapgroup")
local Alphabet        = require("lumina.data.alphabet")
local BookLen         = require("lumina.data.booklen")
local OptionSheet     = require("lumina.ui.option_sheet")
local ViewSheet       = require("lumina.ui.view_sheet")
local UsualRow        = require("lumina.ui.usual_row")
local RightContainer  = require("ui/widget/container/rightcontainer")
local TextBoxWidget   = require("ui/widget/textboxwidget")
local TextWidget      = require("ui/widget/textwidget")
local UIManager       = require("ui/uimanager")
local VerticalGroup   = require("ui/widget/verticalgroup")
local VerticalSpan    = require("ui/widget/verticalspan")
local Widget          = require("ui/widget/widget")
local _               = require("lumina.i18n")
local lfs             = require("libs/libkoreader-lfs")
local Clipboard       = require("lumina.data.clipboard")
local LuminaCovers    = require("lumina.data.covers")
local LuminaFonts     = require("lumina.data.fonts")
local LuminaStats     = require("lumina.data.stats")
local LuminaDates     = require("lumina.data.dates")
local LuminaPrefs     = require("lumina.data.prefs")
local LuminaLibrary   = require("lumina.data.library")
local LuminaMyBooksData = require("lumina.data.mybooks")
local BookLang        = require("lumina.data.booklang")
local BookType        = require("lumina.data.booktype")
local Genres          = require("lumina.data.genres")
local LuminaTabs      = require("lumina.data.tabs")
local LibraryViews    = require("lumina.data.library_views")
local Pins            = require("lumina.data.pins")
local LuminaNav       = require("lumina.ui.nav")
local LuminaMetrics   = require("lumina.ui.metrics")
local CoverBadge      = require("lumina.ui.cover_badge")
local ProgressTag     = require("lumina.ui.progress_tag")
local LuminaReader    = require("lumina.ui.reader")
local LuminaTaps      = require("lumina.ui.taps")
local LuminaWidgets   = require("lumina.ui.widgets")
local Rounded         = require("lumina.ui.rounded")
local BookRow         = require("lumina.ui.book_row")
local GroupPage       = require("lumina.ui.group_page")
local BookState       = require("lumina.ui.book_state")
local Pictures        = require("lumina.ui.pictures")
local FolderCard      = require("lumina.ui.folder_card")
local FolderIndex     = require("lumina.ui.folder_index")
local Folders         = require("lumina.data.folders")
local GroupCard       = require("lumina.ui.group_card")
local CoverProgress   = require("lumina.ui.cover_progress")
local CoverRow        = require("lumina.ui.cover_row")
local CaseCard        = require("lumina.ui.case_card")
local SeriesCase      = require("lumina.data.series_case")
local Spine           = require("lumina.ui.spine")
local GroupProgress   = require("lumina.ui.group_progress")
local GroupMenu       = require("lumina.ui.group_menu")
local PinMark         = require("lumina.ui.pin_mark")
local Toast           = require("lumina.ui.toast")

local Screen = Device.screen

local COVER_RATIO = 1.5  -- height / width of a book cover
local GROUP_RATIO = 1.38 -- the least of it for the cover of a group in grid view
local PAGE_TURNS_PER_FLASH = 10  -- see refreshList

-- Status, rating, type, language, sort and A-Z / Z-A belong to the tab they were chosen on:
-- { books = { filter = "reading", sort = "recent" }, authors = {...} }, kept between
-- sessions under this key.
local BY_TAB_KEY = "lumina_mybooks_by_tab"
local TAB_FIELDS = { filter = true, lang = true, kind = true, rating = true, sort = true, alpha = true }

-- Older versions had one of each for all the tabs, under these keys. What was
-- chosen then goes to the Books tab (see loadByTab).
local FILTER_KEY     = "lumina_mybooks_filter"      -- status: all / reading / unread / finished
local SORT_KEY       = "lumina_mybooks_sort"        -- recent / oldest / added_newest / added_oldest
local ALPHA_KEY      = "lumina_mybooks_alpha"       -- az / za
local LANG_KEY       = "lumina_mybooks_lang"        -- a language code, e.g. "ES"
local TYPE_KEY       = "lumina_mybooks_type"        -- book / comic / document
local GROUP_SORT_KEY = "lumina_mybooks_group_sort"

-- Older versions saved one sort that also held the title order; its new homes.
local OLD_SORTS = {
    opened_desc = { sort = "recent" },
    added_desc  = {},
    added_asc   = { sort = "added_oldest" },
    title_asc   = { alpha = "az" },
    title_desc  = { alpha = "za" },
}

-- Tabs shown: the ones that are on in Settings > Library > Tabs, in the
-- order set there. { id, text }
local function visibleTabs()
    local out = {}
    for _i, tab in ipairs(LuminaTabs.enabledList()) do
        out[#out + 1] = { id = tab.id, text = tab.label }
    end
    return out
end

local fileChooser  -- defined with the book menu, used by the Files tab too

local LuminaMyBooks = InputContainer:extend{
    -- Not modal: KOReader menus and dialogs (also non-modal) must be able to
    -- open on top of this screen.
    covers_fullscreen = true,
    -- Shows book covers: asks the e-ink controller to dither its refreshes,
    -- so cover images come out smooth instead of banded.
    dithered = true,
    name = "lumina_mybooks",
    lumina_tab = "books",
}
LuminaWidgets.addScreenEvents(LuminaMyBooks)

-- Background of the pills: a pale gray, so black text on it stays easy to
-- read. Falls back to COLOR_LIGHT_GRAY if Color8 is missing.
local function pillColor()
    local ok, c = pcall(function() return Blitbuffer.Color8(0xDD) end)
    if ok and c then return c end
    return Blitbuffer.COLOR_LIGHT_GRAY
end

local function readChoice(key, valid, default)
    local v = G_reader_settings and G_reader_settings:readSetting(key)
    for _i, id in ipairs(valid) do
        if id == v then return v end
    end
    return default
end

-- Saves a choice; nil removes it (nothing chosen).
local function saveChoice(key, value)
    if not G_reader_settings then return end
    if value == nil then G_reader_settings:delSetting(key) else G_reader_settings:saveSetting(key, value) end
end

-- The saved sort and alphabetical order, with the older single sort turned
-- into the two choices of today.
local function loadSort()
    local stored = G_reader_settings and G_reader_settings:readSetting(SORT_KEY)
    local alpha = readChoice(ALPHA_KEY, { "az", "za" }, nil)
    local old = OLD_SORTS[stored]
    if old then
        local sort = old.sort
        alpha = old.alpha or alpha
        saveChoice(SORT_KEY, sort)
        saveChoice(ALPHA_KEY, alpha)
        return sort, alpha
    end
    return readChoice(SORT_KEY, LuminaMyBooksData.VIEW_SORTS, nil), alpha
end

-- The choices of each tab. The first time, the older ones shared by all the tabs.
local function loadByTab()
    if not G_reader_settings then return {} end
    local saved = G_reader_settings:readSetting(BY_TAB_KEY)
    if type(saved) == "table" then return saved end
    local sort, alpha = loadSort()
    local filter = readChoice(FILTER_KEY, LuminaMyBooksData.FILTERS, "all")
    saved = { books = {
        filter = (filter ~= "all") and filter or nil,
        lang = G_reader_settings:readSetting(LANG_KEY),
        kind = readChoice(TYPE_KEY, BookType.TYPES, nil),
        sort = sort, alpha = alpha,
    } }
    G_reader_settings:saveSetting(BY_TAB_KEY, saved)
    for _i, key in ipairs({ FILTER_KEY, SORT_KEY, ALPHA_KEY, LANG_KEY, TYPE_KEY }) do
        G_reader_settings:delSetting(key)
    end
    return saved
end

-- `v` when it is one of `valid`, else nil.
local function oneOf(v, valid)
    for _i, id in ipairs(valid) do
        if id == v then return v end
    end
    return nil
end

local function countText(n)
    if n == 1 then return _("1 book") end
    return n .. _(" books")
end

-- Index of the rectangle in `hits` that contains point `pos`, or nil.
local function hitIndex(hits, pos)
    for i, r in ipairs(hits or {}) do
        if pos.x >= r.x and pos.x < r.x + r.w and pos.y >= r.y and pos.y < r.y + r.h then
            return i
        end
    end
    return nil
end

-- The first books of a group, as many as its card can show.
local function firstFiles(books)
    local files = {}
    for i = 1, math.min(#books, GroupCard.MOST) do files[i] = books[i].file end
    return files
end

-- Rows per page chosen in Settings > Library, or nil for Automatic.
local function rowsPref(key, lo, hi)
    local ok, v = pcall(LuminaPrefs.get, key)
    v = ok and tonumber(v) or nil
    if not v then return nil end
    return math.max(lo, math.min(hi, math.floor(v)))
end

-- Book rows per page (View: list). Automatic works like Home's shelf (see
-- LibraryShelf:fitScale): a row has a natural height; one more row is fitted
-- in by shrinking the rows up to 12%, otherwise the rows keep that height and
-- the last one takes what is left over (the list always ends at the nav bar).
function LuminaMyBooks:listRowsCount(L)
    local n = rowsPref("library_list_rows", 1, 12)
    if n then return math.min(n, self:maxListRows(L)) end
    -- (from the short side of the screen: a row is as tall held either way,
    -- and the width of a landscape screen would make the rows far too tall)
    local natural = math.floor(math.min(L.W, L.H) * 0.165)
    local total = L.list_h + L.line_h
    local up = math.max(1, math.ceil(total / (natural + L.line_h)))
    local n = up
    if total / up - L.line_h < natural * 0.88 then n = math.max(1, up - 1) end
    -- never outside what Settings offers for a fixed count
    n = math.max(LuminaPrefs.COVER_ROWS_MIN or 3, math.min(LuminaPrefs.COVER_ROWS_MAX or 8, n))
    return math.min(n, self:maxListRows(L))
end

-- The most book rows a page can hold without their text running into each
-- other: a row has to be as tall as its lines (one-line title, author and series
-- and what is known of it) plus some air. A count chosen in Settings can ask for
-- more than a short screen (landscape) has room for; the rows would then be
-- squeezed and the lines would be drawn on top of one another.
function LuminaMyBooks:maxListRows(L)
    local function h(face, bold)
        local t = TextWidget:new{ text = "Ag", face = face, bold = bold }
        local th = t:getSize().h
        t:free()
        return th
    end
    local content = h(LuminaWidgets.titleFace(17), true)                           -- title, one line
        + h(LuminaWidgets.secondaryFace(14)) + Screen:scaleBySize(1)             -- author
        + h(LuminaWidgets.face(13)) + 2 * Screen:scaleBySize(1) + Screen:scaleBySize(5)  -- pages, last opened
    local min_row_h = content + 2 * Screen:scaleBySize(6)      -- (more air than the cover has, so that the text is not crowded)
    return math.max(1, math.floor((L.list_h + L.line_h) / (min_row_h + L.line_h)))
end

-- Everything in the layout that depends on the rows per page (and so on the
-- settings): the list rows, the grid cells and the sizes inside a row. It runs
-- when the screen is made and again when a setting changes.
function LuminaMyBooks:layoutRows()
    local L = self.L
    -- n rows fill the list exactly, with a separator between rows but none
    -- after the last, so the last row ends right at the bottom nav. A slot
    -- is a row plus the separator under it.
    -- The usual rows (with covers): the count set in Settings > Library > View: list,
    -- or worked out to fit (see listRowsCount) when that is Automatic. In the other
    -- formats of the list, as many as fit (see book_row.lua).
    -- Group rows (authors etc., text only): as many as fit at 76 px.
    local function rowsOf(n)
        local row_h = math.floor((L.list_h - (n - 1) * L.line_h) / n)
        return n, row_h + L.line_h, row_h
    end
    L.row_look = LibraryViews.look(self.tab or "books")     -- (none: only the grid is being measured, see measureGrid)
    L.per_page, L.slot_h, L.row_h = rowsOf(L.row_look == "rows" and self:listRowsCount(L)
        or BookRow.count(L.row_look, L.list_h, L.line_h))
    L.gper_page, L.gslot_h, L.grow_h = rowsOf(math.max(1,
        math.floor((L.list_h + L.line_h) / (Screen:scaleBySize(76) + L.line_h))))
    -- (few rows are taller, see followFew)
    if L.few_h then L.row_h, L.slot_h = L.few_h, L.few_h + L.line_h end

    -- Grid (Books tab, grid view): 4 covers a row, as many rows as fit down to
    -- the nav bar. A book cell is its cover and, under it, how far
    -- the book is (see progress_tag.lua). A series cell has under the cover how
    -- much of it was read (see group_progress.lua) and its name.
    L.grid_gap_x  = Screen:scaleBySize(18)
    -- (with the progress on the covers, or not shown, it is only what sets the rows apart)
    L.grid_tag_h  = Screen:scaleBySize(LuminaPrefs.progressLook() == "under" and 18 or 9)
    -- Room kept free under the grid, so it does not sit right on the nav bar.
    L.grid_bottom_gap = Screen:scaleBySize(10)
    -- ...and over it (taken from the room under it, see gridLead).
    L.grid_top = Screen:scaleBySize(FolderCard.ABOVE_DP)
    L.grid_text_gap = Screen:scaleBySize(6)
    L.grid_status_h = TextWidget:new{ text = "Ag", face = LuminaWidgets.face(14) }:getSize().h
    -- Under the cover of a group: how much of it was read, and its name on up to two lines.
    L.gcount_h = Screen:scaleBySize(20)
    local name = TextBoxWidget:new{ text = "A\nA", face = LuminaWidgets.face(13), width = L.content_w, line_height = 0 }
    L.gname_h = name:getSize().h
    name:free()
    L.grid_h      = L.list_h - L.grid_bottom_gap
    -- Names: rows as low as a finger can still hit, down to the same place.
    do
        local n = math.max(1, math.floor((L.grid_h + L.line_h) / (Screen:scaleBySize(40) + L.line_h)))
        L.nper_page = n
        L.nrow_h = math.floor((L.grid_h - (n - 1) * L.line_h) / n)
        L.nslot_h = L.nrow_h + L.line_h
    end
    -- The grid is as wide as the list rows.
    L.grid_w      = L.list_w
    -- Columns: as many covers as the width allows, but with the height of the
    -- tallest cell (a group, with its name under the cover, and a line to spare) in
    -- mind, so that at least two rows always fit. Portrait e-readers get 4, a
    -- big screen or landscape gets more. The same columns serve books and
    -- groups, so the grid does not jump when you change tab.
    -- (aiming for the width a cover has held upright, so landscape does not
    -- fit twice the columns with covers half the size)
    local group_gap_y = Screen:scaleBySize(10)   -- (the name is under the cover: it already sets the rows apart)
    L.grid_cols   = LuminaMetrics.gridCols(L.list_w, L.grid_gap_x, L.grid_h, group_gap_y,
        L.grid_text_gap + 2 * L.grid_status_h, 0, nil,
        LuminaMetrics.portraitCoverW(L.W - L.content_w, L.grid_gap_x))
    -- Settings > Library > Covers per page: the columns and rows chosen there.
    -- (measuring: only asking how another choice would come out, see measureGrid)
    local chosen_rows, chosen_size, custom
    do
        local grid
        if self.measuring then
            grid = self.measuring.grid
        else
            grid = LuminaPrefs.libraryGrid(LuminaMetrics.isLandscape())
        end
        if grid then L.grid_cols, chosen_rows, chosen_size, custom = LuminaPrefs.gridParts(grid) end
        L.grid_chosen = grid ~= nil
        if grid and L.index_w then      -- (beside the index: as many as keep the covers of about that size)
            L.grid_cols = math.max(2, math.floor(L.grid_cols * L.list_w / L.content_w + 0.5))
        end
    end
    L.grid_cell_w = math.floor((L.grid_w - (L.grid_cols - 1) * L.grid_gap_x) / L.grid_cols)
    -- Cover height, cell height, rows and cells per page for a cell with
    -- `extra` of height under its cover and `gap` between rows. `least_size`: how small
    -- (of their full size) the covers may get to make room for one more row.
    local function gridSet(extra, gap, least_size)
        local nat_cover = math.floor(L.grid_cell_w * COVER_RATIO)
        local nat_cell = nat_cover + extra
        local avail = L.grid_h + gap
        local rows, cover_h
        if chosen_rows then
            -- The covers are as wide as their column, or as tall as the rows let them be.
            -- With text under them (series, authors...) that can leave them tiny: a row less.
            rows = chosen_rows
            local least = nat_cover * 0.6
            if custom then least = math.min(least, math.floor(LuminaMetrics.minCoverW() * COVER_RATIO)) end
            while true do
                cover_h = math.min(nat_cover, math.floor((L.grid_h - (rows - 1) * gap) / rows) - extra)
                if rows == 1 or cover_h >= least then break end
                rows = rows - 1
            end
            if custom then
                cover_h = math.max(math.min(cover_h, math.floor(least)), math.floor(cover_h * chosen_size / 100))
            end
            -- the height that is left goes between the rows
            if rows > 1 then
                local spare = L.grid_h - rows * (cover_h + extra) - (rows - 1) * gap
                gap = gap + math.max(0, math.min(math.floor(spare / (rows - 1)), Screen:scaleBySize(28)))
            end
        else
            -- Automatic, as on Home (LibraryShelf:fitScale): the covers shrink
            -- by up to 20% when that makes one more row fit; otherwise they
            -- keep their size and the spare height stays empty at the bottom.
            rows = math.floor(avail / (nat_cell + gap))
            cover_h = nat_cover
            local up = math.ceil(avail / (nat_cell + gap))
            if up > rows then
                local sc = (avail / up - gap - extra) / nat_cover
                if sc >= (least_size or 0.80) and sc < 1 then
                    rows = up
                    cover_h = math.floor((L.grid_h - (rows - 1) * gap) / rows) - extra
                end
            end
        end
        -- At least two rows, as on the e-reader: when full-width covers are
        -- too tall for two, the covers shrink to fit (each still keeps its
        -- shape inside the cell).
        if rows < 2 and not chosen_rows then
            rows = 2
            cover_h = math.floor((L.grid_h - gap) / 2) - extra
        end
        -- A floor for very short screens, but never one that pushes the last
        -- row under the nav bar: it stops at what MIN_ROWS rows can hold.
        local min_rows = LuminaMetrics.MIN_ROWS
        local room_h = math.floor((L.grid_h - (min_rows - 1) * gap) / min_rows) - extra
        local floor_h = math.max(1, math.min(math.floor(L.grid_cell_w * 0.5), room_h))
        if not custom then cover_h = math.max(floor_h, cover_h) end
        local cell_h = cover_h + extra
        return { cover_h = cover_h, cell_h = cell_h, rows = rows, per_page = L.grid_cols * rows, gap = gap }
    end
    -- (what is under a book's cover already sets the rows apart)
    local function bookSet() return gridSet(L.grid_tag_h, Screen:scaleBySize(5)) end
    -- (its text is taller than a book's: the covers shrink a little more before a row is lost)
    local function groupSet()
        return gridSet(L.gcount_h + L.gname_h + Screen:scaleBySize(2), Screen:scaleBySize(4), 0.70)
    end
    L.grid_books  = bookSet()
    L.grid_groups = groupSet()
    -- The covers are often narrower than their cell: the rows have to fit the
    -- height, so the cover shrinks (it keeps its shape) and the width it frees
    -- would only be empty space between the books. Work the columns out again
    -- from the width the covers really have, so more of them fit across (a few
    -- passes at most: each pass can only add columns).
    local base_gap_x = L.grid_gap_x
    local max_cols = L.grid_cols * 2
    for _pass = 1, chosen_rows and 0 or 3 do
        local cw = math.floor(L.grid_books.cover_h / COVER_RATIO)
        if cw >= L.grid_cell_w * 0.92 then break end
        local cols = math.min(max_cols, (LuminaMetrics.fitRow(L.grid_w, base_gap_x, cw, L.grid_cols)))
        if cols <= L.grid_cols then break end
        L.grid_cols   = cols
        L.grid_cell_w = math.floor((L.grid_w - (cols - 1) * base_gap_x) / cols)
        L.grid_books  = bookSet()
        L.grid_groups = groupSet()
    end
    -- What is left over goes between the covers (cells as wide as the covers
    -- are), so a row still spans the whole width, with the first cover at the
    -- left edge and the last one at the right edge.
    do
        local cw = math.min(L.grid_cell_w, math.floor(L.grid_books.cover_h / COVER_RATIO))
        if L.grid_cols > 1 and cw >= 1 and cw < L.grid_cell_w then
            L.grid_cell_w = cw
            L.grid_gap_x = math.max(base_gap_x, math.floor((L.grid_w - L.grid_cols * cw) / (L.grid_cols - 1)))
        end
    end
    L.grid_cover_h, L.grid_cell_h = L.grid_books.cover_h, L.grid_books.cell_h
    L.grid_rows, L.grid_per_page = L.grid_books.rows, L.grid_books.per_page
    L.grid_gap_y  = L.grid_books.gap
    L.y_grid_end  = L.y_list + L.grid_top + L.grid_h

    -- Right column: only the "…" (or the box of selection mode).
    L.right_w  = Screen:scaleBySize(26)
    L.thumb_h = L.row_h - 2 * (L.row_look == "rows" and L.row_pad or BookRow.pad(L.row_look))
    L.thumb_w = math.floor(L.thumb_h / COVER_RATIO)
    L.text_w  = L.list_w - L.thumb_w - 2 * L.col_gap - L.right_w
end

function LuminaMyBooks:init()
    local W, H = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = W, h = H }

    if Device:hasKeys() then
        -- Page-turn buttons (on the device or a connected remote) move
        -- through the list like swipes do.
        self.key_events = {
            Back = { { Device.input.group.Back } },
            NextListPage = { { Device.input.group.PgFwd } },
            PrevListPage = { { Device.input.group.PgBack } },
        }
    end

    self.by_tab     = loadByTab()
    self:setTab(LuminaTabs.first())
    self.group      = nil  -- the author / series / collection / genre being shown
    self.group_sort = readChoice(GROUP_SORT_KEY, LuminaMyBooksData.GROUP_SORTS, "name_asc")
    self.page       = 1
    self.books      = LuminaMyBooksData.getBooks()

    self:setupLayout()

    Clipboard.exitSelect()
    self:hookFileManager()
    self:restoreState(self.restore)
    self:applyList()
    self[1] = self:build()
    self:ensureCovers()
end

-- The bands of the screen, from its size. layoutRows() adds what depends on the settings.
local function bands()
    local W, H = Screen:getWidth(), Screen:getHeight()
    -- Fixed layout. Every band has a set height except the list, which takes
    -- what is left between the pills and the bottom nav.
    local bar = LuminaMetrics.statusBar()
    local margin = bar.margin
    local L = {
        W = W, H = H,
        margin     = margin,
        top        = bar.top,
        content_w  = W - 2 * margin,
        list_x     = margin,
        status_h   = bar.h,
        tabs_gap   = Screen:scaleBySize(12),
        tabs_h     = Screen:scaleBySize(40),
        tab_bar_h  = Screen:scaleBySize(3),   -- black bar under the selected tab
        tab_rule_h = Screen:scaleBySize(2),   -- light rule under all the tabs
        tab_gap    = Screen:scaleBySize(26),
        pills_gap  = Screen:scaleBySize(12),
        pills_h    = Screen:scaleBySize(38),
        pill_gap   = Screen:scaleBySize(10),
        pill_pad   = Screen:scaleBySize(12),
        list_gap   = Screen:scaleBySize(10),
        line_h     = Screen:scaleBySize(1),
        list_bottom_gap = 0,  -- the last row's own padding is the gap to the nav
        icons_shift = Screen:scaleBySize(10),  -- how far the buttons over the list go into the right margin
        row_pad    = Screen:scaleBySize(3),
        col_gap    = Screen:scaleBySize(16),
        dots_w     = Screen:scaleBySize(64),  -- tap width of a row's "…"
        chevron    = Screen:scaleBySize(24),
    }
    L.y_tabs   = L.top + L.status_h + L.tabs_gap
    L.y_pills  = L.y_tabs + L.tabs_h + L.pills_gap
    L.y_list   = L.y_pills + L.pills_h + L.list_gap
    L.list_h   = H - LuminaNav.height() - L.list_bottom_gap - L.y_list
    -- The rows take the whole content width: the page is told and turned from
    -- the row of pills (see pagerItems), not from a bar beside the list.
    L.list_w   = L.content_w
    return L
end

-- The space over the first row of the grid: with the covers per page chosen in Settings, what few rows
-- leave is half over them and half under. (Automatic fills the page as far as it can.) Always
-- L.grid_top at least, for the sheets that peek out over the card of a folder.
local function gridLead(L, rows, cell_h, gap)
    if not L.grid_chosen then return L.grid_top end
    return L.grid_top + math.max(0, math.floor((L.grid_h - rows * cell_h - (rows - 1) * gap) / 2))
end

-- How a page of books comes out in grid view with that grid (Settings > Library > Covers per
-- page; nil: the automatic one), see ui/grid_picker.lua.
function LuminaMyBooks.measureGrid(grid)
    local screen = setmetatable({ L = bands(), measuring = { grid = grid } }, { __index = LuminaMyBooks })
    screen:layoutRows()
    local L, set = screen.L, screen.L.grid_books
    return {
        width = L.grid_w, height = L.grid_top + L.grid_h, cols = L.grid_cols, rows = set.rows,
        w = math.min(L.grid_cell_w, math.floor(set.cover_h / COVER_RATIO)), h = set.cover_h, gap = L.grid_gap_x,
        first = gridLead(L, set.rows, set.cell_h, set.gap), pitch = set.cell_h + set.gap,
    }
end

-- Everything that depends on the size of the screen: the bands, the rows or
-- grid, and the tap zones (they sit at fixed places). Runs when the screen is
-- made and again, in place, when the screen is rotated (see relayout).
function LuminaMyBooks:setupLayout()
    local W, H = Screen:getWidth(), Screen:getHeight()
    self.dimen.w, self.dimen.h = W, H

    self:measureAll()
    local L = self.L
    self.prefs_rev = LuminaPrefs.revision()
    self.bars_sig = LuminaPrefs.barsSignature()

    -- Swipe down from the top edge opens the KOReader menu.
    LuminaTaps.topMenu(self)
    -- Tabs, pills and rows change with the view, so each band has one tap
    -- zone that looks up what is under the finger when it fires.
    LuminaTaps.add(self, "LuminaTabs", 0, L.y_tabs, W, L.tabs_h, function(ges)
        local i = hitIndex(self.tab_hits, ges.pos)
        if not i then return end
        if self:inGroupView() then
            self:closeGroup()   -- the header: back to the list
        else
            self:showTab(visibleTabs()[i].id)
        end
    end)
    LuminaTaps.add(self, "LuminaPills", 0, L.y_pills, W, L.pills_h, function(ges)
        local i = hitIndex(self.pill_hits, ges.pos)
        if i then self.pill_actions[i](self.pill_hits[i]) end
    end)
    LuminaTaps.add(self, "LuminaList", 0, L.y_list, W, L.list_h, function(ges)
        if self:showsIndex() and FolderIndex.tap(self, ges.pos) then return end
        self:onListTap(ges.pos)
    end)
    LuminaTaps.hold(self, "LuminaListHold", 0, L.y_list, W, L.list_h, function(ges)
        if self:showsIndex() and FolderIndex.hold(self, ges.pos) then return end
        self:onListHold(ges.pos)
    end)
    self:registerTouchZones({
        {
            id = "LuminaListSwipe",
            ges = "swipe",
            screen_zone = {
                ratio_x = 0, ratio_y = L.y_list / H,
                ratio_w = 1, ratio_h = L.list_h / H,
            },
            handler = function(ges)
                -- Like scrolling: swipe up for the next page, down for the
                -- previous one, in the list and in the grid. Sideways swipes
                -- do nothing.
                -- Other directions (diagonals) are left for KOReader's own
                -- gestures (see addScreenEvents).
                local d = ges.direction
                if (d == "north" or d == "south") and self:showsIndex() and FolderIndex.swipe(self, ges) then return true end
                if d == "north" then
                    self:goToPage(self.page + 1)
                elseif d == "south" then
                    self:goToPage(self.page - 1)
                else
                    return false
                end
                return true
            end,
        },
    })
    -- A swipe along the row of pills turns the page of black pills. While filters
    -- are on, this band keeps every swipe that starts on it: whatever it does
    -- not use (a single page of pills, a slanted swipe, a multiswipe, two fingers)
    -- would go on to KOReader's own gestures, and a gesture such as rotate
    -- would fire while the user is only sliding the pills.
    local function pillsSwipe(ges)
        if not self.pill_filtering then return false end
        if ges.ges == "two_finger_swipe" then return true end
        local d = ges.direction
        if ges.ges == "multiswipe" and type(ges.multiswipe_directions) == "string" then
            d = ges.multiswipe_directions:match("^(%S+)")
        end
        if type(d) ~= "string" then return true end
        if d:find("west", 1, true) then
            self:turnPillPage(1)       -- left, also slanted: the next page
        elseif d:find("east", 1, true) then
            self:turnPillPage(-1)      -- right, also slanted: the previous page
        elseif ges.ges == "swipe" then
            return false               -- straight up or down: left to KOReader
        end
        return true
    end
    local pills_zone = {
        ratio_x = 0, ratio_y = L.y_pills / H,
        ratio_w = 1, ratio_h = L.pills_h / H,
    }
    self:registerTouchZones({
        { id = "LuminaPillsSwipe",      ges = "swipe",            screen_zone = pills_zone, handler = pillsSwipe },
        { id = "LuminaPillsMultiswipe", ges = "multiswipe",       screen_zone = pills_zone, handler = pillsSwipe },
        { id = "LuminaPillsTwoFinger",  ges = "two_finger_swipe", screen_zone = pills_zone, handler = pillsSwipe },
    })
end

-- The measures of the screen. The Files tab with its index has its own (see pickLayout), made when they are needed.
function LuminaMyBooks:measureAll()
    self.full, self.beside = bands(), nil
    self.L = self.full
    self:layoutRows()
end

-- True when the Files tab is open and has its index (see folder_index.lua).
function LuminaMyBooks:showsIndex()
    return self.tab == "files" and FolderIndex.on()
end

function LuminaMyBooks:pickLayout()
    if self:showsIndex() then
        if not self.beside then
            self.beside = FolderIndex.bands(self.full)
            self.L = self.beside
            self:layoutRows()
        end
        self.L = self.beside
    else
        self.L = self.full
    end
    -- (each tab has its own format of the list, and the rows depend on it)
    if self.L.row_look ~= LibraryViews.look(self.tab) then self:layoutRows() end
end

-- The screen was rotated or resized: lay it out again at the new size and
-- build the page. The first item on screen stays on screen.
function LuminaMyBooks:relayout()
    local first = (self.page - 1) * self:perPage()
    self:setupLayout()
    self:pickLayout()
    self.page = math.floor(first / math.max(1, self:perPage())) + 1
    self:applyList()
    self[1] = self:build()
    self:ensureCovers()
end

-- What to restore when coming back from a book opened here (session.lua).
function LuminaMyBooks:getReturnState()
    return {
        tab = self.tab,
        group_key = self.group and self.group.key,
        page = self.page,
        case = self.case,
        group_page = self.group_page,
        folder = self.folder,
        loose = self.loose,
    }
end

-- Puts back the tab, open group and page from getReturnState(). The page is
-- clamped by applyList afterwards, in case the list got shorter.
function LuminaMyBooks:restoreState(state)
    if type(state) ~= "table" then return end
    for _i, tab in ipairs(visibleTabs()) do
        if tab.id == state.tab then self:setTab(tab.id) end
    end
    if self.tab ~= "books" and state.group_key then
        self.group = self:findGroup(self.tab, state.group_key)
    end
    self.folder = type(state.folder) == "string" and state.folder or nil
    self.loose = state.loose == true or nil
    self.case = type(state.case) == "table" and self:hasCases() and state.case or nil
    self.page = tonumber(state.page) or 1
    self.group_page = tonumber(state.group_page)
end

-- Makes `id` the open tab, with its view, and the filters and the order chosen on it. Every change
-- of tab goes through here.
function LuminaMyBooks:setTab(id)
    self.tab = id
    self.view = LibraryViews.of(id)
    local c = self.by_tab[id] or {}
    self.filter = oneOf(c.filter, LuminaMyBooksData.FILTERS) or "all"
    self.kind   = oneOf(c.kind, BookType.TYPES)
    self.lang   = (type(c.lang) == "string" and c.lang ~= "") and c.lang or nil
    self.rating = oneOf(c.rating, LuminaMyBooksData.RATINGS)
    self.sort   = oneOf(c.sort, LuminaMyBooksData.VIEW_SORTS)
    self.alpha  = oneOf(c.alpha, { "az", "za" })
    self.pill_page = 1
end

-- Keeps the filters and the order of the open tab.
function LuminaMyBooks:saveTabChoices()
    self.by_tab[self.tab] = {
        filter = (self.filter ~= "all") and self.filter or nil,
        kind = self.kind, lang = self.lang, rating = self.rating, sort = self.sort, alpha = self.alpha,
    }
    saveChoice(BY_TAB_KEY, self.by_tab)
end

-- True on the Authors, Series and Collections lists (not inside a group).
function LuminaMyBooks:showsGroups()
    return self.tab ~= "books" and self.tab ~= "files" and not self.group
end

-- Rows per page, slot height and row height for the current view. Authors,
-- Series and Collections all show a cover on each row, like the book rows, so
-- they use the same taller rows.
function LuminaMyBooks:rowSize()
    local L = self.L
    if self:isNames() then return L.nper_page, L.nslot_h, L.nrow_h end
    return L.per_page, L.slot_h, L.row_h
end

-- True when the picture of the groups of this tab is a card, with their name and count on it (see group_card.lua).
function LuminaMyBooks:groupCards()
    return LuminaPrefs.groupLook(self.tab ~= "collections") == "sheets"
end

-- The rows of a list that does not fill a page share its height, so they are taller. Everything in a row depends on it:
-- it is measured again when it changes. (The number of rows chosen in Settings comes first.)
function LuminaMyBooks:followFew()
    local L, h = self.L, nil
    local chosen = L.row_look == "rows" and rowsPref("library_list_rows", 1, 12)
    if self.view == "list" and not chosen and #self.list < L.per_page then
        local usual = math.floor((L.list_h + L.line_h) / L.per_page) - L.line_h
        h = BookRow.share(L.row_look, L.list_h, #self.list, L.line_h)
        if h and h <= usual then h = nil end
    end
    if h ~= L.few_h then
        L.few_h = h
        self:layoutRows()
    end
end

-- How the groups of this tab fill the page as cards when there are only a few (see group_page.lua), or nil.
function LuminaMyBooks:fewGroups()
    local L = self.L
    if L.grid_chosen or not self:isGrid() or not self:showsGroups() then return nil end
    return GroupPage.measure(L.grid_w, L.grid_h, #self.list)
end

function LuminaMyBooks:perPage()
    self:followFew()
    if self:isGrid() then
        self:useGridSet()
        local few = self:fewGroups()
        return few and few.cols * few.rows or self.L.grid_per_page
    end
    return (self:rowSize())
end

-- The grid measures for what is shown: book cells (cover and progress) or series
-- cells (cover and name).
function LuminaMyBooks:useGridSet()
    local L = self.L
    -- Cards have their name and count on them (like a folder of the Files
    -- tab), so they take the cover-only cells: with the room for text under
    -- each, a card came out far taller than a book.
    local groups = self:showsGroups() and not self:groupCards()
    local set = groups and L.grid_groups or L.grid_books
    L.grid_cover_h, L.grid_cell_h = set.cover_h, set.cell_h
    L.grid_rows, L.grid_per_page, L.grid_gap_y = set.rows, set.per_page, set.gap
    if groups then
        -- The cells were measured before the columns were made as wide as the
        -- covers (see the end of the layout), so a group's cover could come
        -- out much taller than a book's. Keep it the shape of a cover; the
        -- height this saves lets more rows fit (unless Settings fixes them).
        local cover_h = math.min(set.cover_h, math.floor(L.grid_cell_w * COVER_RATIO))
        if cover_h < set.cover_h then
            local extra = set.cell_h - set.cover_h
            L.grid_cover_h, L.grid_cell_h = cover_h, cover_h + extra
            if not L.grid_chosen then
                local rows = math.max(set.rows,
                    math.floor((L.grid_h + L.grid_gap_y) / (L.grid_cell_h + L.grid_gap_y)))
                L.grid_rows, L.grid_per_page = rows, L.grid_cols * rows
            end
        end
    end
    L.grid_lead = gridLead(L, L.grid_rows, L.grid_cell_h, L.grid_gap_y)
end

-- True when grid view is chosen (on every tab, Files too). On Authors, Series
-- and Collections it covers both the list of groups and the books of one; on
-- Files, the folders (a grey tile with a folder) and the books.
function LuminaMyBooks:isGrid()
    return self.view == "grid"
end

-- True when the view is Names: only the names of the books, authors, series... with
-- no covers and nothing else, on low rows.
function LuminaMyBooks:isNames()
    return self.view == "names"
end

-- The filters of the Sort & Filter sheet that are on: { status, lang, kind, rating },
-- each nil when not chosen. They narrow the books of every tab, Files too (there
-- they narrow the books of the open folder; its folders always stay, see
-- arrangeFolder).
function LuminaMyBooks:filtersApply()
    return true
end

function LuminaMyBooks:filters()
    if not self:filtersApply() then return {} end
    return {
        status = (self.filter ~= "all") and self.filter or nil,
        lang = self.lang,
        kind = self.kind,
        rating = self.rating,
    }
end

-- The group `key` of the Authors / Series / Collections / Genres list `kind`,
-- with the filters on, or nil when it does not exist any more. It is kept even
-- when the filters leave it with no books (it is the one that is open).
function LuminaMyBooks:findGroup(kind, key)
    for _i, g in ipairs(LuminaMyBooksData.getGroups(self.books, kind)) do
        if g.key == key then
            return LuminaMyBooksData.filterGroups({ g }, self:filters(), key)[1]
        end
    end
    return nil
end

-- Files: the entries of a folder (from listFolder: its folders, then its books)
-- with the Sort & Filter sheet applied. The filters and the sort work on the
-- books; the folders always stay (they are how you move around), above the
-- books, in name order (Z-A when that is chosen). With no sort and no A-Z / Z-A
-- chosen the books keep the order of the file names, as before.
function LuminaMyBooks:arrangeFolder(entries)
    local dirs, books = {}, {}
    for _i, e in ipairs(entries) do
        if e.is_dir then dirs[#dirs + 1] = e else books[#books + 1] = e end
    end
    books = LuminaMyBooksData.matching(books, self:filters())
    if self.sort or self.alpha then
        books = LuminaMyBooksData.arrange(books, self.sort, self.alpha)
    end
    if self.alpha == "za" then
        table.sort(dirs, function(a, b) return a.name:lower() > b.name:lower() end)
    end
    dirs = Pins.first(dirs, "files", function(dir) return dir.path end)
    for _i, b in ipairs(books) do dirs[#dirs + 1] = b end
    return dirs
end

local function seriesOf(entry) return entry.series, entry.series_index end

-- What an item of a list is pinned as (see data/pins.lua): its kind and its name; nil for a book, and for what always goes last
-- (the books with no author, or in no collection).
function LuminaMyBooks:pinOf(item)
    if item.is_dir then return "files", item.path end
    if item.case then return "series", item.name end
    if not item.books or item.unknown or item.no_collection then return nil end
    return self.tab, self.tab == "collections" and item.key or item.name
end

function LuminaMyBooks:isPinned(item)
    local kind, name = self:pinOf(item)
    return kind ~= nil and Pins.has(kind, name)
end

-- Can the books on show be in the cases of their series?
function LuminaMyBooks:hasCases()
    return self.tab == "books" or (self.group ~= nil and (self.tab == "authors" or self.tab == "genres"))
end

-- What the index and the folder that is open in it have (see folder_index.lua). With no order chosen the books are by
-- folder and by volume.
function LuminaMyBooks:indexList()
    local root, dir = self:filesRoot(), self:currentFolder()
    local dirs = {}
    for _i, e in ipairs(self:listFolder(root)) do
        if e.is_dir then dirs[#dirs + 1] = e end
    end
    self.index = FolderIndex.read(self.books, root, dirs)
    if self.loose and #self.index.loose == 0 then self.loose = nil end
    local place = {}
    for i, file in ipairs(self.index.all) do place[file] = i end
    local entries = {}
    if dir == root then
        for _i, b in ipairs(self.books) do entries[#entries + 1] = place[b.file] and b or nil end
        if self.loose then
            local _on, files = FolderIndex.scope(self.index, root, dir, true)
            local loose = {}
            for _i, file in ipairs(files) do loose[file] = true end
            for i = #entries, 1, -1 do
                if not loose[entries[i].file] then table.remove(entries, i) end
            end
        end
    else
        entries = self:listFolder(dir)
    end
    local at = {}
    for i, e in ipairs(entries) do at[e] = (e.is_dir and 0 or place[e.file] or math.huge) + i / 1e6 end
    table.sort(entries, function(a, b) return at[a] < at[b] end)
    return self:arrangeFolder(entries)
end

-- The folder `dir`, or the one its books are in when there is nothing else in it (with the index only).
function LuminaMyBooks:indexFolder(dir)
    self.loose = nil
    if not self:showsIndex() or dir == self:filesRoot() then return dir end
    local files = {}
    for i, b in ipairs(self.books) do files[i] = b.file end
    return (Folders.through(dir, files))
end

-- All books, or the ones in no folder.
function LuminaMyBooks:openRoot(loose)
    self.folder, self.loose, self.page = nil, loose or nil, 1
    self:applyList()
    self:refresh()
end

-- With the index: out of a folder that is inside another one; out of the others, to all the books.
function LuminaMyBooks:folderUp()
    local files = {}
    for i, b in ipairs(self.books) do files[i] = b.file end
    local root = self:filesRoot()
    local up = Folders.up(root == "/" and "" or root, self:currentFolder(), files)
    if #up <= #root then self:openRoot() else self:openFolder(up) end
end

-- Recomputes the list for the current view and clamps the page to it.
function LuminaMyBooks:applyList()
    self:pickLayout()
    -- The first time by length, the books are measured: say so when there are many.
    local working
    if (self.sort == "shortest" or self.sort == "longest") and not self:showsGroups()
        and BookLen.unknown(self.books) > 40 then
        working = Toast.working(_("Working…"))
    end
    if self:showsIndex() then
        self.list = self:indexList()
    elseif self.tab == "files" then
        self.list = self:arrangeFolder(self:listFolder(self:currentFolder()))
    elseif self.tab == "books" then
        local list = LuminaMyBooksData.matching(self.books, self:filters())
        self.list = LuminaMyBooksData.arrange(list, self.sort, self.alpha)
    elseif self.group then
        -- Inside an author, series, collection or genre: the Sort & Filter
        -- sheet orders its books too. With no sort and no A-Z / Z-A a
        -- collection is in title order (as in Home), the others keep their
        -- own order (a series by volume).
        if self.sort or self.alpha then
            self.list = LuminaMyBooksData.arrange(self.group.books, self.sort, self.alpha)
        elseif self.tab == "collections" then
            self.list = LuminaMyBooksData.sort(self.group.books, "title_asc")
        else
            self.list = self.group.books
        end
    else
        local groups = LuminaMyBooksData.getGroups(self.books, self.tab)
        groups = LuminaMyBooksData.filterGroups(groups, self:filters())
        self.list = Pins.first(LuminaMyBooksData.sortGroups(groups, self.group_sort), self.tab, function(group)
            local _kind, name = self:pinOf(group)
            return name
        end)
    end
    if working then Toast.dismiss(working) end
    -- The volumes of a series in its case (see data/series_case.lua): only the ones of the case that is open, or, in a
    -- grid of books, a case for each series. (In a collection the books are chosen and taken out one by one.)
    if self.case and not self:hasCases() then self.case = nil end
    if self.case then
        self.list = SeriesCase.members(self.list, self.case.key, seriesOf)
    elseif self:hasCases() and self:isGrid() and SeriesCase.on() then
        self.list = SeriesCase.gather(self.list, seriesOf)
        for _i, item in ipairs(self.list) do
            if item.case then item.books = item.members end
        end
        self.list = Pins.first(self.list, "series", function(item) return item.case and item.name end)
    end
    self.pages = math.max(1, math.ceil(#self.list / self:perPage()))
    self.page = math.max(1, math.min(self.page, self.pages))
end

-- Rebuilds the whole screen for the current view and page.
function LuminaMyBooks:build()
    local L = self.L
    self.night = Screen.night_mode
    local per_page = self:perPage()
    local first = (self.page - 1) * per_page
    self.page_items = {}
    for i = 1, per_page do
        self.page_items[i] = self.list[first + i]
    end
    -- Book rows need their reading status; read it for this page only.
    if not self:showsGroups() then
        local books = {}
        for _i, item in ipairs(self.page_items) do
            if not (item.is_dir or item.case) then books[#books + 1] = item end
        end
        LuminaMyBooksData.resolve(books)
        -- the time left is shown in the list only
        if self.view == "list" then
            local left = LuminaStats.secondsLeft(books)
            for _i, item in ipairs(books) do item.seconds_left = item.md5 and left[item.md5] or nil end
            if self.L.row_look == "rows" then
                UsualRow.fill(books, function() return LuminaMyBooksData.resolve(LuminaMyBooksData.getBooks()) end)
            end
        end
    end

    local list = self:isGrid() and self:buildGrid() or self:buildList()
    if self:showsIndex() then list = FolderIndex.build(self, list) end
    local body = FrameContainer:new{
        width = L.W, bordersize = 0,
        padding_left = L.margin, padding_right = L.margin,
        padding_top = L.top, padding_bottom = 0,
        VerticalGroup:new{
            align = "left",
            LuminaWidgets.sharedStatusBar(self),
            VerticalSpan:new{ width = L.tabs_gap },
            self:buildTabs(),
            VerticalSpan:new{ width = L.pills_gap },
            -- Always pills_h tall, also with no pills (only icons on the right),
            -- so the list keeps its place under it.
            LeftContainer:new{
                dimen = Geom:new{ w = L.content_w, h = L.pills_h },
                self:buildPills(),
            },
            VerticalSpan:new{ width = L.list_gap },
            list,
        },
    }

    return FrameContainer:new{
        width = L.W,
        height = L.H,
        bordersize = 0,
        padding = 0,
        background = Blitbuffer.COLOR_WHITE,
        OverlapGroup:new{
            dimen = Geom:new{ w = L.W, h = L.H },
            body,
            LuminaNav.attach(self, L.W, L.H, "books"),
        },
    }
end

function LuminaMyBooks:refresh()
    self[1] = self:build()
    UIManager:setDirty(self, "ui")
    self:ensureCovers()
end

-- Redraws for a new page: the row of pills (it has the page number)
-- and the list change, so only that band of the screen is refreshed.
--
-- Page turns use the quiet "ui" refresh, which slowly leaves ghosting on
-- e-ink. Every 10th one flashes ("flashui") to clear it.
function LuminaMyBooks:refreshList()
    local L = self.L
    self[1] = self:build()
    self.quiet_turns = (self.quiet_turns or 0) + 1
    local mode = "ui"
    if self.quiet_turns >= PAGE_TURNS_PER_FLASH then
        self.quiet_turns = 0
        mode = "flashui"
    end
    local dirty_y = L.y_pills
    UIManager:setDirty(self, function()
        return mode, Geom:new{ x = 0, y = dirty_y, w = L.W, h = L.H - dirty_y }
    end)
    self:ensureCovers()
end

-- Background extraction for covers on this page that the cover browser does
-- not have yet (book rows, and the first books of each series / author /
-- collection row, as many as their picture shows).
function LuminaMyBooks:ensureCovers()
    if self:isNames() then return end   -- no covers there
    local files = {}
    for _i, item in ipairs(self.page_items) do
        if item.books then
            for k = 1, item.case and #item.books or GroupCard.covers(self.tab ~= "collections") do
                local file = item.books[k] and item.books[k].file
                if file then files[#files + 1] = file end
            end
        elseif item.is_dir and item.path then
            local first = self:folderInfo(item.path).files
            for k = 1, GroupCard.covers() do files[#files + 1] = first[k] end
        elseif item.file then
            files[#files + 1] = item.file
        end
    end
    LuminaCovers.ensure(files)
end

-- LuminaCoversUpdated: covers finished extracting, redraw the rows.
function LuminaMyBooks:refreshCovers()
    if not self.closed then self:refreshList() end
end

-- True inside an author, series, collection or genre (Files has no groups):
-- the tabs give their place to the header of that group (buildGroupHeader).
function LuminaMyBooks:inGroupView()
    return (self.group ~= nil or self.case ~= nil) and self.tab ~= "files"
end

-- Inside an author, series, collection or genre the tabs give their place to a
-- header: a soft grey round back button and the name of the group in bold, with
-- no rule under it. It is as tall as the tabs, so nothing below it moves, and
-- the whole band takes you back to the list.
function LuminaMyBooks:buildGroupHeader()
    local L = self.L
    local d = math.min(L.pills_h, L.tabs_h)
    local back = FrameContainer:new{
        bordersize = 0, margin = 0, padding = 0,
        radius = math.floor(d / 2),
        background = pillColor(),
        CenterContainer:new{
            dimen = Geom:new{ w = d, h = d },
            OptionSheet.iconWidget("chevron-left", Screen:scaleBySize(18), Blitbuffer.COLOR_BLACK),
        },
    }
    local gap = Screen:scaleBySize(12)
    local mark = not self.case and GroupCard.mark(self.tab, self.group.name)
    local title = GroupCard.named(mark, 21, L.content_w - d - gap, function(w)
        return TextWidget:new{
            text = tostring((self.case or self.group).name or ""), face = LuminaWidgets.titleFace(20), bold = true, max_width = w,
        }
    end)
    self.tab_hits = { Geom:new{ x = L.margin, y = L.y_tabs, w = L.content_w, h = L.tabs_h } }
    return LeftContainer:new{
        dimen = Geom:new{ w = L.content_w, h = L.tabs_h },
        HorizontalGroup:new{ align = "center", back, HorizontalSpan:new{ width = gap }, title },
    }
end

-- The tabs over a light rule that spans the whole screen width. The selected tab is bold with
-- a black bar that sits on the rule. Records each tab's tap rectangle.
function LuminaMyBooks:buildTabs()
    local L = self.L
    if self:inGroupView() then return self:buildGroupHeader() end
    local row = HorizontalGroup:new{}
    local x = L.margin
    self.tab_hits = {}
    local tabs = visibleTabs()
    -- With many tabs on a narrow screen they would run off the edge: the gap
    -- between them shrinks first, then the letters.
    local font_size, tab_gap = 17, L.tab_gap
    local function widths(size)
        local total = 0
        for _i, tab in ipairs(tabs) do
            local t = TextWidget:new{ text = tab.text, face = LuminaWidgets.face(size), bold = true }
            total = total + t:getSize().w
            t:free()
        end
        return total
    end
    local min_gap = Screen:scaleBySize(10)
    local text_total = widths(font_size)
    if #tabs > 1 and text_total + min_gap * (#tabs - 1) > L.content_w then
        font_size = 15
        text_total = widths(font_size)
    end
    if #tabs > 1 then
        tab_gap = math.max(min_gap, math.min(L.tab_gap, math.floor((L.content_w - text_total) / (#tabs - 1))))
    end
    for i, tab in ipairs(tabs) do
        local selected = tab.id == self.tab
        local text = TextWidget:new{ text = tab.text, face = LuminaWidgets.face(font_size), bold = selected }
        local w = text:getSize().w
        if i > 1 then row[#row + 1] = HorizontalSpan:new{ width = tab_gap } end
        row[#row + 1] = VerticalGroup:new{
            align = "left",
            CenterContainer:new{
                dimen = Geom:new{ w = w, h = L.tabs_h - L.tab_bar_h },
                text,
            },
            selected and LineWidget:new{
                dimen = Geom:new{ w = w, h = L.tab_bar_h },
                background = Blitbuffer.COLOR_BLACK,
            } or VerticalSpan:new{ width = L.tab_bar_h },
        }
        -- Tap area reaches halfway into the gaps on both sides.
        local half = math.floor(tab_gap / 2)
        self.tab_hits[i] = Geom:new{ x = x - half, y = L.y_tabs, w = w + 2 * half, h = L.tabs_h }
        x = x + w + tab_gap
    end
    -- The rule runs edge to edge, past the side margins (the screen's body is
    -- padded by `margin`, so it starts that far to the left), like the divider
    -- under Kindle's tabs. It goes first so the selected tab's bar paints over it.
    local rule = LineWidget:new{
        dimen = Geom:new{ w = L.W, h = L.tab_rule_h },
        background = Blitbuffer.COLOR_LIGHT_GRAY,
    }
    rule.overlap_offset = { -L.margin, L.tabs_h - L.tab_rule_h }
    return OverlapGroup:new{
        dimen = Geom:new{ w = L.content_w, h = L.tabs_h },
        rule,
        row,
    }
end

-- One rounded gray pill, exactly pills_h tall. `icon` is a widget placed
-- after the label, or before it when `icon_first` is set. `max_text_w`
-- shortens long labels. `dark` makes it a black pill with white bold text (an
-- active filter).
function LuminaMyBooks:buildPill(label, icon, icon_first, max_text_w, dark)
    local L = self.L
    local text = TextWidget:new{
        text = label, face = LuminaWidgets.face(15), max_width = max_text_w,
        bold = dark or nil, fgcolor = dark and Blitbuffer.COLOR_WHITE or nil,
    }
    local gap = HorizontalSpan:new{ width = Screen:scaleBySize(6) }
    local content
    if not icon then
        content = HorizontalGroup:new{ align = "center", text }
    elseif icon_first then
        content = HorizontalGroup:new{ align = "center", icon, gap, text }
    else
        content = HorizontalGroup:new{ align = "center", text, gap, icon }
    end
    local content_h = content:getSize().h
    local pad_top = math.floor((L.pills_h - content_h) / 2)
    local pill = FrameContainer:new{
        bordersize = 0,
        radius = math.floor(L.pills_h / 2),
        background = dark and Blitbuffer.COLOR_BLACK or pillColor(),
        padding = 0,
        padding_left = L.pill_pad,
        padding_right = L.pill_pad,
        padding_top = pad_top,
        padding_bottom = L.pills_h - content_h - pad_top,
        content,
    }
    return pill, pill:getSize().w
end

-- The quiet status line of the row under the tabs, for the views that have
-- nothing of their own there (Books, Series, Authors, Genres, an open group):
-- how many there are and in which order, e.g. "128 books · Newest added".
-- Tapping it opens the adjust sheet (see buildPills). nil when there is no list.
function LuminaMyBooks:statusText()
    if type(self.list) ~= "table" then return nil end
    local n = #self.list
    local count, order
    if self:showsGroups() then
        if self.tab == "series" then
            count = (n == 1) and _("1 series") or (n .. _(" series"))
        elseif self.tab == "authors" then
            count = (n == 1) and _("1 author") or (n .. _(" authors"))
        elseif self.tab == "genres" then
            count = (n == 1) and _("1 genre") or (n .. _(" genres"))
        else
            return nil
        end
        -- these lists are always in A-Z order unless Z-A is chosen
        order = (self.group_sort == "name_desc") and _("Z-A") or _("A-Z")
    else
        -- (a case is as many books as it holds)
        local books = 0
        for _i, item in ipairs(self.list) do books = books + (item.case and #item.books or 1) end
        if self.tab == "files" then books = #self.index.all end      -- (with the index: else a button is there)
        count = countText(books)
        local labels = {
            recent = _("Read last"), oldest = _("Read longest ago"),
            added_newest = _("Added last"), added_oldest = _("Added first"),
            author = _("Author"), rating = _("Best rated"), shortest = _("Shortest"), longest = _("Longest"),
        }
        local parts = {}
        local by_volume = self.case ~= nil   -- (always, whatever the order of the list it is in)
        if self.sort and labels[self.sort] and not by_volume then parts[#parts + 1] = labels[self.sort] end
        if self.alpha and not by_volume then parts[#parts + 1] = (self.alpha == "za") and _("Z-A") or _("A-Z") end
        if #parts > 0 then
            order = table.concat(parts, ", ")
        elseif self.tab == "books" and not self.case then
            order = labels.added_newest      -- nothing chosen: newest added first
        elseif self.tab == "files" then
            local n_folders = #self.index.folders
            order = n_folders == 1 and _("1 folder") or string.format(_("%d folders"), n_folders)
        elseif self.tab == "collections" then
            order = _("A-Z")                 -- a collection's books are in title order
        end                                  -- (a series or an author keeps its own order)
    end
    if order then return count .. "  \u{00B7}  " .. order, order end
    return count
end

-- The grey pill (or label) on the left of the row for the current view: the
-- back pill of Files or of an open group, or Add collection. Empty on the
-- other tabs. While filter pills are on it keeps its place on Files only (they
-- sit beside it); on the other tabs the pills take its place and it goes to the
-- More menu (see movedItems and buildPills).
function LuminaMyBooks:leftSpecs()
    if self:showsIndex() then
        return {}  -- the folders are in the index
    elseif self.tab == "files" then
        -- Back pill to the parent folder, also above the home folder; at
        -- the top of the file system a plain label.
        local dir = self:currentFolder()
        local name = dir:match("([^/]+)/*$") or dir
        if dir == "/" then
            return { { label = name, plain = true, action = function() end } }
        end
        return { { label = name, back = true, action = function() self:openFolder(self:parentFolder()) end } }
    elseif self.tab == "books" then
        return {}  -- Status, sort, A-Z and language live in the adjust sheet
    elseif self.group then
        return {}  -- the back arrow is in the header that replaces the tabs
    elseif self.tab == "collections" then
        -- Where the Filter / Sort pills were: a grey pill to make a collection.
        return { { label = _("Add collection"), add = true, action = function() self:newCollection() end } }
    end
    return {}  -- A-Z / Z-A lives in the adjust sheet
end

-- The filters that are on, as black pills: { label, action } from the most
-- general to the most specific: type, status, language. Tapping a pill turns its filter off. None in
-- selection mode, and none on a tab the filters do not apply to (Files).
function LuminaMyBooks:filterPills()
    local out = {}
    if self:selecting() or not self:filtersApply() then return out end
    if self.kind then
        out[#out + 1] = {
            label = BookType.label(self.kind),
            action = function() self:setChoice("kind", nil) end,
        }
    end
    if self.filter ~= "all" then
        local labels = {
            reading = _("Reading"), unread = _("Unread"),
            finished = _("Finished"), onhold = _("On hold"),
        }
        out[#out + 1] = {
            label = labels[self.filter] or self.filter,
            action = function() self:setChoice("filter", "all") end,
        }
    end
    if self.rating then
        out[#out + 1] = {
            label = ViewSheet.ratingLabel(self.rating),
            action = function() self:setChoice("rating", nil) end,
        }
    end
    if self.lang then
        out[#out + 1] = { label = self.lang, action = function() self:setChoice("lang", nil) end }
    end
    return out
end

-- The rows the More menu takes over from the left of the row while filter
-- pills are on: Add collection (the list of collections). Empty when no pill
-- is showing (the button is on the row then) and on Files, where the grey pill
-- stays and the filters sit beside it. A group has no Back pill: its back arrow
-- is in the header.
function LuminaMyBooks:movedItems()
    local items = {}
    if self.tab == "files" or #self:filterPills() == 0 then return items end
    for _i, spec in ipairs(self:leftSpecs()) do
        if spec.back then
            items[#items + 1] = { text = _("Back"), icon = "arrow-left", action = spec.action }
        elseif spec.add then
            items[#items + 1] = { text = spec.label, icon = "square-plus", action = spec.action }
        end
    end
    return items
end

-- Turns every filter of the open tab off at once (the round X button before the
-- black pills).
function LuminaMyBooks:clearFilters()
    self.filter, self.lang, self.kind, self.rating = "all", nil, nil, nil
    self:saveTabChoices()
    self.page = 1
    self.pill_page = 1
    if self.group then
        self.group = self:findGroup(self.tab, self.group.key) or self.group
    end
    self:applyList()
    self:refresh()
end

-- Goes to the next (1) or previous (-1) page of black pills. False when there
-- is no such page.
function LuminaMyBooks:turnPillPage(delta)
    local pages = self.pill_pages or 1
    local page = math.max(1, math.min((self.pill_page or 1) + delta, pages))
    if page == (self.pill_page or 1) then return false end
    self.pill_page = page
    self:refresh()
    return true
end

-- The pills for the current view, left to right. Records each pill's tap
-- rectangle and action. While filters are on, a light grey round button with
-- an X (it turns every filter off) and the black pills of the filters come on
-- the row: on Files beside the grey pill (Back), on the other tabs in its place
-- (it goes to the More menu, see movedItems). When they do not all fit, the X
-- and the black pills are split in pages (the grey pill of Files stays), as the
-- chips of Home are: a chevron right after the last button of a page goes to
-- the next page and, from the second page on, a chevron left goes back (a swipe
-- along the row does the same, see turnPillPage).
-- The page of the list, "‹ 1 of 3 ›", as buttons for the right end of the row of
-- pills: { widget, width, action, gap }, and the width they take together. A tap
-- on an arrow turns the page (as a swipe up or down on the list does); the arrow
-- with nowhere to go is light grey. Empty with a single page.
function LuminaMyBooks:pagerItems()
    if (self.pages or 1) <= 1 then return {}, 0 end
    local size, gap = Screen:scaleBySize(24), Screen:scaleBySize(2)
    local function arrow(name, target)
        local on = target >= 1 and target <= self.pages
        local icon = OptionSheet.iconWidget(name, size, Blitbuffer.COLOR_BLACK)
        return {
            widget = on and icon or LuminaWidgets.faded(icon),
            width = size, gap = gap,
            action = function() self:goToPage(target) end,
        }
    end
    local label = TextWidget:new{
        text = string.format(_("%d of %d"), self.page, self.pages), face = LuminaWidgets.face(14),
    }
    local w = label:getSize().w
    return {
        arrow("chevron-left", self.page - 1),
        { widget = label, width = w, gap = gap, action = function() end },
        arrow("chevron-right", self.page + 1),
    }, 2 * size + w + 2 * gap
end

-- Names view, more than one page: the letters the names of the list start with, in the
-- order of the list. (Not "Unknown author" or "Uncollected", which close their lists.)
function LuminaMyBooks:initials()
    local out, seen = {}, {}
    for _i, item in ipairs(self.list) do
        if not (item.unknown or item.no_collection) then
            local c = Alphabet.initial(item.name or item.title)
            if not seen[c] then
                seen[c] = true
                out[#out + 1] = c
            end
        end
    end
    table.sort(out)
    return out
end

-- Goes to the page with the first name that starts with `letter`. That needs the list
-- in alphabetical order, so a list in another one (newest first...) is put in A-Z.
function LuminaMyBooks:goToLetter(letter)
    if not self:showsGroups() and (self.sort or not self.alpha) then
        self.sort, self.alpha = nil, self.alpha or "az"
        self:saveTabChoices()
        self:applyList()
    end
    for i, item in ipairs(self.list) do
        if not (item.unknown or item.no_collection) and Alphabet.initial(item.name or item.title) == letter then
            self.page = math.ceil(i / self:perPage())
            break
        end
    end
    self:refresh()
end

function LuminaMyBooks:showLetters()
    local options = {}
    for i, c in ipairs(self:initials()) do options[i] = { id = c, label = c } end
    OptionSheet.show{
        title = _("Go to letter"),
        rows = { { options = options, even = true, close = true, on_pick = function(id) self:goToLetter(id) end } },
    }
end

function LuminaMyBooks:buildPills()
    local L = self.L
    local icon_size = Screen:scaleBySize(18)
    local specs = self:leftSpecs()
    local filter_pills = self:filterPills()
    local filtering = #filter_pills > 0
    -- On Files the filters sit beside the grey pill; elsewhere they take its
    -- place (it is in the More menu then).
    local beside = filtering and self.tab == "files"
    if filtering and not beside then specs = {} end
    -- Room the icons on the right take (adjust, more, a plus, the page
    -- indicator), so the pills stop before them.
    local pager, pager_w = self:pagerItems()
    if self:isNames() and pager_w > 0 and not self:selecting() then
        -- Names: "ABC" goes straight to a letter
        local pill, w = self:buildPill("ABC")
        local gap = Screen:scaleBySize(10)
        pager[#pager + 1] = { widget = pill, width = w, gap = gap, action = function() self:showLetters() end }
        pager_w = pager_w + w + gap
    end
    local right_icons = 2 + ((self:inCollection() or self.tab == "files") and 1 or 0)
    local reserved = right_icons * (Screen:scaleBySize(26) + Screen:scaleBySize(14))
        + Screen:scaleBySize(6) + (pager_w > 0 and pager_w + Screen:scaleBySize(14) or 0)
    local limit = L.margin + L.content_w - reserved
    -- Beside filters, the grey pill leaves room for them: at most this wide.
    local grey_cap = beside and math.floor((limit - L.margin) * 0.4) or nil

    -- One pill of the view (grey): returns the widget and its width.
    local function buildSpec(spec)
        if spec.plain then
            return self:buildPill(spec.label,
                LuminaWidgets.icon("home", icon_size, { fallback = "appbar.filebrowser" }), true,
                L.content_w - 2 * L.pill_pad - icon_size - Screen:scaleBySize(6))
        elseif spec.add then
            local max_text = grey_cap and (grey_cap - 2 * L.pill_pad - icon_size - Screen:scaleBySize(6)) or nil
            return self:buildPill(spec.label,
                OptionSheet.iconWidget("plus", icon_size, Blitbuffer.COLOR_BLACK), true, max_text)
        elseif spec.back then
            -- Back pill: left chevron and the group's name, cut to fit.
            local max_text
            if grey_cap then
                max_text = grey_cap - 2 * L.pill_pad - icon_size - Screen:scaleBySize(6)
            else
                max_text = L.content_w - 2 * L.pill_pad - icon_size - Screen:scaleBySize(6)
                max_text = max_text - Screen:scaleBySize(40) - 3 * L.pill_gap
                if self:inCollection() then   -- and room for the plus
                    max_text = max_text - Screen:scaleBySize(26) - Screen:scaleBySize(18)
                end
            end
            return self:buildPill(spec.label, LuminaWidgets.icon("chevron.left", icon_size), true, max_text)
        end
        return self:buildPill(spec.label, LuminaWidgets.chevronDown(icon_size))
    end

    -- Everything on the row, left to right: { widget, w, action }.
    local entries = {}
    for _i, spec in ipairs(specs) do
        local pill, w = buildSpec(spec)
        entries[#entries + 1] = { widget = pill, w = w, action = spec.action }
    end

    -- With nothing of its own on the left (see leftSpecs) and no filters, the row
    -- is not left empty: it shows the status line (count and order), and tapping
    -- it opens the adjust sheet. Files and Collections keep their own button.
    if #entries == 0 and not filtering then
        local text, order = self:statusText()
        if text then
            local gap_w = Screen:scaleBySize(6)
            -- bigger and black: on an e-reader the small grey text of this line was hard to read
            -- (a little smaller, or without the count, when that is what it takes to fit)
            local max_w = math.max(Screen:scaleBySize(80), limit - L.margin - icon_size - gap_w)
            local label
            local function fits(str, size)
                if label then label:free() end
                label = TextWidget:new{ text = str, face = LuminaWidgets.face(size), fgcolor = Blitbuffer.COLOR_BLACK }
                return label:getSize().w <= max_w
            end
            local _done = fits(text, 17) or fits(text, 16) or fits(text, 15) or fits(order or text, 17)
                or fits(order or text, 15)
            if label:getSize().w > max_w then label:setMaxWidth(max_w) end
            local content = HorizontalGroup:new{
                align = "center", label,
                HorizontalSpan:new{ width = gap_w },
                LuminaWidgets.chevronDown(icon_size),
            }
            local w = content:getSize().w
            entries[1] = {
                widget = CenterContainer:new{ dimen = Geom:new{ w = w, h = L.pills_h }, content },
                w = w,
                action = function() self:showViewDialog() end,
            }
        end
    end

    self.pill_pages = 1
    self.pill_filtering = filtering   -- the swipe zone of the row keeps its swipes (see init)
    if filtering then
        local gap = L.pill_gap
        -- The grey pill of Files (Back) stays where it is; the X and the black
        -- pills are what pages.
        local pinned = entries
        entries = {}
        -- The round X button (black, with a white X, like the pills): turns every filter off.
        local d = L.pills_h
        local clear = FrameContainer:new{
            bordersize = 0, margin = 0, padding = 0,
            radius = math.floor(d / 2),
            background = Blitbuffer.COLOR_BLACK,
            CenterContainer:new{
                dimen = Geom:new{ w = d, h = d },
                -- a white X: an svg tinted white does not come out white, so the icon
                -- is painted from its mask (OutlinedIcon; its outline is black, which
                -- is invisible on the black circle)
                require("lumina.ui.outlined_icon"):new{ name = "x", size = Screen:scaleBySize(16) },
            },
        }
        entries[#entries + 1] = { widget = clear, w = d, action = function() self:clearFilters() end }
        -- Then the black pills.
        for _i, f in ipairs(filter_pills) do
            local pill, w = self:buildPill(f.label, nil, false, math.floor(L.content_w / 2), true)
            entries[#entries + 1] = { widget = pill, w = w, action = f.action }
        end

        local function navButton(name)
            local btn = FrameContainer:new{
                bordersize = 0, margin = 0, padding = 0,
                padding_left = Screen:scaleBySize(8), padding_right = Screen:scaleBySize(8),
                OptionSheet.iconWidget(name, Screen:scaleBySize(20), Blitbuffer.COLOR_BLACK),
            }
            return btn, btn:getSize().w
        end
        local prev_btn, nav_w = navButton("chevron-left")
        local next_btn = navButton("chevron-right")

        -- Pages over the X and the black pills, in the room the grey pill leaves.
        local all = entries
        local avail = limit - L.margin
        for _i, e in ipairs(pinned) do avail = avail - e.w - gap end
        local pages, i, n = {}, 1, #all
        while i <= n do
            local budget = avail - ((#pages > 0) and (nav_w + gap) or 0)
            local need = 0
            for j = i, n do need = need + all[j].w + (j > i and gap or 0) end
            if need > budget then budget = budget - (nav_w + gap) end
            local from, used = i, 0
            while i <= n do
                local w = all[i].w + (i > from and gap or 0)
                if i > from and used + w > budget then break end
                used = used + w
                i = i + 1
            end
            pages[#pages + 1] = { from = from, to = i - 1 }
        end
        local page = math.max(1, math.min(self.pill_page or 1, #pages))
        self.pill_page, self.pill_pages = page, #pages

        entries = {}
        for _i, e in ipairs(pinned) do entries[#entries + 1] = e end
        if page > 1 then
            entries[#entries + 1] = { widget = prev_btn, w = nav_w, action = function() self:turnPillPage(-1) end }
        end
        for idx = pages[page].from, pages[page].to do
            entries[#entries + 1] = all[idx]
        end
        if page < #pages then
            entries[#entries + 1] = { widget = next_btn, w = nav_w, action = function() self:turnPillPage(1) end }
        end
    end

    local row = HorizontalGroup:new{ align = "center" }
    local x = L.margin
    self.pill_hits, self.pill_actions = {}, {}
    for i, e in ipairs(entries) do
        if i > 1 then row[#row + 1] = HorizontalSpan:new{ width = L.pill_gap } end
        row[#row + 1] = e.widget
        self.pill_hits[i] = Geom:new{ x = x, y = L.y_pills, w = e.w, h = L.pills_h }
        self.pill_actions[i] = e.action
        x = x + e.w + L.pill_gap
    end

    -- Right end: inside a collection a plus that adds books to it, then the
    -- adjust icon (view, sort & filter) on every tab (on Files only the view). The "more" button
    -- (three dots) always comes last: on Files it opens a small menu (Select,
    -- Paste here, Settings); elsewhere it goes straight to Lumina Settings.
    -- In selection mode both are replaced by the actions button and a close X.
    local items = pager
    local selecting = self:selecting()
    if selecting then
        -- Selection mode: the actions menu and the way out.
        local act = OptionSheet.iconWidget("square-pen", Screen:scaleBySize(26), Blitbuffer.COLOR_BLACK)
        items[#items + 1] = {
            widget = act, width = act:getSize().w,
            action = function(rect) self:showSelectionMenu(rect) end,
        }
        local close_size = Screen:scaleBySize(26)
        items[#items + 1] = {
            widget = LuminaWidgets.icon("close", close_size), width = close_size,
            action = function() self:exitSelect() end,
        }
    end
    if not selecting and self:inCollection() then
        -- Inside a collection the plus adds books to it (on the list of
        -- collections, the Add collection pill makes a new one).
        local plus_size = Screen:scaleBySize(26)
        items[#items + 1] = {
            widget = OptionSheet.iconWidget("plus", plus_size, Blitbuffer.COLOR_BLACK), width = plus_size,
            action = function() self:addBookToCollection() end,
        }
    end
    if not selecting and self.tab == "files" then
        -- Files: the plus moves books into the folder that is open ("Move to ...").
        local plus_size = Screen:scaleBySize(26)
        items[#items + 1] = {
            widget = OptionSheet.iconWidget("plus", plus_size, Blitbuffer.COLOR_BLACK), width = plus_size,
            action = function() self:moveToFolder() end,
        }
    end
    if not selecting then
        local dots = OptionSheet.iconWidget("adjust", Screen:scaleBySize(26), Blitbuffer.COLOR_BLACK)
        items[#items + 1] = {
            widget = dots, width = dots:getSize().w,
            action = function() self:showViewDialog() end,
        }
    end
    if not selecting then
        -- With something on the clipboard (Files tab) the dots become a
        -- square-plus, so it is clear there is a pending copy / move.
        local pending = self.tab == "files" and Clipboard.hasBoard()
        local more = OptionSheet.iconWidget(pending and "square-plus" or "more", Screen:scaleBySize(26), Blitbuffer.COLOR_BLACK)
        items[#items + 1] = {
            widget = more, width = more:getSize().w,
            action = function(rect) self:openMoreMenu(rect) end,
        }
    end
    if #items > 0 then
        -- The last button sits close to the right edge.
        local inset = Screen:scaleBySize(6)
        local between = Screen:scaleBySize(14)
        local total = 0
        for i, it in ipairs(items) do total = total + it.width + (i > 1 and (it.gap or between) or 0) end
        -- Width of the pills so far, from the loop above. Not row:getSize():
        -- that would fix the group's layout before the icons are added, and
        -- painting the unlaid-out icons crashes KOReader.
        local used = (#entries > 0) and (x - L.margin - L.pill_gap) or 0
        -- (the buttons go a little into the right margin)
        row[#row + 1] = HorizontalSpan:new{ width = math.max(0, L.content_w - used - total - inset + L.icons_shift) }
        local cx = L.margin + L.content_w - inset - total + L.icons_shift
        local half = math.floor(between / 2)
        for i, it in ipairs(items) do
            if i > 1 then
                row[#row + 1] = HorizontalSpan:new{ width = it.gap or between }
                cx = cx + (it.gap or between)
            end
            row[#row + 1] = it.widget
            -- Tap area a little wider than the icon; the last one reaches the edge.
            local right_pad = (i == #items) and (inset + half) or half
            self.pill_hits[#self.pill_hits + 1] = Geom:new{
                x = cx - half, y = L.y_pills, w = it.width + half + right_pad, h = L.pills_h,
            }
            self.pill_actions[#self.pill_actions + 1] = it.action
            cx = cx + it.width
        end
    end
    return row
end

-- Item under `pos` in the list, or nil (same rows as onListTap).
function LuminaMyBooks:itemAt(pos)
    local _n, slot_h = self:rowSize()
    local i = math.floor((pos.y - self.L.y_list) / slot_h) + 1
    return self.page_items and self.page_items[i]
end

-- A hold on an author, a series, a collection, a genre or the case of a series: its menu.
function LuminaMyBooks:holdGroup(item, anchor, align)
    if self.tab == "collections" then return self:showCollectionOptions(item, anchor, align) end
    local files = {}
    for i, b in ipairs(item.books) do files[i] = b.file end
    GroupMenu.show(self, {
        kind = item.case and "series" or self.tab, name = item.name, files = files, unknown = item.unknown,
        open = function() self:openGroup(item) end,
    })
end

-- Something was pinned, or a genre has another icon (see group_menu.lua).
function LuminaMyBooks:groupsChanged(to_start)
    self.prefs_rev = LuminaPrefs.revision()        -- (it is drawn again here)
    if to_start then self.page = 1 end
    self:applyList()
    self:refresh()
end

-- Long-press on a row: the menu of what is there.
function LuminaMyBooks:onListHold(pos)
    if self:isGrid() then return self:onGridHold(pos) end
    local item = self:itemAt(pos)
    if not item then return end
    if self:selecting() then
        -- Selection mode (Files or inside a collection): a hold ticks the book too.
        if not item.is_dir and item.file then self:toggleSelect(item.file) end
        return
    end
    if self.tab == "files" then
        if item.is_dir then
            self:showFolderMenu(item.path, self:rowRect(pos), "side")
        else
            self:openBookMenu(item.file, self:rowRect(pos), "side", item)
        end
    elseif item.books then
        self:holdGroup(item, self:rowRect(pos), "side")
    elseif item.file then
        -- every book: the same menu as its "..." (inside a collection or in Uncollected it also has
        -- Select / Remove from collection; the other tabs have the four rows every book menu has)
        self:openBookMenu(item.file, self:rowRect(pos), "side", item)
    end
end

-- The details page of a book (a tap on the details icon of a card; a hold opens the book menu now).
function LuminaMyBooks:openBookDetails(file)
    require("lumina.ui.book_details").show(file, self, function() self:scheduleReload() end)
end

-- Selection mode and the clipboard --------------------------------------
-- Selection mode exists on the Files tab (copy / move / delete) and inside an
-- open collection (remove from the collection). The clipboard itself is only
-- used by Files.

-- Inside a real collection. "Uncollected" is not one: it only lists the
-- books that are in none, so it has no plus, no Select and no Remove.
function LuminaMyBooks:inCollection()
    return self.tab == "collections" and self.group ~= nil and not self.group.no_collection
end

-- "Uncollected" (the books that are in no collection) has its own selection
-- menu: select several books and add them to collections at once.
function LuminaMyBooks:inUncollected()
    return self.tab == "collections" and self.group ~= nil and self.group.no_collection == true
end

function LuminaMyBooks:selecting()
    return (self.tab == "files" or self:inCollection() or self:inUncollected()) and Clipboard.isSelecting()
end

function LuminaMyBooks:toggleSelect(file)
    Clipboard.toggle(file)
    self:refreshList()
end

function LuminaMyBooks:exitSelect()
    Clipboard.exitSelect()
    self:refresh()
end

-- Refresh library (More menu): the library is scanned from the disk again and
-- everything Lumina remembered about the books (titles, authors, languages,
-- genres, KOReader's own metadata changes) is forgotten and read anew. The
-- same as when KOReader announces a metadata change, done by hand.
function LuminaMyBooks:refreshLibrary()
    local working = Toast.working(_("Refreshing…"))
    LuminaLibrary.forgetAll()
    self:reload()   -- scans the disk again and redraws (the open group stays open)
    Toast.dismiss(working)
    Toast.show(_("Library refreshed."))
end

-- The More button. On Files its menu has Select, New Folder and, when the clipboard
-- holds something, Paste here and Clear clipboard; inside a collection, Select; on the
-- other tabs, Refresh library. The rows that are always there are in more_menu.lua.
-- While filter pills are on, the menu starts with the buttons that left the row for
-- them (Add collection; see movedItems).
function LuminaMyBooks:openMoreMenu(rect)
    local items = self:movedItems()
    local files = self.tab == "files"
    local function add(text, icon, action) items[#items + 1] = { text = text, icon = icon, action = action } end
    -- Select, on Files, only exists while the clipboard is empty: with a pending
    -- copy / move, clear it (or paste) first.
    if self:inCollection() or self:inUncollected() or files and not Clipboard.hasBoard() then
        add(_("Select"), "crop", function()
            Clipboard.enterSelect()
            self:refresh()
        end)
    end
    if files then
        add(_("New Folder"), "folder", function() self:newFolder() end)
        if Clipboard.hasBoard() then
            add(string.format(_("Paste here (%d)"), #Clipboard.board().paths), "clipboard-paste",
                function() self:pasteHere() end)
            add(_("Clear clipboard"), "undo", function()
                Clipboard.clear()
                self:refresh()
            end)
        end
    end
    local refresh = not files and not self:inCollection() and function() self:refreshLibrary() end or nil
    require("lumina.ui.more_menu").show{ anchor = rect, items = items, refresh = refresh }
end

-- One book row: the cover, then a column with the title (bold, serif), the
-- author (with the series in italics after it, only for books in a series) and
-- the reading state (a tag for Read / On hold, or a bar with its percentage)
-- with the time left at its right end. At the right of the row, the "…" menu
-- button. The file type and the size are in the book details. Exactly row_h tall.
local TRACK, C_FILL, TAG = 0xC4, Blitbuffer.COLOR_BLACK, 0xDD

-- Rounded progress bar (same as Home's list).
local ListBar = Widget:extend{ width = 0, height = 0, percentage = 0 }
function ListBar:getSize() return Geom:new{ w = self.width, h = self.height } end
function ListBar:paintTo(bb, x, y)
    local radius = math.floor(self.height / 2)
    bb:paintRoundedRect(x, y, self.width, self.height, Blitbuffer.Color8(Pictures.tone(TRACK)), radius)
    local fill = math.floor(self.width * self.percentage)
    if fill > 0 then
        bb:paintRoundedRect(x, y, math.max(fill, self.height), self.height, C_FILL, radius)
    end
end

-- Face of the series line: the italic of the secondary font the user chose,
-- or that font as it is when it has no italic.
local function seriesFace(size)
    return LuminaFonts.italicFace("secondary", size) or LuminaWidgets.secondaryFace(size)
end

-- "Series name · 3". When it is wider than the room, only the name is cut (with
-- "..." at the end), as late as the room allows, and the number stays.
local function seriesLine(item, face, max_w)
    local util = require("util")
    local suffix = ""
    if item.series_index then
        local n = item.series_index
        if n == math.floor(n) then n = math.floor(n) end
        suffix = " · " .. tostring(n)
    end
    local function width(text)
        local t = TextWidget:new{ text = text, face = face }
        local w = t:getSize().w
        t:free()
        return w
    end
    local name = item.series
    if width(name .. suffix) <= max_w then return name .. suffix end
    local chars = util.splitToChars and util.splitToChars(name) or nil
    if not chars then
        chars = {}
        for ch in name:gmatch("[%z\1-\127\194-\244][\128-\191]*") do chars[#chars + 1] = ch end
    end
    -- the most characters of the name that fit with the "..." and the number
    local lo, hi = 1, #chars
    while lo < hi do
        local mid = math.ceil((lo + hi) / 2)
        local cut = table.concat(chars, "", 1, mid):gsub("%s+$", "")
        if width(cut .. "..." .. suffix) <= max_w then lo = mid else hi = mid - 1 end
    end
    return (table.concat(chars, "", 1, lo):gsub("%s+$", "")) .. "..." .. suffix
end

-- The reading state, as in Home's list: a tag (On hold with its percentage,
-- or Read) or a bar with its percentage. nil for a book not started: a list of
-- new books would say the same on every row.
function LuminaMyBooks:listState(item, w)
    local function grey(text)
        return TextWidget:new{ text = text, face = LuminaWidgets.secondaryFace(13),
            fgcolor = LuminaWidgets.subtitleColor(), max_width = w }
    end
    local function tag(text)
        return FrameContainer:new{
            bordersize = 0, margin = 0, radius = Screen:scaleBySize(7), background = Blitbuffer.Color8(Pictures.tone(TAG)),
            padding_left = Screen:scaleBySize(12), padding_right = Screen:scaleBySize(12),
            padding_top = Screen:scaleBySize(1), padding_bottom = Screen:scaleBySize(1),
            TextWidget:new{ text = text, face = LuminaWidgets.face(13), fgcolor = Blitbuffer.COLOR_BLACK },
        }
    end
    local pct = tonumber(item.percent)
    if not BookState.usual() then
        local done = item.status == "finished" or (pct and pct >= 1)
        return BookState.widget(CoverProgress.state(pct, done, item.status == "onhold"), w, self.L.row_look == "dense")
    end
    if item.status == "onhold" then
        local status = HorizontalGroup:new{ align = "center", tag(_("On hold")) }
        if pct and pct > 0 then
            status[#status + 1] = HorizontalSpan:new{ width = Screen:scaleBySize(10) }
            status[#status + 1] = grey(math.floor(pct * 100 + 0.5) .. "%")
        end
        return status
    elseif item.status == "finished" or (pct and pct >= 1) then
        return tag(_("Read"))
    elseif pct and pct > 0 then
        local label = grey(math.floor(pct * 100 + 0.5) .. "%")
        local space = Screen:scaleBySize(14)
        local bar_w = math.min(Screen:scaleBySize(110), w - label:getSize().w - space)
        return HorizontalGroup:new{
            align = "center",
            ListBar:new{ width = math.max(bar_w, Screen:scaleBySize(30)),
                height = math.max(3, Screen:scaleBySize(5)), percentage = pct },
            HorizontalSpan:new{ width = space },
            label,
        }
    end
end

-- What the books are in order of, by rating or by length: the stars or the pages. The second value is false in
-- the other orders.
function LuminaMyBooks:sortNote(item)
    if self.sort == "rating" then
        return item.rating and (math.floor(item.rating) .. " \u{2605}") or _("Not rated"), true
    elseif self.sort == "shortest" or self.sort == "longest" then
        return item.length and string.format(item.length_approx and _("about %d pages") or _("%d pages"), item.length) or nil, true
    end
    return nil, false
end

-- The last line of a row, w px wide: the reading state and, at the right end,
-- the time left to finish the book. The time is left out when it is not known
-- (see LuminaStats.secondsLeft) or when there is no room for it. In the order by
-- rating or by length, the stars or the pages are there instead. nil when there is
-- nothing to tell.
function LuminaMyBooks:listStatus(item, w)
    local state = self:listState(item, w)
    local text, sorted = self:sortNote(item)
    if not sorted and item.seconds_left and item.status ~= "onhold" and item.status ~= "finished" then
        text = string.format(_("%s left"), LuminaDates.duration(item.seconds_left))
    end
    if not text then return state end
    state = state or HorizontalSpan:new{ width = 0 }
    local left = TextWidget:new{
        text = text,
        face = LuminaWidgets.secondaryFace(13), fgcolor = LuminaWidgets.subtitleColor(),
    }
    local ss, ls = state:getSize(), left:getSize()
    if ss.w + Screen:scaleBySize(12) + ls.w > w then
        left:free()
        return state
    end
    local h = math.max(ss.h, ls.h)
    return OverlapGroup:new{
        dimen = Geom:new{ w = w, h = h },
        LeftContainer:new{ dimen = Geom:new{ w = w, h = h }, state },
        RightContainer:new{ dimen = Geom:new{ w = w, h = h }, left },
    }
end

-- The author and, after it, the series in italics ("Author  ·  Series · 3"). An
-- author's name longer than a little over half the line is cut when there is a
-- series too. nil when the book has neither.
function LuminaMyBooks:authorLine(item, w)
    local author, used
    if self.L.index_w and item.authors and item.series then
        -- Beside the index there is seldom room for both: the author in "All books", the series in a folder.
        local function width(text, face)
            local t = TextWidget:new{ text = text, face = face }
            local tw = t:getSize().w
            t:free()
            return tw
        end
        if width(item.authors .. "  \u{00B7}  ", LuminaWidgets.secondaryFace(14))
                + width(seriesLine(item, seriesFace(14), math.huge), seriesFace(14)) > w then
            local all = self:currentFolder() == self:filesRoot()
            item = all and { authors = item.authors } or { series = item.series, series_index = item.series_index }
        end
    end
    if item.authors then
        author = TextWidget:new{
            text = item.authors, face = LuminaWidgets.secondaryFace(14),
            fgcolor = LuminaWidgets.subtitleColor(),
            max_width = item.series and math.floor(w * 0.55) or w,
        }
        if not item.series then return author end
        used = author:getSize().w
    elseif not item.series then
        return nil
    end
    local face = seriesFace(14)
    local row = HorizontalGroup:new{ align = "center" }
    if author then
        local dot = TextWidget:new{ text = "  \u{00B7}  ", face = LuminaWidgets.secondaryFace(14),
            fgcolor = LuminaWidgets.subtitleColor() }
        row[1], row[2] = author, dot
        used = used + dot:getSize().w
    end
    local room = w - (used or 0)
    row[#row + 1] = TextWidget:new{
        text = seriesLine(item, face, room), face = face, fgcolor = Blitbuffer.COLOR_BLACK, max_width = room,
    }
    return row
end

-- The height of the text of a dense or a roomy row: the lines of a dense one may go beside the edges of its cover.
function LuminaMyBooks:rowTextHeight()
    return self.L.row_look == "dense" and self.L.row_h or self.L.thumb_h
end

-- The text beside the cover of a book, in a dense or a roomy row (see book_row.lua).
function LuminaMyBooks:styledText(item)
    local L = self.L
    local o = { w = L.text_w, h = self:rowTextHeight(), title = item.title, file = item.file }
    function o.author(w) return self:authorLine(item, w) end
    if L.row_look == "dense" then
        -- (on hold, only the tag: there is no room for its percentage too)
        o.state = self:listState(item.status == "onhold" and { status = "onhold" } or item, Screen:scaleBySize(BookRow.STATE_W))
        local note = self:sortNote(item)
        if note then
            o.note = TextWidget:new{ text = note, face = LuminaWidgets.secondaryFace(12), fgcolor = LuminaWidgets.subtitleColor() }
        end
    else
        o.state = self:listStatus(item, L.text_w)
    end
    return BookRow.text(L.row_look, o)
end

-- The same in a usual row (see usual_row.lua). Beside the index there is seldom room for the author and the series: the
-- author in "All books", the series in a folder.
function LuminaMyBooks:usualText(item)
    local L = self.L
    local author, series = item.authors, item.series
    if L.index_w and author and series then
        if self:currentFolder() == self:filesRoot() then series = nil else author = nil end
    end
    local pct = tonumber(item.percent)
    local note = self.sort == "rating" and self:sortNote(item) or nil
    return UsualRow.build{
        w = L.text_w, h = L.thumb_h, title = item.title, author = author, series = series, series_index = item.series_index,
        facts = UsualRow.facts(item, item.status ~= "unread"),
        state = { pct = pct, done = item.status == "finished" or (pct and pct >= 1), onhold = item.status == "onhold" },
        left = item.seconds_left, time = item.status == "unread" and item.seconds or nil, note = note,
    }
end

function LuminaMyBooks:buildBookRow(item)
    local L = self.L
    local middle = L.row_look == "rows" and self:usualText(item) or self:styledText(item)

    -- Right column: the "…", centred in the row.
    local dots
    if self:selecting() then
        -- Selection mode: a box that is ticked when the book is selected.
        dots = OptionSheet.iconWidget(Clipboard.isSelected(item.file) and "square-dot" or "square",
            Screen:scaleBySize(26), Blitbuffer.COLOR_BLACK)
    else
        dots = TextWidget:new{ text = "…", face = LuminaWidgets.face(18), bold = true }
        -- (the dots are at the foot of their line: in a dense row they go up, to be level with the state beside them)
        if L.row_look == "dense" then
            dots = VerticalGroup:new{ dots, VerticalSpan:new{ width = Screen:scaleBySize(12) } }
        end
    end
    -- Where the "..." sits in the row (its middle, from the row's top), for
    -- the book menu's arrow.
    item.dots_y = math.floor(L.row_h / 2)

    local thumb = CenterContainer:new{
        dimen = Geom:new{ w = L.thumb_w, h = L.row_h },
        Rounded.cover(item.file, L.thumb_w, L.thumb_h, { fill = true }),
    }
    return HorizontalGroup:new{
        thumb,
        HorizontalSpan:new{ width = L.col_gap },
        LeftContainer:new{
            dimen = Geom:new{ w = L.text_w, h = L.row_h },
            middle,
        },
        HorizontalSpan:new{ width = L.col_gap },
        RightContainer:new{
            dimen = Geom:new{ w = L.right_w, h = L.row_h },
            dots,
        },
    }
end

-- How much of an author, a series, a collection or a genre was read, or nil to tell only how many books
-- it has: the books with no author or in no collection are nothing to finish, and with a filter on some
-- of the books of the group are left out.
function LuminaMyBooks:progressOf(group)
    if group.unknown or group.no_collection or LuminaMyBooksData.isFiltering(self:filters()) then return nil end
    return GroupProgress.of(group.books, self.tab == "series")
end

-- One author / series / collection row, the same for all three, as on the
-- e-reader's series list: the first book's cover (with a small stack of edges
-- above it when there is more than one book), the name and, right under it,
-- the book count (as in a folder's row). A series row also shows its author under the name. Exactly as
-- tall as rowSize() says.
function LuminaMyBooks:buildSeriesRow(group)
    local L = self.L
    local _n, _slot, row_h = self:rowSize()
    local first = group.books[1]

    -- The picture, no wider than a cover (see group_card.lua).
    local box_w = math.floor(L.thumb_h / COVER_RATIO)
    local thumb = GroupCard.build(group.name, #group.books, firstFiles(group.books), box_w, L.thumb_h,
        { icon = GroupCard.icon(self.tab, group.name), mosaic = self.tab ~= "collections", compact = true, above = true })

    -- Authors of a series: the first book's, which the others share in
    -- almost every series. (An author's or a collection's row has no such line.)
    local authors = self.tab == "series" and first and first.authors or nil
    -- The arrow at the end of the row takes its own room.
    local pinned = self:isPinned(group)
    local arrow_w = Screen:scaleBySize(36) + PinMark.room(pinned)
    local text_w = L.list_w - L.thumb_w - L.col_gap - arrow_w
    local function authorLine(w)
        return TextWidget:new{ text = authors, face = LuminaWidgets.secondaryFace(14), max_width = w }
    end
    local progress, top, mark = self:progressOf(group), nil, GroupCard.mark(self.tab, group.name)
    if L.row_look == "rows" then
        top = VerticalGroup:new{
            align = "left",
            GroupCard.named(mark, 18, text_w, function(w)
                return TextWidget:new{ text = group.name, face = LuminaWidgets.face(17), max_width = w }
            end),
        }
        if authors then
            top[#top + 1] = VerticalSpan:new{ width = Screen:scaleBySize(4) }
            top[#top + 1] = authorLine(text_w)
        end
        -- how much of it was read (or how many books it has) goes right under the
        -- name (and the author), the whole block centred in the row, exactly as in
        -- a folder's row
        top[#top + 1] = VerticalSpan:new{ width = Screen:scaleBySize(4) }
        top[#top + 1] = GroupProgress.line(progress, #group.books, text_w)
    else
        local files = {}
        for i, b in ipairs(group.books) do files[i] = b.file end
        top = BookRow.group(L.row_look, { w = text_w, h = self:rowTextHeight(), name = group.name, mark = mark, files = files,
            progress = progress, author = authors and authorLine or nil })
    end

    -- Exactly the list's width: rows sized by their text made the list
    -- narrower on a page with a single series (no separator lines to set
    -- the width).
    return LuminaWidgets.fixed(L.list_w, row_h, HorizontalGroup:new{
        CenterContainer:new{ dimen = Geom:new{ w = L.thumb_w, h = row_h }, thumb },
        HorizontalSpan:new{ width = L.col_gap },
        LeftContainer:new{
            dimen = Geom:new{ w = text_w, h = row_h },
            top,
        },
        RightContainer:new{
            dimen = Geom:new{ w = arrow_w, h = row_h },
            PinMark.beside(OptionSheet.iconWidget("chevron-right", Screen:scaleBySize(18), Blitbuffer.Color8(0x55)), pinned),
        },
    })
end

function LuminaMyBooks:buildGroupRow(group)
    -- Authors, Series and Collections share one look.
    return self:buildSeriesRow(group)
end

-- A row of the Names view: the name of the book, author, series, collection, genre
-- or folder, cut with "..." when it is too long. A folder's is in bold, to tell it
-- from the books beside it. In selection mode a book also has its box.
function LuminaMyBooks:buildNameRow(item)
    local L = self.L
    local is_book = item.file ~= nil and not item.is_dir
    local text_w = L.list_w
    local row = OverlapGroup:new{ dimen = Geom:new{ w = L.list_w, h = L.nrow_h } }
    if is_book and self:selecting() then
        text_w = text_w - L.right_w - L.col_gap
        row[1] = RightContainer:new{
            dimen = Geom:new{ w = L.list_w, h = L.nrow_h },
            OptionSheet.iconWidget(Clipboard.isSelected(item.file) and "square-dot" or "square",
                Screen:scaleBySize(26), Blitbuffer.COLOR_BLACK),
        }
    elseif self:isPinned(item) then
        text_w = text_w - PinMark.room(true)
        row[1] = RightContainer:new{ dimen = Geom:new{ w = L.list_w, h = L.nrow_h }, PinMark.icon(16) }
    end
    row[#row + 1] = LeftContainer:new{
        dimen = Geom:new{ w = L.list_w, h = L.nrow_h },
        GroupCard.named(item.books and GroupCard.mark(self.tab, item.name), 19, text_w, function(w)
            return TextWidget:new{
                text = item.name or item.title or "",
                face = is_book and LuminaWidgets.titleFace(17) or LuminaWidgets.face(17),
                bold = item.is_dir or nil, max_width = w,
            }
        end),
    }
    return row
end

-- Message shown when the current view has nothing to list.
function LuminaMyBooks:emptyText()
    local filtering = LuminaMyBooksData.isFiltering(self:filters())
    if self.tab == "files" and not (filtering and self:showsIndex()) then return _("This folder is empty.") end
    if self.tab == "books" then
        if not filtering then return _("No books found in your home folder.") end
        return _("No books match this filter.")
    end
    if filtering then return _("No books match this filter.") end
    if self.group then return _("No books here.") end
    if self.tab == "authors" then return _("No authors found.") end
    if self.tab == "series" then return _("No series found.") end
    if self.tab == "genres" then return _("No genres found. They come from the keywords of your books.") end
    return _("No collections yet.")
end

-- In night mode, when it was chosen (Settings > Lists and groups), every other row of the list is on grey and there are no
-- lines between them. The row is built and painted with that grey as its page (see Pictures.on).
local STRIPE = 0xD4

local function hasStripes() return LuminaPrefs.get("night_stripes") == true and Screen.night_mode == true end

local Stripe = Widget:extend{ child = nil, w = 0, foot = 0 }      -- foot: where the bottom bar and the white over it start

function Stripe:getSize() return self.child:getSize() end

function Stripe:paintTo(bb, x, y)
    local out = Screen:scaleBySize(9)
    bb:paintRoundedRect(x - out, y, self.w + 2 * out, math.min(self.child:getSize().h, self.foot - y), Blitbuffer.Color8(STRIPE), Screen:scaleBySize(8))
    Pictures.on(STRIPE, function() self.child:paintTo(bb, x, y) end)
end

function Stripe:free() if self.child.free then self.child:free() end end

-- The rows of the current page, with a thin grey line between them. Always list_w x list_h, so
-- nothing moves on a short last page.
function LuminaMyBooks:buildList()
    local L = self.L
    self.folder_info, self.folder_books = {}, nil   -- fresh data for the folder cards
    if #self.list == 0 then
        return CenterContainer:new{
            dimen = Geom:new{ w = L.list_w, h = L.list_h },
            TextWidget:new{
                text = self:emptyText(),
                face = LuminaWidgets.secondaryFace(16),
                fgcolor = LuminaWidgets.subtitleColor(),
                max_width = L.list_w,
            },
        }
    end
    local groups = self:showsGroups()
    self.striped = hasStripes()
    local _n, slot_h = self:rowSize()
    local list = VerticalGroup:new{ align = "left" }
    local used = 0
    local count = #self.page_items
    local function build(item)
        if self:isNames() then return self:buildNameRow(item) end
        if groups then return self:buildGroupRow(item) end
        if item.is_dir then return self:buildFolderRow(item) end
        return self:buildBookRow(item)
    end
    for i, item in ipairs(self.page_items) do
        if self.striped and i % 2 == 1 then
            Pictures.on(STRIPE, function() list[#list + 1] = Stripe:new{ child = build(item), w = L.list_w, foot = L.H - LuminaNav.height() - Screen:scaleBySize(3) } end)
        else
            list[#list + 1] = build(item)
        end
        used = used + slot_h - L.line_h
        -- Nothing under the last row of the page.
        if i < count then
            -- A light grey rule under every row (books too: with the "…" and
            -- the file type at the right, the rows need telling apart).
            list[#list + 1] = LineWidget:new{
                dimen = Geom:new{ w = L.list_w, h = L.line_h },
                background = self.striped and Blitbuffer.COLOR_WHITE or Blitbuffer.COLOR_LIGHT_GRAY,
            }
            used = used + L.line_h
        end
    end
    list[#list + 1] = VerticalSpan:new{ width = math.max(0, L.list_h - used) }
    return list
end

-- What goes on a book cover in grid view: nothing but the square of selection mode ──
local function selectSize() return Screen:scaleBySize(24) end

-- The cover's bottom right corner, which the book menu points at.
local function menuCorner(rect)
    local z = Screen:scaleBySize(40)
    return { x = rect.x + rect.w - z, y = rect.y + rect.h - z, w = z, h = z }
end

local OutlinedIcon = require("lumina.ui.outlined_icon")  -- shared with Home (library_shelf.lua)

-- The square of selection mode, in the corner of a cover: empty, or ticked
-- (square-dot) when the book is selected.
function LuminaMyBooks:selectIcon(selected)
    self.select_icons = self.select_icons or {}
    local name = selected and "square-dot" or "square"
    if not self.select_icons[name] then
        self.select_icons[name] = OutlinedIcon:new{ name = name, size = selectSize() }
    end
    return self.select_icons[name]
end

-- How many items a folder holds (hidden files and .sdr folders left out).
local function folderCount(path)
    local count = 0
    local ok, iter, state = pcall(lfs.dir, path)
    if ok then
        for name in iter, state do
            if name:sub(1, 1) ~= "." and not name:match("%.sdr$") then count = count + 1 end
        end
    end
    return count
end

local function itemsText(count)
    return count == 1 and _("1 item") or string.format(_("%d items"), count)
end

-- What a folder of the Files grid shows: how many books it holds (those in its
-- subfolders too) and its first books, whose covers (or spines) are on the card.
-- The first ones are those that come first by name among the books directly
-- in the folder, and then the ones of its subfolders. All of it comes from
-- the library scan (already in memory), never from reading the disk again.
function LuminaMyBooks:folderInfo(path)
    self.folder_info = self.folder_info or {}
    local cached = self.folder_info[path]
    if cached then return cached end
    if not self.folder_books then
        local ok, books = pcall(LuminaLibrary.scan)
        self.folder_books = (ok and type(books) == "table") and books or false
    end
    local info = { count = 0, files = {} }
    if self.folder_books then
        local prefix = path .. "/"
        -- a home folder saved with a trailing "/" gives the scan paths with "//"
        local home = G_reader_settings and G_reader_settings:readSetting("home_dir")
        local doubled = type(home) == "string" and home:sub(-1) == "/"
        local n, first = 0, {}       -- first: { key, file }, in order, no more than a card can show
        for _i, b in ipairs(self.folder_books) do
            local f = b.file
            local cmp = f
            if f and doubled then cmp = f:gsub("//+", "/") end
            if cmp and cmp:sub(1, #prefix) == prefix then
                n = n + 1
                local rel = cmp:sub(#prefix + 1)
                -- books in the folder itself ("0") before those in subfolders ("1")
                local key = (rel:find("/", 1, true) and "1" or "0") .. rel:lower()
                local at = #first + 1
                while at > 1 and key < first[at - 1].key do at = at - 1 end
                if at <= GroupCard.MOST then
                    table.insert(first, at, { key = key, file = f })
                    first[GroupCard.MOST + 1] = nil
                end
            end
        end
        info.count = n
        for i, e in ipairs(first) do info.files[i] = e.file end
        info.file = info.files[1]
    else
        info.count = folderCount(path)
    end
    self.folder_info[path] = info
    return info
end

-- A folder in grid view (Files): a card like the collections of a Kindle. The
-- folder's name on a white header; below it, the cover of its first book as
-- the background (grey when it has no book) with a folder icon on it holding
-- the number of books inside (see folder_card.lua). The card follows Settings
-- > Rounded corners and the cover outline.
function LuminaMyBooks:buildFolderTile(item)
    local L = self.L
    local info = self:folderInfo(item.path)
    return GroupCard.build(item.name, info.count, info.files, L.grid_cell_w, L.grid_cover_h, { above = true })
end

-- A collection (or an author, a series, a genre) in grid view, when its picture
-- is a card: the same as a folder's. Its name and count are on the card, so
-- no text goes under it and it is as tall as a cover (the cover-only cell).
function LuminaMyBooks:buildGroupTile(item)
    local L = self.L
    return GroupCard.build(item.name, #item.books, firstFiles(item.books), L.grid_cell_w, L.grid_cover_h,
        { icon = GroupCard.icon(self.tab, item.name), mark = GroupCard.mark(self.tab, item.name), above = true,
            progress = self:progressOf(item) })
end

-- The case of a series among the books: as tall as a cover (what goes under the covers has nothing to tell of it).
function LuminaMyBooks:buildCaseTile(item, w)
    local members = {}
    for i, b in ipairs(item.books) do members[i] = { file = b.file, title = b.title, volume = Spine.volume(b.series_index) } end
    return CaseCard.build({ name = item.name, members = members }, w, self.L.grid_cover_h)
end

-- Where the cover is inside a cell whose top left is (x, y): it fills the top of it, as all the
-- covers are the same size. `w`: the width of the cell, when each one has its own (see gridPlaces).
function LuminaMyBooks:coverRect(x, y, w)
    local L = self.L
    return { x = x, y = y, w = w or L.grid_cell_w, h = L.grid_cover_h }
end

-- Where each cell of a row of the grid starts and how wide it is ({ x, w } for each column). They are columns, all
-- alike, unless the covers keep their own width (Settings > Covers > Covers in grid view > Same height).
function LuminaMyBooks:gridPlaces(r)
    local L = self.L
    local places, widths = {}, {}
    local even = LuminaPrefs.choice("cover_look") == "even" and not self:showsGroups()
    for c = 1, L.grid_cols do
        places[c] = { x = (c - 1) * (L.grid_cell_w + L.grid_gap_x), w = L.grid_cell_w }
        local item = even and self.page_items[(r - 1) * L.grid_cols + c]
        if item then widths[c] = (item.is_dir or item.case) and L.grid_cell_w or CoverRow.width(item.file, L.grid_cover_h) end
    end
    if #widths == 0 then return places end
    return CoverRow.fit(widths, L.grid_w, L.grid_gap_x, #widths == L.grid_cols)
end

-- A few authors, series... as cards that fill the page. As tall as buildGrid.
function LuminaMyBooks:buildGroupPage(m)
    local L, groups = self.L, {}
    for i, item in ipairs(self.page_items) do
        local titles, first = {}, item.books[1]
        for k, b in ipairs(item.books) do titles[k] = b.title end
        groups[i] = {
            name = item.name, count = #item.books, files = firstFiles(item.books), titles = titles,
            icon = GroupCard.icon(self.tab, item.name), mark = GroupCard.mark(self.tab, item.name),
            mosaic = self.tab ~= "collections", progress = self:progressOf(item), pinned = self:isPinned(item),
            author = self.tab == "series" and first and first.authors or nil,
        }
    end
    local page, places = GroupPage.draw(L.grid_w, L.grid_h, groups, m)
    self.grid_cards = places
    return VerticalGroup:new{ align = "left", VerticalSpan:new{ width = L.grid_top }, page }
end

-- Grid view: rows of covers. A book is its cover, with nothing on it, and how far
-- it is under it; an author, a series, a genre or a collection has its picture, and
-- under it how much of it was read and its name, or is a card (see groupCards).
-- Covers stand on a common bottom line. Exactly grid_h tall.
function LuminaMyBooks:buildGrid()
    local L = self.L
    self.folder_info, self.folder_books = {}, nil
    self.grid_cards = nil      -- where the cards are, when they fill the page (see gridCellAt)
    if #self.list == 0 then
        return CenterContainer:new{
            dimen = Geom:new{ w = L.grid_w, h = L.grid_h },
            TextWidget:new{
                text = self:emptyText(), face = LuminaWidgets.secondaryFace(16),
                fgcolor = LuminaWidgets.subtitleColor(), max_width = L.grid_w,
            },
        }
    end
    local few = self:fewGroups()
    if few then return self:buildGroupPage(few) end
    local grid = VerticalGroup:new{ align = "left", VerticalSpan:new{ width = L.grid_lead } }
    local used = L.grid_lead
    local progress = LuminaPrefs.progressLook()
    local group_cards = self:groupCards()
    self.grid_places = {}      -- by row, for the taps (see gridCellAt)
    for r = 1, L.grid_rows do
        local row = HorizontalGroup:new{ align = "top" }
        local any = false
        local places = self:gridPlaces(r)
        self.grid_places[r] = places
        for c = 1, #places do
            local item = self.page_items[(r - 1) * L.grid_cols + c]
            local cell_w = places[c].w
            if c > 1 then row[#row + 1] = HorizontalSpan:new{ width = places[c].x - places[c - 1].x - places[c - 1].w } end
            if item then
                any = true
                local is_group = item.books ~= nil
                -- (the text under a group takes height from its cover, which then gets
                -- narrower than the cell too, or too much of the picture would be cut)
                local cw = L.grid_cell_w
                if is_group then cw = math.min(cw, math.floor(L.grid_cover_h / GROUP_RATIO)) end
                local file = item.file
                local cover, seal
                local pinned = self:isPinned(item)
                local function marked(card) return pinned and PinMark.over(card, card.pic_w or card:getSize().w) or card end
                if item.is_dir or item.case or (is_group and group_cards) then
                    cover = nil   -- a folder tile and a card are built whole below
                elseif is_group then
                    cover = marked(GroupCard.build(item.name, #item.books, firstFiles(item.books), cw, L.grid_cover_h,
                        { icon = GroupCard.icon(self.tab, item.name), mosaic = self.tab ~= "collections", compact = true, fill = true }))
                else
                    -- (in selection mode the corner of the cover is for the square)
                    local state = (progress == "foot" or progress == "seal") and not self:selecting() and CoverProgress.state(
                        item.status == "reading" and item.percent or nil, item.status == "finished", item.status == "onhold") or nil
                    cover, seal = CoverProgress.cover(file, cell_w, L.grid_cover_h, state)
                    cover = LuminaWidgets.fixed(cell_w, L.grid_cover_h, cover)
                end
                if item.is_dir then
                    row[#row + 1] = marked(self:buildFolderTile(item))
                elseif item.case then
                    row[#row + 1] = marked(self:buildCaseTile(item, cell_w))
                elseif is_group and group_cards then
                    row[#row + 1] = marked(self:buildGroupTile(item))
                elseif is_group then
                    row[#row + 1] = VerticalGroup:new{
                        align = "left",
                        HorizontalGroup:new{ cover, HorizontalSpan:new{ width = L.grid_cell_w - cw } },
                        LeftContainer:new{
                            dimen = Geom:new{ w = L.grid_cell_w, h = L.gcount_h },
                            GroupProgress.line(self:progressOf(item), #item.books, cw, true),
                        },
                        GroupCard.named(GroupCard.mark(self.tab, item.name), 14, L.grid_cell_w, function(w)
                            -- (a word that is too long even in small letters is cut anyway: not small as well)
                            local size, fits = FolderCard.nameSize(item.name, w, true)
                            return TextBoxWidget:new{ text = item.name, face = LuminaWidgets.face(fits and size or 13), width = w,
                                line_height = 0, height = L.gname_h, height_adjust = true, height_overflow_show_ellipsis = true }
                        end, LuminaWidgets.face(13).size),
                    }
                else
                    local rect = self:coverRect(0, 0, cell_w)
                    local cell = OverlapGroup:new{
                        dimen = Geom:new{ w = cell_w, h = L.grid_cell_h },
                        cover,
                        CoverBadge.Overlay:new{
                            w = cell_w, h = L.grid_cover_h,
                            rect = rect,
                            -- selection mode: a square (ticked when selected); else the
                            -- round seal of how far it is, when that is chosen
                            more = self:selecting() and self:selectIcon(Clipboard.isSelected(file)) or seal,
                            more_size = self:selecting() and selectSize() or CoverProgress.sealSize(),
                        },
                    }
                    local tag = progress == "under" and ProgressTag.make{
                        w = rect.w, h = L.grid_tag_h, pct = (item.status == "reading") and item.percent or nil,
                        done = item.status == "finished", onhold = item.status == "onhold",
                    }
                    if tag then
                        tag.overlap_offset = { rect.x, L.grid_cover_h }
                        cell[#cell + 1] = tag
                    end
                    row[#row + 1] = cell
                end
            else
                row[#row + 1] = HorizontalSpan:new{ width = L.grid_cell_w }
            end
        end
        if not any then break end
        if r > 1 then
            grid[#grid + 1] = VerticalSpan:new{ width = L.grid_gap_y }
            used = used + L.grid_gap_y
        end
        grid[#grid + 1] = LuminaWidgets.fixed(L.grid_w, L.grid_cell_h, row)
        used = used + L.grid_cell_h
    end
    grid[#grid + 1] = VerticalSpan:new{ width = math.max(0, L.grid_top + L.grid_h - used) }
    return grid
end

-- The grid cell under `pos`: its item, its column, its top left corner on
-- screen, its width and its height. nil outside the cells (gaps, empty places).
function LuminaMyBooks:gridCellAt(pos)
    local L = self.L
    if pos.y >= L.y_grid_end then return nil end
    if self.grid_cards then
        local x, y = pos.x - L.list_x, pos.y - L.y_list - L.grid_top
        for i, c in ipairs(self.grid_cards) do
            if x >= c.x and x <= c.x + c.w and y >= c.y and y <= c.y + c.h then
                -- (the column only tells which half of the page it is in)
                return self.page_items[i], c.x + c.w / 2 > L.grid_w / 2 and L.grid_cols or 0,
                    L.list_x + c.x, L.y_list + L.grid_top + c.y, c.w, c.h
            end
        end
        return nil
    end
    local rel_x, rel_y = pos.x - L.list_x, pos.y - L.y_list - L.grid_lead
    if rel_x < 0 or rel_y < 0 then return nil end
    local row = math.floor(rel_y / (L.grid_cell_h + L.grid_gap_y))
    local places = self.grid_places and self.grid_places[row + 1]
    if row >= L.grid_rows or not places then return nil end
    local cell_y = L.y_list + L.grid_lead + row * (L.grid_cell_h + L.grid_gap_y)
    if pos.y - cell_y > L.grid_cell_h then return nil end
    for c, place in ipairs(places) do
        if rel_x >= place.x and rel_x <= place.x + place.w then
            local item = self.page_items[row * L.grid_cols + c]
            if not item then return nil end
            return item, c - 1, L.list_x + place.x, cell_y, place.w, L.grid_cell_h
        end
    end
    return nil
end

-- Where a menu of a whole grid cell (a collection, a folder) points: the cell,
-- opening to its left or right edge depending on the column.
function LuminaMyBooks:cellAnchor(col, cell_x, cell_y, cell_w, cell_h)
    local L = self.L
    return Geom:new{ x = cell_x, y = cell_y, w = cell_w, h = cell_h },
        (col < L.grid_cols / 2) and "left" or "right"
end

-- The book menu of a grid book, opened by a long-press. It points at the bottom
-- right corner of the cover.
function LuminaMyBooks:openGridMenu(item, col, cell_x, cell_y, cell_w)
    local L = self.L
    local z = menuCorner(self:coverRect(cell_x, cell_y, cell_w))
    self:openBookMenu(item.file, Geom:new{ x = z.x, y = z.y, w = z.w, h = z.h },
        col < L.grid_cols / 2 and "left" or "right", item)
end

-- A tap on the grid: on a series, its books
-- open; on a book, the book opens (its menu is a long-press away).
function LuminaMyBooks:onGridTap(pos)
    local item = self:gridCellAt(pos)
    if not item then return end
    if item.is_dir then
        self:openFolder(item.path)
        return
    end
    if item.books then
        self:openGroup(item)
        return
    end
    if self:selecting() and item.file then
        -- Selection mode: a tap anywhere on a book ticks it.
        self:toggleSelect(item.file)
        return
    end
    LuminaReader.tapOpen(self, item.file)
end

-- A long-press on a grid book: its book menu.
function LuminaMyBooks:onGridHold(pos)
    local item, col, cell_x, cell_y, cell_w, cell_h = self:gridCellAt(pos)
    if not item then return end
    if item.is_dir then
        if not self:selecting() then
            local anchor, align = self:cellAnchor(col, cell_x, cell_y, cell_w, cell_h)
            self:showFolderMenu(item.path, anchor, align)
        end
        return
    end
    if self:selecting() then
        if item.file then self:toggleSelect(item.file) end
        return
    end
    if item.books then
        self:holdGroup(item, self:cellAnchor(col, cell_x, cell_y, cell_w, cell_h))
        return
    end
    -- a book, wherever it is: its menu (inside a collection it also has "Remove from collection")
    self:openGridMenu(item, col, cell_x, cell_y, cell_w)
end

function LuminaMyBooks:onListTap(pos)
    if self:isGrid() then return self:onGridTap(pos) end
    local L = self.L
    local groups = self:showsGroups()
    local _n, slot_h = self:rowSize()
    local i = math.floor((pos.y - L.y_list) / slot_h) + 1
    local item = self.page_items and self.page_items[i]
    if not item then return end
    if item.is_dir then
        self:openFolder(item.path)
    elseif groups then
        self:openGroup(item)
    elseif self:selecting() and item.file then
        -- Selection mode: a tap on a book ticks it (a folder still opens).
        self:toggleSelect(item.file)
    elseif not self:isNames() and pos.x >= L.list_x + L.list_w - L.dots_w then
        -- (Names has no "...": there a hold opens the menu)
        -- The book menu, pointing right at the "..." (see buildBookRow). Inside a
        -- collection it also has "Remove from collection".
        local dots_h = Screen:scaleBySize(20)
        local dy = item.dots_y or math.floor(slot_h / 2)
        self:openBookMenu(item.file, Geom:new{
            x = L.list_x + L.list_w - L.dots_w, y = L.y_list + (i - 1) * slot_h + dy - math.floor(dots_h / 2),
            w = L.dots_w, h = dots_h,
        }, "side", item)
    else
        LuminaReader.tapOpen(self, item.file)
    end
end

function LuminaMyBooks:onNextListPage()
    self:goToPage(self.page + 1)
    return true
end

function LuminaMyBooks:onPrevListPage()
    self:goToPage(self.page - 1)
    return true
end

function LuminaMyBooks:goToPage(page)
    page = math.max(1, math.min(self.pages, page))
    if page == self.page then return end
    self.page = page
    self:refreshList()
end

-- Files tab ------------------------------------------------------------

-- A folder row: folder icon, name, and how many items are inside.
function LuminaMyBooks:buildFolderRow(item)
    local L = self.L
    local _n, _slot, row_h = self:rowSize()
    local count = folderCount(item.path)
    -- the folders' card with the folder icon in its header in the name's
    -- place (the text beside has the name and the count)
    local info = self:folderInfo(item.path)
    local thumb = GroupCard.build(item.name, info.count, info.files, L.thumb_w, L.thumb_h,
        { compact = true, above = true })
    local pinned = self:isPinned(item)
    local arrow_w = L.chevron + PinMark.room(pinned)
    local text_w = L.list_w - L.thumb_w - 3 * L.col_gap - arrow_w
    local text
    if L.row_look == "rows" then
        text = VerticalGroup:new{
            align = "left",
            TextWidget:new{ text = item.name, face = LuminaWidgets.face(17), max_width = text_w },
            VerticalSpan:new{ width = Screen:scaleBySize(4) },
            TextWidget:new{
                text = itemsText(count),
                face = LuminaWidgets.secondaryFace(14),
                fgcolor = LuminaWidgets.subtitleColor(),
                max_width = text_w,
            },
        }
    else
        text = BookRow.group(L.row_look, { w = text_w, h = self:rowTextHeight(), name = item.name,
            files = info.files, total = info.count })
    end
    return HorizontalGroup:new{
        CenterContainer:new{
            dimen = Geom:new{ w = L.thumb_w, h = row_h },
            thumb,
        },
        HorizontalSpan:new{ width = L.col_gap },
        LeftContainer:new{
            dimen = Geom:new{ w = text_w, h = row_h },
            text,
        },
        HorizontalSpan:new{ width = L.col_gap },
        CenterContainer:new{
            dimen = Geom:new{ w = arrow_w, h = row_h },
            PinMark.beside(LuminaWidgets.icon("chevron.right", L.chevron), pinned),
        },
    }
end

function LuminaMyBooks:showTab(id)
    -- The selection survives only a tap on Files while already on Files.
    if id ~= "files" or self.tab ~= "files" then Clipboard.exitSelect() end
    if id == "files" then
        -- The Files tab always opens at the user's home folder, also when it
        -- is tapped again from inside a subfolder: the way back to home.
        local at_home = self.tab == "files" and not self.group
            and self:currentFolder() == self:filesRoot() and not self.loose
        if at_home then return end
        self.folder = nil   -- currentFolder() falls back to the home folder
        self.loose, self.index_page = nil, nil
        self.folder_pages = nil
    elseif id == self.tab and not self.group and not self.case then
        return
    end
    self:setTab(id)
    self.group, self.case = nil, nil
    self.page = 1
    self:applyList()
    self:refresh()
end

-- The open tab was turned off in Settings > Library > Tabs: the first
-- tab that is on opens instead.
function LuminaMyBooks:keepTabOn()
    if LuminaTabs.isEnabled(self.tab) then return end
    self:setTab(LuminaTabs.first())
    self.group, self.case, self.group_page, self.page = nil, nil, nil, 1
    Clipboard.exitSelect()
end

-- Shows the books of one author, series, collection or genre. The group list page
-- is remembered so the back pill returns to it.
function LuminaMyBooks:openGroup(group)
    Clipboard.exitSelect()
    if group.case then
        self.case = { key = group.case, name = group.name, page = self.page }
        self.page = 1
        self:applyList()
        self:refresh()
        return
    end
    self.group = group
    self.group_page = self.page
    self.page = 1
    self:applyList()
    self:refresh()
end

function LuminaMyBooks:closeGroup()
    Clipboard.exitSelect()
    if self.case then
        self.page, self.case = self.case.page or 1, nil
    else
        self.group = nil
        self.page = self.group_page or 1
    end
    self:applyList()
    self:refresh()
end

-- Another view for the open tab (see data/library_views.lua).
function LuminaMyBooks:setView(id)
    LibraryViews.set(self.tab, id)
    self.view = id
    self.page, self.pill_page = 1, 1
    self:applyList()
    self:refresh()
end

-- Saves a new filter or sort choice (nil: nothing chosen) and redraws
-- the list from page 1. The sheet stays open, so several can be changed. The
-- filters and the order are the open tab's own; the others go under `key`.
function LuminaMyBooks:setChoice(field, id, key)
    self[field] = id
    if TAB_FIELDS[field] then self:saveTabChoices() else saveChoice(key, id) end
    self.page = 1
    self.pill_page = 1
    if self.group and (field == "filter" or field == "lang" or field == "kind" or field == "rating") then
        -- The open author / series / collection shows only what passes the filters.
        self.group = self:findGroup(self.tab, self.group.key) or self.group
    end
    self:applyList()
    self:refresh()
end

-- "Clear" of the filters: no status, rating, type or language. One redraw for all of it.
function LuminaMyBooks:clearFilters()
    self.filter, self.lang, self.kind, self.rating = "all", nil, nil, nil
    self:saveTabChoices()
    self.page = 1
    self.pill_page = 1
    if self.group then
        self.group = self:findGroup(self.tab, self.group.key) or self.group
    end
    self:applyList()
    self:refresh()
end

-- The adjust button: the same sheet as Home (see view_sheet.lua). The Books tab has all of it; the lists of authors, series
-- and collections have their view and A to Z / Z to A; inside a group (a collection, series, author) the books have every
-- order too, as in Files. The view, the format of the list and the filters are the open tab's own; the filters that are on show
-- as black pills under the tabs. "Use in all tabs" gives its view and its format to the others.
function LuminaMyBooks:showViewDialog()
    -- (the rows are measured again when the page is drawn, as after any change in Settings: see paintTo)
    local function measureAgain()
        self.page = 1
        UIManager:setDirty(self, "ui")
    end
    local title
    local tabs, before = {}, nil          -- before: how every tab was, for Undo
    for i, tab in ipairs(visibleTabs()) do
        tabs[i] = tab.id
        if tab.id == self.tab then title = tab.text end
    end
    local layout = {
        selected = self.view, names = true,
        on_pick = function(id) self:setView(id) end,
        format = {
            selected = LibraryViews.look(self.tab),
            on_pick = function(id)
                LibraryViews.setLook(self.tab, id)
                measureAgain()
            end,
        },
        all = #tabs > 1 and {
            state = function() return LibraryViews.allLike(self.tab, tabs) and "same" or "other" end,
            apply = function()
                before = LibraryViews.putInAll(self.tab, tabs)
                return #tabs
            end,
            undo = function() LibraryViews.putBack(before) end,
        } or nil,
        case = self:hasCases() and {
            on = LuminaPrefs.get("series_case") == true,
            on_pick = function(on)
                LuminaPrefs.set("series_case", on)
                measureAgain()
            end,
        } or nil,
        folders = self.tab == "files" and {
            icon = "folder", name = _("Folders"), selected = LuminaPrefs.choice("library_folders"),
            options = { { id = "inside", label = _("Normal") }, { id = "index", label = _("Index beside the books") } },
            on_pick = function(id)
                LuminaPrefs.set("library_folders", id)
                measureAgain()
            end,
        } or nil,
    }
    local o = { title = title, layout = layout, on_clear = function() self:clearFilters() end }
    if self:filtersApply() then
        -- no status chosen is the filter "all"
        o.status = {
            selected = (self.filter ~= "all") and self.filter or nil,
            on_pick = function(id) self:setChoice("filter", id or "all") end,
        }
        o.rating = { selected = self.rating, on_pick = function(id) self:setChoice("rating", id) end }
        o.kind = {
            list = BookType.available(self.books), selected = self.kind,
            on_pick = function(id) self:setChoice("kind", id) end,
        }
        o.lang = {
            list = BookLang.languages(self.books), selected = self.lang,
            on_pick = function(id) self:setChoice("lang", id) end,
        }
    end
    if self.tab == "books" or self.tab == "files" or self.group then
        o.sort, o.alpha = { selected = self.sort, more = true }, { selected = self.alpha }
        o.on_order = function(sort, alpha)
            self.alpha = alpha
            self:setChoice("sort", sort)
        end
    elseif self:showsGroups() then
        -- the lists always have an order: A-Z unless Z-A is chosen
        o.alpha = { selected = (self.group_sort == "name_desc") and "za" or "az", always = true }
        o.on_order = function(_sort, alpha)
            self:setChoice("group_sort", (alpha == "za") and "name_desc" or "name_asc", GROUP_SORT_KEY)
        end
    end
    ViewSheet.show(o)
end

-- `need`: the file browser is really needed (the book menu): with a book
-- parked it is made now. Hooking its refresh does not need it.
fileChooser = function(need)
    local fm
    if need then
        fm = require("lumina.ui.park").fm()
    else
        local FileManager = package.loaded["apps/filemanager/filemanager"]
        fm = FileManager and FileManager.instance
    end
    return fm and fm.file_chooser
end

-- KOReader's book menu for `file`: the dialog the file browser shows on a
-- long-press (book status, delete, book information, and so on). It opens on
-- top of this screen; changes it makes are picked up by hookFileManager.
-- Lumina's book menu (Read now, View Details, KOReader Details), pointing
-- at `anchor` (a Geom on screen). Changes made from it reload the list.
-- `align` "side" opens it beside the anchor (book rows, as on the e-reader).
-- `item` (optional) is the list item of the book; inside a collection it adds
-- "Remove from collection" (it asks first, see confirmRemoveFromCollection).
function LuminaMyBooks:openBookMenu(file, anchor, align, item)
    local on_remove, on_select, on_add_to_collection
    if item and self:inCollection() then
        on_remove = function() self:confirmRemoveFromCollection(item) end
    end
    -- Uncollected: add this book to collections without going through Select.
    if item and self:inUncollected() and not item.is_dir then
        on_add_to_collection = function() self:addSelectedToCollections({ file }) end
    end
    -- Select: on Files (while the clipboard is empty) and inside a collection.
    local can_select = (self.tab == "files" and not Clipboard.hasBoard()) or self:inCollection() or self:inUncollected()
    if item and can_select and not item.is_dir and not self:selecting() then
        on_select = function()
            Clipboard.enterSelect()
            Clipboard.add(file)
            self:refresh()
        end
    end
    require("lumina.ui.book_menu").show{
        file = file, screen = self, anchor = anchor,
        on_remove = on_remove,
        on_select = on_select,
        on_add_to_collection = on_add_to_collection,
        align = align ~= "side" and align or nil, side = align == "side",
        koreader = true,   -- the Library tab is where a book gets edited
        on_change = function() self:scheduleReload() end,
    }
end

-- Screen rectangle of the "..." column of the list row under `pos`.
function LuminaMyBooks:rowRect(pos)
    local L = self.L
    local _n, slot_h, row_h = self:rowSize()
    local i = math.floor((pos.y - L.y_list) / slot_h)
    return Geom:new{ x = L.list_x + L.list_w - L.dots_w, y = L.y_list + i * slot_h, w = L.dots_w, h = row_h }
end

function LuminaMyBooks:showBookMenu(file)
    local fc = fileChooser(true)
    local show = fc and (fc.showFileDialog or fc.onFileHold)
    local ok = false
    if show then
        local item = { path = file, file = file, is_file = true, text = file:match("[^/]+$") }
        ok = pcall(show, fc, item)
    end
    if not ok then
        Toast.error(_("The book menu is not available."))
    end
end

-- The file browser refreshes its file list after every change made from the
-- book menu (status, delete, reset, ...). While this screen is open, that
-- refresh also reloads My Books. Undone in onCloseWidget.
function LuminaMyBooks:hookFileManager()
    local fc = fileChooser()
    if not fc or not fc.refreshPath then return end
    local orig = fc.refreshPath
    local own = rawget(fc, "refreshPath")
    fc.refreshPath = function(...)
        local result = orig(...)
        self:scheduleReload()
        return result
    end
    self.unhook = function()
        fc.refreshPath = own  -- nil restores the class method
    end
end

-- Reloads once on the next tick, however many refreshes come in together.
function LuminaMyBooks:scheduleReload()
    if self.reload_pending or self.closed then return end
    self.reload_pending = true
    UIManager:nextTick(function()
        self.reload_pending = false
        if not self.closed then self:reload() end
    end)
end

-- Reads the library again and redraws the current view. An open group is
-- found again by its key; if it is gone, the group list is shown instead.
function LuminaMyBooks:reload()
    LuminaLibrary.invalidate()
    BookLang.forget()
    Genres.forget()
    self.books = LuminaMyBooksData.getBooks()
    if self.group then
        local key = self.group.key
        self.group = nil
        self.group = self:findGroup(self.tab, key)
        if not self.group then self.page, self.case = self.group_page or 1, nil end
    end
    self:applyList()
    self:refresh()
end

-- A setting changed in Settings (rows per page, cover outline, rounded
-- corners...): lay the screen out again with it, on the page it was on.
function LuminaMyBooks:paintTo(bb, x, y)
    -- Rotated (or resized) since it was built: lay it out again first.
    -- (or the bars were changed in Settings: the bottom one may be there or not)
    if LuminaMetrics.sizeChanged(self) or self.bars_sig ~= LuminaPrefs.barsSignature() then self:relayout() end
    if self.prefs_rev ~= nil and LuminaPrefs.revision() ~= self.prefs_rev then
        self.prefs_rev = LuminaPrefs.revision()
        self:keepTabOn()
        self:measureAll()
        self:applyList()
        self[1] = self:build()
    elseif self.night ~= Screen.night_mode then      -- (the lists and the outline can be others in night mode)
        self[1] = self:build()
    end
    InputContainer.paintTo(self, bb, x, y)
end

-- Back from a book on a parked screen (session.lua). The file browser was
-- replaced while reading, so the refresh hook moves to the new one; then
-- the list is read again for the new progress and status.
function LuminaMyBooks:onLuminaReturn()
    if self.unhook then self.unhook() self.unhook = nil end
    self:hookFileManager()
    self:scheduleReload()
end

function LuminaMyBooks:onCloseWidget()
    self.closed = true
    if self.unhook then
        self.unhook()
        self.unhook = nil
    end
end

-- The Back key (or gesture): one step back, not out of Lumina. In order:
-- leave the selection mode; leave the author / series / collection / genre
-- being shown (back to the list); go up one folder in Files (never above the
-- home folder); from the top of a tab go to Home. Home is where Back leaves
-- Lumina (see home.lua).
function LuminaMyBooks:onBack()
    if Clipboard.isSelecting() then
        self:exitSelect()
        return true
    end
    if self.group or self.case then
        self:closeGroup()
        return true
    end
    if self:showsIndex() and (self.loose or self:currentFolder() ~= self:filesRoot()) then
        self:folderUp()
        return true
    end
    if self.tab == "files" and self:currentFolder() ~= self:filesRoot() then
        self:openFolder(self:parentFolder())
        return true
    end
    if require("lumina.ui.router").show("home", self) then return true end
    return self:onClose()
end

function LuminaMyBooks:onClose()
    require("lumina.ui.park").closeScreen(self)
    return true
end

-- The rest of the class lives in two files, mixed into it here: the
-- collections' own actions (rename, remove, add, remove the selected books)
-- and the Files tab (folders, copy / move / delete). They add methods to
-- this class and use `self` as every other method does.
local mixin_ctx = { countText = countText }
require("lumina.ui.mybooks_collections").install(LuminaMyBooks, mixin_ctx)
require("lumina.ui.mybooks_files").install(LuminaMyBooks, mixin_ctx)

return LuminaMyBooks
