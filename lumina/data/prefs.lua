-- lumina/data/prefs.lua — Lumina
-- Lumina's own settings (Lumina Settings in the More tab), kept together in
-- one table in KOReader's settings file. Builds no widgets.

local LuminaPrefs = {}

local KEY = "lumina_settings"

-- Goes up on every change, so a screen can tell whether settings changed
-- while it was open.
local revision = 0

function LuminaPrefs.revision()
    return revision
end

local DEFAULTS = {
    cover_rows = 5,
    update_channel     = "stable",       -- "Check for updates": the "stable" releases, or the "beta" branch (see data/updater.lua)
    -- Goals in the statistics (see ui/general_stats.lua): minutes to read a day, books to finish in a year.
    goal_daily_min     = 30,
    goal_year_books    = 12,
    battery            = "fill",         -- "fill" or "percent"
    -- The top of Home (Settings > Home > Top of Home): "current" is one card with the
    -- book being read (see ui/home_current.lua),
    -- "clock" the time and the day (see ui/home_clock.lua), with "clock_quote" also a line from a book
    -- that mentions the time (off by default),
    -- "goal" the daily goal with the last 7 days and the streak (see ui/home_goal.lua; off by default).
    home_top           = "current",
    -- How it looks (the same page of Settings; see CHOICES below for what each one can be):
    home_top_show      = true,           -- off: no top, the shelves take the whole screen
    home_tabs_row      = false,          -- the tabs in a row over the shelf; off: in the black button of the bottom bar (see homeTabsAway)
    home_top_layout    = "one",          -- one view at a time, a "pair" side by side, a large one and two small ones ("lead"),
                                         -- "trio", "quad", or a "strip" of one line (see TOP_EACH)
    top_look           = "fresh",        -- how the cards of the views are drawn: "fresh", or the "classic" ones with the looks below
    current_layout     = "cover",        -- the Current book card: "cover" beside the text, "compact" or "showcase"
    current_buttons    = "all",          -- its buttons: "all" three, "read" (only Read now) or "none"
    current_recent     = false,          -- and on it, too, the two books opened before (see ui/home_recent.lua)
    recent_look        = "swipe",        -- how: a "swipe" over the card goes from one to another, or the "covers" of the other two are on it
    goal_look          = "ring",         -- the Daily goal card: a "ring", a "bar" or a big "number"
    week_look          = "bars",         -- the Your week card: "bars", "circles" or a "line"
    calendar_look      = "squares",      -- the Reading calendar card: "squares", this "month" or a bar for each of the "weeks"
    quote_look         = "marks",        -- the Highlight card: with quotation "marks", the cover "beside" it, or "black"
    clock_look         = "digital",      -- the Clock card: "digital" or "analog"
    -- The drawing of three tabs of Statistics (Settings > Reading a book):
    stats_week         = "bars",         -- "bars" or a "line"
    stats_month        = "month",        -- the "month" with its days joined, the same with the "minutes" of each, or circles that are "growing"
    stats_year         = "bars",         -- "bars", a "line" or every one of its "days"
    series_card        = "volumes",      -- the Series and next book card: the "volumes" of the series, or only the "next" one
    -- The two bars (Settings > Bars and fonts):
    clock_place        = "left",         -- the clock of the status bar: at the "left" or in the "center"
    bar_icons          = "each",         -- brightness, Wi-Fi and search: "each" with its icon, or one "button" for the three
    nav_show           = true,           -- the bottom bar; off: its two tabs go to the status bar
    nav_look           = "named",        -- the bottom bar: a black button with the name of the screen ("named"), only "icons", with their "names", or a "pill"
    -- The books and the groups on Home and in the Library (Settings > List view, Covers and groups):
    cover_look         = "same",         -- covers in grid view: all the "same" size, or "even" (one height, each its own width)
    group_picture      = "mosaic",       -- the picture of every group of books: a series, an author, a genre, a collection, a folder.
                                         -- Its volumes held together by a "band", "sheets" of paper behind the first cover, a
                                         -- "mosaic", "four" covers (two by two) or only the first, "plain". It is only about the
                                         -- covers: in a grid, what goes with them is always the next one
    group_foot         = "black",        -- in grid view, the foot of those covers, with the name of the group: "black" (the simple one), with
                                         -- the bar as its "seam", the count on a "seal", "centered", "lined", the covers "framed", or
                                         -- "graphite"
    group_paper        = "black",        -- what is behind that name, by day and at night: "black" or "white". Not for "graphite"
    series_case        = false,          -- in grid view, the volumes of a series together among the books (see data/series_case.lua)
    progress_show      = true,           -- how far each book is, on the covers of the grids
    progress_look      = "foot",         -- where: at the "foot" of the cover or in a round "seal". Never outside it
    -- What else is drawn on the covers of the grids, each with its switch (see ui/cover_labels.lua). The first three go with
    -- the look "foot":
    cover_bar          = true,           -- the bar of how far a book is
    cover_percent      = true,           -- "62%"
    cover_pages        = true,           -- how many pages it has, while it is being read
    cover_volume       = true,           -- "Vol. 2", in the books of a series
    cover_favorite     = true,           -- the ribbon of the favorites
    group_show         = true,           -- how much of each group of books was read
    list_look          = "rows",         -- the lists of books and of groups: the usual "rows", "dense" (twice as many) or "roomy" (with
                                         -- the synopsis), see ui/book_row.lua. A list can have its own: see listLook
    state_look         = "tags",         -- in those lists, how a book is: the usual "tags" and bar, "signs" (only icons), "words", or
                                         -- told on its cover as in the grids ("on_cover")
    night_stripes      = false,          -- the lists of the Library in night mode: every other row on grey, with no lines
    -- The covers everywhere (Settings > Grid view, Covers and groups). (Without a default here: "cover_outline" and
    -- "rounded_corners", both on unless they are false.)
    outline_look       = "thin",         -- the outline: "thin" and grey, or "thick"
    cover_shadow       = true,           -- a light shadow at the right of a cover and under it
    corner_look        = "middle",       -- the round corners: "little", "middle" or "much"
    -- The folders (Settings > Home and Settings > Library):
    -- The Home chip (Settings > Home > The Home tab shows, see ui/home_pages.lua) shows one thing: the "folders", the next "volumes" of what is
    -- being read, some "picks" at random or the reader's "queue".
    home_folders       = "folders",
    library_folders    = "inside",       -- the Files tab of the Library: one folder "inside" the other, or an "index" beside the books
    files_tab_added    = false,          -- (that index, or Home with no folders, turned the Files tab on: see data/tabs.lua)
    -- What the status bar has: each thing can be hidden (see barShows).
    bar_show_clock      = true,
    bar_show_brightness = true,
    bar_show_wifi       = true,
    bar_show_battery    = true,
    bar_show_search     = true,
    bar_show_today      = false,         -- how long was read today
    bar_show_library    = false,         -- how many books the library has
    bar_show_memory     = false,         -- the memory that is free
    bar_show_storage    = false,         -- the space that is free
    bar_show_action     = false,         -- one of the reader's own actions ("bar_action": its id; the first one until it is chosen)
    bar_show_night      = false,         -- night mode
    -- Its clock (see data/clock.lua).
    clock_layout       = "time",         -- "time", "day_time", "time_date", "date_time", "date", "two_lines" or "custom"
    clock_hour         = "auto",         -- as KOReader is set to show the time, or one of LuminaClock.HOURS
    clock_date         = "wdm",          -- how the date is written: one of LuminaClock.DATES
    clock_pattern      = "%K, %a %e %b", -- the custom layout
    open_tap           = "koreader",     -- "koreader", "single" or "double"
    hot_park           = true,           -- leaving a book keeps it open under Lumina (see park.lua)
    -- Stable pages: "stable_pages_mode" is "off", "koreader" or "metadata" (see data/stable_pages.lua).
    -- It has no default here on purpose: with none chosen yet, Settings shows KOReader's own switch
    -- (Default settings for new books > use stable page numbers), or what the older switch below said.
    stable_pages       = false,          -- older switch (Metadata page count on / off), taken over by stable_pages_mode
    -- The plugin's two fonts (see data/fonts.lua): the path of a font file, or nil for KOReader's own font.
    font_primary       = nil,
    font_secondary     = nil,
    -- The screen while the device sleeps (see ui/sleep_screen.lua): "cover", "quote", "reading",
    -- "rotate" (one after the other) or "koreader" (KOReader's own), and what they show.
    sleep_screen       = "cover",
    sleep_battery      = true,
    sleep_percent      = true,
    sleep_time_left    = true,
    end_of_book        = true,           -- Lumina's page when a book ends (see ui/end_of_book.lua)
}

-- The settings that are one of a few words. A saved word that is not one of them (an older or a newer
-- Lumina wrote it) counts as the default.
local CHOICES = {
    update_channel  = { stable = true, beta = true },
    home_top_layout = { one = true, pair = true, lead = true, trio = true, quad = true, strip = true },
    top_look        = { fresh = true, classic = true },
    current_layout  = { cover = true, compact = true, showcase = true },
    current_buttons = { all = true, read = true, none = true },
    recent_look     = { swipe = true, covers = true },
    goal_look       = { ring = true, bar = true, number = true },
    week_look       = { bars = true, circles = true, line = true },
    calendar_look   = { squares = true, month = true, weeks = true },
    quote_look      = { marks = true, beside = true, black = true },
    clock_look      = { digital = true, analog = true },
    stats_week      = { bars = true, line = true },
    stats_month     = { month = true, minutes = true, growing = true },
    stats_year      = { bars = true, line = true, days = true },
    series_card     = { volumes = true, next = true },
    clock_place     = { left = true, center = true },
    bar_icons       = { each = true, button = true },
    nav_look        = { named = true, icons = true, names = true, pill = true },
    cover_look      = { same = true, even = true },
    progress_look   = { foot = true, seal = true },
    group_picture   = { band = true, sheets = true, mosaic = true, four = true, plain = true },
    group_foot      = { black = true, seam = true, seal = true, centered = true, lined = true, framed = true, graphite = true },
    group_paper     = { black = true, white = true },
    list_look       = { rows = true, dense = true, roomy = true },
    state_look      = { tags = true, signs = true, words = true, on_cover = true },
    outline_look    = { thin = true, thick = true },
    corner_look     = { little = true, middle = true, much = true },
    home_folders    = { folders = true, volumes = true, picks = true, queue = true },
    library_folders = { inside = true, index = true },
}

local function all()
    local t = G_reader_settings and G_reader_settings:readSetting(KEY)
    if type(t) ~= "table" then t = {} end
    return t
end

function LuminaPrefs.get(name)
    local v = all()[name]
    if v == nil then return DEFAULTS[name] end
    return v
end

-- The same for one of CHOICES: always a word that is known.
function LuminaPrefs.choice(name)
    local v = LuminaPrefs.get(name)
    return CHOICES[name][v] and v or DEFAULTS[name]
end

-- Saves one setting. nil goes back to the default.
function LuminaPrefs.set(name, value)
    if not G_reader_settings then return end
    local t = all()
    t[name] = value
    if name == "list_look" then t.list_looks = nil end      -- (chosen in Settings: for every list)
    G_reader_settings:saveSetting(KEY, t)
    revision = revision + 1
end

local function ownLooks()
    local own = LuminaPrefs.get("list_looks")
    return type(own) == "table" and own or {}
end

-- The format of one list: a tab of Home (its id) or one of the Library (see library_views.lua). The one chosen there with the
-- adjust button, or else the one of `older` (another list, that it follows), or else the one of Settings.
function LuminaPrefs.listLook(where, older)
    local own = ownLooks()
    local look = where and own[where] or older and own[older]
    return look and CHOICES.list_look[look] and look or LuminaPrefs.choice("list_look")
end

-- looks: { [where] = format }, for some lists; the others stay as they are.
function LuminaPrefs.setListLooks(looks)
    local out = {}
    for where, look in pairs(ownLooks()) do out[where] = look end
    for where, look in pairs(looks) do out[where] = look end
    LuminaPrefs.set("list_looks", out)
end

-- The grids are all drawn in the usual way, but the ones of the folders can also be a timeline (see ui/grid_timeline.lua): the
-- Folders tab of the Library and, on Home, the chip that has them. grid_looks: { [where] = "timeline" }. What another version
-- saved there (1.1.12 had more drawings, for every grid) counts as the usual one.
local TIMELINE_IN = { my_books_files = true, folders = true }

function LuminaPrefs.canHaveTimeline(where) return TIMELINE_IN[where] == true end

function LuminaPrefs.timeline(where)
    local saved = LuminaPrefs.get("grid_looks")
    return TIMELINE_IN[where] == true and type(saved) == "table" and saved[where] == "timeline"
end

function LuminaPrefs.setTimeline(where, on)
    if not TIMELINE_IN[where] then return end
    local out = {}
    for id in pairs(TIMELINE_IN) do out[id] = LuminaPrefs.timeline(id) and "timeline" or nil end
    out[where] = on and "timeline" or nil
    LuminaPrefs.set("grid_looks", next(out) and out or nil)
end

-- Tells the open screens that something changed (the Library tabs, which are
-- kept elsewhere, use it): the revision goes up, nothing is saved.
function LuminaPrefs.touch()
    revision = revision + 1
end

-- Puts the given settings back to their defaults.
function LuminaPrefs.reset(names)
    if not G_reader_settings then return end
    local t = all()
    for _i, name in ipairs(names) do t[name] = nil end
    G_reader_settings:saveSetting(KEY, t)
    revision = revision + 1
end

-- Puts every Lumina setting back to its default.
function LuminaPrefs.resetAll()
    if G_reader_settings then G_reader_settings:delSetting(KEY) end
    revision = revision + 1
end

-- Top of Home views: ordered list of { id = one of HOME_TOP_ORDER, enabled = bool }.
-- A view that is not in the saved list yet (a new one) is added at the end, turned off.
-- (There was a "recent" view, the row of recent books: it is the Recent chip of the shelf now.)
local HOME_TOP_ORDER = { "current", "goal", "quote", "week", "calendar", "clock", "finish", "year", "series", "month", "streak", "actions" }
local HOME_TOP_VALID = {}
for _i, id in ipairs(HOME_TOP_ORDER) do HOME_TOP_VALID[id] = true end

function LuminaPrefs.homeTopList()
    local t = all()
    local saved = t.home_top_items
    local out, seen = {}, {}
    if type(saved) == "table" then
        for _i, e in ipairs(saved) do
            if type(e) == "table" and HOME_TOP_VALID[e.id] and not seen[e.id] then
                seen[e.id] = true
                out[#out + 1] = { id = e.id, enabled = e.enabled == true }
            end
        end
        for _i, id in ipairs(HOME_TOP_ORDER) do
            if not seen[id] then
                seen[id] = true
                out[#out + 1] = { id = id, enabled = false }
            end
        end
    else
        local legacy = t.home_top
        local first = (legacy == "clock") and legacy or "current"
        out[#out + 1] = { id = first, enabled = true }
        for _i, id in ipairs(HOME_TOP_ORDER) do
            if id ~= first then
                out[#out + 1] = { id = id, enabled = false }
            end
        end
    end
    local any = false
    for _i, e in ipairs(out) do
        if e.enabled then any = true; break end
    end
    -- Only the old row of recent books was on: the current book takes its place.
    if not any then
        for _i, e in ipairs(out) do
            if e.id == "current" then e.enabled = true end
        end
    end
    return out
end

function LuminaPrefs.homeTopEnabled()
    local out = {}
    for _i, e in ipairs(LuminaPrefs.homeTopList()) do
        if e.enabled then out[#out + 1] = e.id end
    end
    return out
end

local function saveHomeTopList(list)
    if not G_reader_settings then return end
    local t = all()
    local saved = {}
    local first_enabled
    for _i, e in ipairs(list) do
        saved[#saved + 1] = { id = e.id, enabled = e.enabled and true or false }
        if e.enabled and not first_enabled then first_enabled = e.id end
    end
    t.home_top_items = saved
    if first_enabled then t.home_top = first_enabled end
    G_reader_settings:saveSetting(KEY, t)
    revision = revision + 1
end

function LuminaPrefs.setHomeTopEnabled(id, on)
    local list = LuminaPrefs.homeTopList()
    local enabled_count = 0
    for _i, e in ipairs(list) do
        if e.enabled then enabled_count = enabled_count + 1 end
    end
    for _i, e in ipairs(list) do
        if e.id == id then
            if not on and e.enabled and enabled_count <= 1 then
                return false, "last"
            end
            e.enabled = on and true or false
            saveHomeTopList(list)
            return true
        end
    end
    return false
end

-- How many views each Format of the top of Home shows at a time (where each goes: ui/home_slots.lua).
LuminaPrefs.TOP_EACH = { one = 1, pair = 2, lead = 3, trio = 3, quad = 4, strip = 2 }

-- The Format in use. Only the new cards have a drawing for the small and the narrow places: the classic ones go two by two.
function LuminaPrefs.topLayout()
    local layout = LuminaPrefs.choice("home_top_layout")
    if LuminaPrefs.TOP_EACH[layout] > 2 and LuminaPrefs.choice("top_look") ~= "fresh" then return "pair" end
    return layout
end

-- Chooses it. A Format needs as many views as it shows: the ones that are missing are turned on with it. Returns their list,
-- or nil when there were enough.
function LuminaPrefs.setHomeTopLayout(layout)
    LuminaPrefs.set("home_top_layout", layout)
    local on, count, added = {}, 0, {}
    for _i, id in ipairs(LuminaPrefs.homeTopEnabled()) do
        -- (the actions are not in the one of one line)
        on[id], count = true, count + ((id ~= "actions" or layout ~= "strip") and 1 or 0)
    end
    for _i, id in ipairs({ "goal", "current", "week", "calendar" }) do
        if count >= LuminaPrefs.TOP_EACH[LuminaPrefs.choice("home_top_layout")] then break end
        if not on[id] and LuminaPrefs.setHomeTopEnabled(id, true) then added[#added + 1], count = id, count + 1 end
    end
    return #added > 0 and added or nil
end

function LuminaPrefs.moveHomeTop(id, dir)
    local list = LuminaPrefs.homeTopList()
    local idx
    for i, e in ipairs(list) do
        if e.id == id then idx = i; break end
    end
    if not idx then return false end
    local target = idx + dir
    if target < 1 or target > #list then return false end
    list[idx], list[target] = list[target], list[idx]
    saveHomeTopList(list)
    return true
end

-- How the Current book card has the two books opened before it: "swipe", "covers" or nil (it has not).
function LuminaPrefs.recentLook() return LuminaPrefs.get("current_recent") and LuminaPrefs.choice("recent_look") or nil end

-- The buttons of the Current book card. With the covers of those two, the card with the cover beside the text has width only for
-- Read now.
function LuminaPrefs.currentButtons()
    local buttons = LuminaPrefs.choice("current_buttons")
    local beside = LuminaPrefs.topLayout() ~= "one" or LuminaPrefs.choice("current_layout") == "cover"
    return buttons == "all" and beside and LuminaPrefs.recentLook() == "covers" and "read" or buttons
end

-- What the Series and next book card shows: "volumes" or "next", turned on or off. One of the two is always on, so turning one
-- off turns the other on.
function LuminaPrefs.setSeriesCard(what, on)
    LuminaPrefs.set("series_card", (what == "next") == on and "next" or "volumes")
end

function LuminaPrefs.homeTopSignature()
    local parts = {}
    for _i, e in ipairs(LuminaPrefs.homeTopList()) do
        parts[#parts + 1] = e.id .. (e.enabled and "+" or "-")
    end
    parts[#parts + 1] = tostring(LuminaPrefs.get("home_top_show"))
    parts[#parts + 1] = tostring(LuminaPrefs.recentLook())
    for _i, name in ipairs({
        "home_top_layout", "top_look", "current_layout", "current_buttons",
        "goal_look", "week_look", "calendar_look", "quote_look", "clock_look", "series_card",
    }) do
        parts[#parts + 1] = LuminaPrefs.choice(name)
    end
    return table.concat(parts, "|")
end

-- What the status bar can have, in the order Settings lists it, and whether it has it.
LuminaPrefs.BAR_ITEMS = { "clock", "brightness", "wifi", "battery", "search" }
LuminaPrefs.BAR_EXTRAS = { "today", "library", "memory", "storage", "action", "night" }     -- (off until they are chosen)
function LuminaPrefs.barShows(id) return LuminaPrefs.get("bar_show_" .. id) ~= false end

-- The same for the status bar and the bottom bar.
function LuminaPrefs.barsSignature()
    local bar = {}
    for _i, list in ipairs({ LuminaPrefs.BAR_ITEMS, LuminaPrefs.BAR_EXTRAS }) do
        for _j, id in ipairs(list) do bar[#bar + 1] = LuminaPrefs.barShows(id) and "1" or "0" end
    end
    return table.concat({
        table.concat(bar), tostring(LuminaPrefs.get("bar_action")),
        tostring(LuminaPrefs.get("nav_show")), LuminaPrefs.choice("nav_look"),
        LuminaPrefs.choice("clock_place"), LuminaPrefs.choice("bar_icons"),
    }, "|")
end

-- Whether the tabs of Home are away from its shelf, in the card that the black button of the bottom bar opens (see
-- ui/tabs_card.lua). Without that button, with another look of the bar or with no bar, they stay in their row.
function LuminaPrefs.homeTabsAway()
    return LuminaPrefs.hasHomeButton() and LuminaPrefs.get("home_tabs_row") ~= true
end

function LuminaPrefs.hasHomeButton()
    return LuminaPrefs.get("nav_show") ~= false and LuminaPrefs.choice("nav_look") == "named"
end

-- Where the covers tell how far each book is: "foot", "seal", or "off".
function LuminaPrefs.progressLook()
    return LuminaPrefs.get("progress_show") == false and "off" or LuminaPrefs.choice("progress_look")
end

-- The switches of what is drawn on the covers, in the order of their page in Settings.
LuminaPrefs.COVER_LABELS = { "cover_bar", "cover_percent", "cover_pages", "cover_volume", "cover_favorite" }

local function labelsSignature()
    local on = {}
    for i, name in ipairs(LuminaPrefs.COVER_LABELS) do on[i] = LuminaPrefs.get(name) ~= false and 1 or 0 end
    return table.concat(on)
end

-- The outline and the corners of the covers: one of their CHOICES, or "off".
function LuminaPrefs.outlineLook()
    return LuminaPrefs.get("cover_outline") == false and "off" or LuminaPrefs.choice("outline_look")
end

function LuminaPrefs.cornerLook()
    return LuminaPrefs.get("rounded_corners") == false and "off" or LuminaPrefs.choice("corner_look")
end

-- A text that changes when the covers have to be drawn again.
function LuminaPrefs.coversSignature()
    return table.concat({
        LuminaPrefs.outlineLook(), LuminaPrefs.cornerLook(), tostring(LuminaPrefs.get("cover_shadow") == true),
    }, "|")
end

-- The same as homeTopSignature for the books and the groups of the shelves.
function LuminaPrefs.shelfSignature()
    local looks = {}
    for where, look in pairs(ownLooks()) do looks[#looks + 1] = tostring(where) .. "=" .. tostring(look) end
    table.sort(looks)
    return table.concat({
        LuminaPrefs.choice("cover_look"), LuminaPrefs.progressLook(), labelsSignature(), LuminaPrefs.choice("group_picture"),
        LuminaPrefs.choice("group_foot"), LuminaPrefs.choice("group_paper"),
        LuminaPrefs.choice("list_look"), LuminaPrefs.choice("state_look"), tostring(LuminaPrefs.get("group_show")),
        tostring(LuminaPrefs.get("series_case")), tostring(LuminaPrefs.timeline("folders")),
        LuminaPrefs.choice("home_folders"), tostring(LuminaPrefs.homeTabsAway()), table.concat(looks, ","),
        require("lumina.data.pins").signature(), require("lumina.data.genre_icons").signature(),
    }, "|")
end

-- Covers on a page of Home's shelves (grid view), as columns x rows. Upright and
-- sideways have their own list and their own choice: a page is far lower sideways.
-- Only the ones that look right are offered: with more columns the covers and the
-- names on the folder cards get too small, and with fewer the page is left half empty.
LuminaPrefs.HOME_GRIDS = {
    portrait  = { "3x1", "4x2", "5x2", "5x3" },
    landscape = { "5x1", "6x1", "7x1" },
}

-- The same for the grid of the Library, which has the whole page.
LuminaPrefs.LIBRARY_GRIDS = {
    portrait  = { "3x2", "4x3", "5x3", "5x4" },
    landscape = { "4x1", "6x2", "7x2", "9x3" },
}

local function gridKey(name, landscape)
    return landscape and (name .. "_landscape") or name
end

-- A grid chosen number by number (Custom, see ui/grid_picker.lua) also has the size of its covers, in %
-- of the biggest that fits: "6x3@90". The last one is kept (<key>_custom) when another choice is made.
LuminaPrefs.GRID_COLS_MIN, LuminaPrefs.GRID_ROWS_MAX, LuminaPrefs.GRID_SIZE_MIN = 2, 8, 50

function LuminaPrefs.gridId(cols, rows, size)
    return string.format("%dx%d@%d", cols, rows, size)
end

-- The columns, the rows and the size (%) of a grid, and whether it is a custom one. nil when it is not a grid.
function LuminaPrefs.gridParts(id)
    local cols, rows, size = tostring(id):match("^(%d+)x(%d+)@?(%d*)$")
    cols, rows = tonumber(cols), tonumber(rows)
    if not cols or cols < LuminaPrefs.GRID_COLS_MIN or cols > 20 or rows < 1 or rows > LuminaPrefs.GRID_ROWS_MAX then
        return nil
    end
    local custom = size ~= ""
    size = math.max(LuminaPrefs.GRID_SIZE_MIN, math.min(100, tonumber(size) or 100))
    return cols, rows, size, custom
end

local function customGrid(id)
    return type(id) == "string" and select(4, LuminaPrefs.gridParts(id)) and id or nil
end

local function saveGrid(name, landscape, id)
    local key = gridKey(name, landscape)
    if customGrid(id) then LuminaPrefs.set(key .. "_custom", id) end
    LuminaPrefs.set(key, id)
end

local function chosenGrid(name, grids, landscape)
    local chosen = LuminaPrefs.get(gridKey(name, landscape))
    if customGrid(chosen) then return chosen end
    for _i, id in ipairs(grids[landscape and "landscape" or "portrait"]) do
        if id == chosen then return id end
    end
    return nil
end

-- The choice for that way of holding the screen, e.g. "5x2" or "6x3@90" (see gridParts); nil: automatic.
function LuminaPrefs.homeGrid(landscape)
    return chosenGrid("home_grid", LuminaPrefs.HOME_GRIDS, landscape)
end

function LuminaPrefs.setHomeGrid(landscape, id)
    saveGrid("home_grid", landscape, id)
end

-- The last custom one, in use or not; nil when there was none.
function LuminaPrefs.homeCustomGrid(landscape)
    return customGrid(LuminaPrefs.get(gridKey("home_grid", landscape) .. "_custom"))
end

-- (older versions had only a number of rows, 4 to 6: the nearest there is now)
function LuminaPrefs.libraryGrid(landscape)
    local id = chosenGrid("library_grid", LuminaPrefs.LIBRARY_GRIDS, landscape)
    if not id and not landscape and tonumber(LuminaPrefs.get("library_grid_rows")) then return "5x4" end
    return id
end

function LuminaPrefs.setLibraryGrid(landscape, id)
    if not landscape then LuminaPrefs.set("library_grid_rows", nil) end
    saveGrid("library_grid", landscape, id)
end

function LuminaPrefs.libraryCustomGrid(landscape)
    return customGrid(LuminaPrefs.get(gridKey("library_grid", landscape) .. "_custom"))
end

return LuminaPrefs
