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

-- Books per page on lists with covers (Books, Series, a group's books).
LuminaPrefs.COVER_ROWS_MIN = 3
LuminaPrefs.COVER_ROWS_MAX = 8

local DEFAULT_ACTION = "stats_calendar_view"  -- a KOReader action id

local DEFAULTS = {
    cover_rows = 5,
    -- Goals in the statistics (see ui/general_stats.lua): minutes to read a day, books to finish in a year.
    goal_daily_min     = 30,
    goal_year_books    = 12,
    -- Home reading stats. Each line is a preset stat or custom text, with its
    -- own tap action. Line 2 shows only when Continue Reading wraps.
    stats_line1_kind   = "stat",         -- "stat" or "text"
    stats_line1        = "total_hours",  -- stat id, see LuminaStats.LINES
    stats_line1_text   = "",
    stats_line1_action = DEFAULT_ACTION,
    stats_line2_kind   = "stat",
    stats_line2        = "week_hours",
    stats_line2_text   = "",
    stats_line2_action = DEFAULT_ACTION,
    stats_label        = nil,            -- nil = "Reading Stats"
    battery            = "fill",         -- "fill" or "percent"
    -- The top of Home (Settings > Home > Top of Home): "recent" is the row of recent
    -- books, "current" one card with the book being read (see ui/home_current.lua),
    -- "clock" the time with a line from a book that mentions it (see ui/home_clock.lua),
    -- "goal" the daily goal with the last 7 days and the streak (see ui/home_goal.lua; off by default).
    home_top           = "recent",
    -- Status bar clock (see data/clock.lua). The 12 / 24-hour choice is not
    -- here: the clock follows KOReader's own setting.
    clock_layout       = "time",         -- "time", "day_time", "time_date", "time_numeric", "date", "two_lines" or "custom"
    clock_date_order   = "dm",           -- "dm" (5 Nov) or "md" (Nov 5)
    clock_year         = false,          -- add the year to the date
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
}

-- The settings behind the reading stats popup, for its reset button.
LuminaPrefs.STATS_KEYS = {
    "stats_line1_kind", "stats_line1", "stats_line1_text", "stats_line1_action",
    "stats_line2_kind", "stats_line2", "stats_line2_text", "stats_line2_action",
    "stats_label",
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

-- Saves one setting. nil goes back to the default.
function LuminaPrefs.set(name, value)
    if not G_reader_settings then return end
    local t = all()
    t[name] = value
    G_reader_settings:saveSetting(KEY, t)
    revision = revision + 1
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

-- Top of Home views: ordered list of { id = "recent"|"current"|"clock"|"goal", enabled = bool }.
-- A view that is not in the saved list yet (a new one) is added at the end, turned off.
local HOME_TOP_ORDER = { "recent", "current", "clock", "goal" }
local HOME_TOP_VALID = { recent = true, current = true, clock = true, goal = true }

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
        local first = (legacy == "current" or legacy == "clock") and legacy or "recent"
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
    if not any and out[1] then out[1].enabled = true end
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

function LuminaPrefs.homeTopSignature()
    local parts = {}
    for _i, e in ipairs(LuminaPrefs.homeTopList()) do
        parts[#parts + 1] = e.id .. (e.enabled and "+" or "-")
    end
    return table.concat(parts, "|")
end

-- Books per page on cover lists, kept inside the allowed range.
function LuminaPrefs.coverRows()
    local n = tonumber(LuminaPrefs.get("cover_rows")) or DEFAULTS.cover_rows
    return math.max(LuminaPrefs.COVER_ROWS_MIN, math.min(LuminaPrefs.COVER_ROWS_MAX, math.floor(n)))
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

local function chosenGrid(name, grids, landscape)
    local chosen = LuminaPrefs.get(gridKey(name, landscape))
    for _i, id in ipairs(grids[landscape and "landscape" or "portrait"]) do
        if id == chosen then return id end
    end
    return nil
end

-- The choice for that way of holding the screen, e.g. "5x2"; nil: automatic.
function LuminaPrefs.homeGrid(landscape)
    return chosenGrid("home_grid", LuminaPrefs.HOME_GRIDS, landscape)
end

function LuminaPrefs.setHomeGrid(landscape, id)
    LuminaPrefs.set(gridKey("home_grid", landscape), id)
end

-- (older versions had only a number of rows, 4 to 6: the nearest there is now)
function LuminaPrefs.libraryGrid(landscape)
    local id = chosenGrid("library_grid", LuminaPrefs.LIBRARY_GRIDS, landscape)
    if not id and not landscape and tonumber(LuminaPrefs.get("library_grid_rows")) then return "5x4" end
    return id
end

function LuminaPrefs.setLibraryGrid(landscape, id)
    if not landscape then LuminaPrefs.set("library_grid_rows", nil) end
    LuminaPrefs.set(gridKey("library_grid", landscape), id)
end

return LuminaPrefs
