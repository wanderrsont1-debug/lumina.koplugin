-- lumina/data/migrate.lua — Lumina
-- Lumina grew out of KiKome, which grew out of Kobold. What those saved is
-- copied to Lumina's own names, so nothing has to be set up again. The old
-- settings are never changed or deleted: going back to KiKome finds them as
-- they were. Builds no widgets.
--
--   Migrate.settings()   KOReader's settings file; does its work once
--   Migrate.home()       the Home tab had something over the folders, and now it has one thing at a time (data/prefs.lua); once
--   Migrate.grid()       1.1.12 had other drawings for every grid ("wall", "feature", "cards"): a tab that kept one of them goes
--                        back to the usual one. Only the timeline of the folders stays
--   Migrate.top()        up to 1.1.15 the top of Home had a "Read next" card (next) beside the one of the series: now they are one
--   Migrate.look()       up to 1.1.20 the covers had no shadow and the bottom bar a line under its icon. Who had one of those saved
--                        gets the new look, once: they are still in Settings. (The progress under the covers, the usual one then and a
--                        choice up to 1.1.22, is not there any more: LuminaPrefs.choice takes it for the one on the cover)
--   Migrate.clock()      up to 1.1.23 the date of the status bar had an order and a year apart, and a layout for the one in numbers.
--                        What was on the bar stays there
--   Migrate.groups()     up to 1.1.24 the case of a series (case_look) and the picture of every other group (group_look, which had been
--                        mosaic_look and card_look) were two choices: now there is one for all of them (group_picture); once
--   Migrate.covers()     up to 1.1.38 the covers could have a bar of how far a book is, or that in a round seal instead of the labels.
--                        Who had the seal gets the percentage in its corner, also when it had been turned off: it was not used then
--   Migrate.book(ds)     the settings kept with one book (its sidecar); once per book
--   Migrate.read(ds, key)   one of those, without writing anything to the book

local Migrate = {}

local DONE = "lumina_migrated"

-- Texts the user wrote (the name of an action, of a chip...) are kept as they are.
local USER_TEXT = { name = true, title = true, text = true, label = true }

-- "kobold_tab" -> "lumina_tab", "kobold:moon" -> "lumina:moon", "kobold" -> "lumina".
-- A custom action that runs KiKome itself has it under the name of its folder.
local function rename(s)
    if s == "KiKomeScrubber" then return "lumina" end
    for _i, old in ipairs({ "kobold", "kikome" }) do
        if s == old then return "lumina" end
        local rest = s:match("^" .. old .. "([_:].*)$")
        if rest then return "lumina" .. rest end
    end
    return s
end

-- A copy that shares no table with the original, with the old names inside it renamed.
local function copy(v)
    if type(v) == "string" then return rename(v) end
    if type(v) ~= "table" then return v end
    local out = {}
    for k, item in pairs(v) do
        out[k] = (USER_TEXT[k] and type(item) == "string") and item or copy(item)
    end
    return out
end

function Migrate.settings()
    local settings = G_reader_settings
    if not (settings and type(settings.data) == "table") or settings:readSetting(DONE) then return end
    local found = {}
    for key, value in pairs(settings.data) do
        if type(key) == "string" and (key:match("^kobold_") or key:match("^kikome_")) then found[key] = value end
    end
    for key, value in pairs(found) do
        local new = rename(key)
        if new ~= key and settings:readSetting(new) == nil then settings:saveSetting(new, copy(value)) end
    end
    -- KOReader has one "Start with" for everybody: it opened KiKome, now it opens Lumina.
    if settings:readSetting("start_with") == "kobold_home" then
        settings:saveSetting("start_with", "lumina_home")
    end
    settings:saveSetting(DONE, true)
    settings:flush()
end

local HOME_DONE = "lumina_home_pages"
local HOME_PAGES = { continue = "volumes", series = "volumes", quick = "picks", queue = "queue" }

function Migrate.home()
    local settings = G_reader_settings
    if not settings or settings:readSetting(HOME_DONE) then return end
    settings:saveSetting(HOME_DONE, true)
    local saved = settings:readSetting("lumina_settings")
    if type(saved) ~= "table" then return end
    local page = HOME_PAGES[saved.home_folders]
    saved.home_folders, saved.home_loose = nil, nil
    settings:saveSetting("lumina_settings", saved)
    if page then require("lumina.data.tabs").setHome(page) end
end

-- (LuminaPrefs.timeline already takes anything else for the usual grid: this only leaves nothing behind)
function Migrate.grid()
    local settings = G_reader_settings
    local saved = settings and settings:readSetting("lumina_settings")
    if type(saved) ~= "table" or saved.grid_look == nil and saved.grid_looks == nil then return end
    local Prefs = require("lumina.data.prefs")
    local looks, keep, gone = saved.grid_looks, {}, saved.grid_look ~= nil or type(saved.grid_looks) ~= "table"
    for where, look in pairs(type(looks) == "table" and looks or {}) do
        if Prefs.canHaveTimeline(where) and look == "timeline" then keep[where] = look else gone = true end
    end
    if not gone then return end
    saved.grid_look, saved.grid_looks = nil, next(keep) and keep or nil
    settings:saveSetting("lumina_settings", saved)
end

-- The one card is on when one of the two was, and goes where that one was. Who had only "Read next" goes on seeing the next
-- volume; the others, the volumes of the series.
function Migrate.top()
    local settings = G_reader_settings
    local saved = settings and settings:readSetting("lumina_settings")
    local list = type(saved) == "table" and saved.home_top_items
    if type(list) ~= "table" then return end
    local found = {}
    for i, e in ipairs(list) do
        if type(e) == "table" and (e.id == "next" or e.id == "series") then found[e.id] = found[e.id] or { at = i, on = e.enabled == true } end
    end
    local old, series = found.next, found.series
    if not old then return end
    local at = series and (series.on and not old.on or series.on == old.on and series.at < old.at) and series.at or old.at
    local on = old.on or series ~= nil and series.on
    if old.on and not (series and series.on) and saved.series_card == nil then saved.series_card = "next" end
    local out = {}
    for i, e in ipairs(list) do
        if i == at then
            out[#out + 1] = { id = "series", enabled = on }
        elseif not (type(e) == "table" and (e.id == "next" or e.id == "series")) then
            out[#out + 1] = e
        end
    end
    saved.home_top_items = out
    if saved.home_top == "next" then saved.home_top = "series" end
    settings:saveSetting("lumina_settings", saved)
end

local LOOK_DONE = "lumina_look_1121"
local OLD_LOOK = { nav_look = "icons", cover_shadow = false }

function Migrate.look()
    local settings = G_reader_settings
    if not settings or settings:readSetting(LOOK_DONE) then return end
    settings:saveSetting(LOOK_DONE, true)
    local saved = settings:readSetting("lumina_settings")
    if type(saved) ~= "table" then return end
    for name, old in pairs(OLD_LOOK) do
        if saved[name] == old then saved[name] = nil end
    end
    settings:saveSetting("lumina_settings", saved)
end

-- With no way of writing the date that is just the same, the pattern it had becomes the custom one (unless there is one already).
function Migrate.clock()
    local settings = G_reader_settings
    local saved = settings and settings:readSetting("lumina_settings")
    if type(saved) ~= "table" then return end
    local layout, year, month_first = saved.clock_layout, saved.clock_year == true, saved.clock_date_order == "md"
    local numbers = layout == "time_numeric"
    if saved.clock_year == nil and saved.clock_date_order == nil and not numbers then return end
    saved.clock_year, saved.clock_date_order = nil, nil
    local custom
    if numbers then
        saved.clock_layout = "time_date"
        saved.clock_date = month_first and "mdn" or year and "n3" or "n1"
        if month_first and not year then custom = "%K · %m/%d" end
    elseif month_first or year then
        saved.clock_date = month_first and (year and "mdn" or "md") or "dmy"
        local date = "%a " .. (month_first and (year and "%b %e, %Y" or "%b %e") or "%e %b %Y")
        custom = ({ time_date = "%K, " .. date, date = date, two_lines = "%K%n" .. date })[layout]
    end
    if custom and saved.clock_pattern == nil then saved.clock_layout, saved.clock_pattern = "custom", custom end
    settings:saveSetting("lumina_settings", saved)
end

local GROUPS_DONE = "lumina_groups_1125"
-- (the old ones that are gone go to the closest one; "auto", which was not the same everywhere, to the usual one)
local PICTURES = { sheets = "sheets", mosaic = "mosaic", four = "four", plain = "plain", first = "plain", pile = "band", box = "mosaic", fan = "mosaic" }

-- Who had the series in a case saw that drawing among the books: it is the one that goes on, when it is still there.
function Migrate.groups()
    local settings = G_reader_settings
    if not settings or settings:readSetting(GROUPS_DONE) then return end
    settings:saveSetting(GROUPS_DONE, true)
    local saved = settings:readSetting("lumina_settings")
    if type(saved) ~= "table" then return end
    if saved.series_case == true then
        saved.group_picture = saved.case_look == "band" and "band" or "mosaic"
    elseif saved.group_look ~= nil then
        saved.group_picture = PICTURES[saved.group_look]
    else      -- (of the two that were before it, the one of the Library counted first, when it had been changed)
        saved.group_picture = saved.mosaic_look ~= "mosaic" and PICTURES[saved.mosaic_look] or PICTURES[saved.card_look]
    end
    saved.case_look, saved.group_look, saved.mosaic_look, saved.card_look = nil, nil, nil, nil
    settings:saveSetting("lumina_settings", saved)
end

function Migrate.covers()
    local settings = G_reader_settings
    local saved = settings and settings:readSetting("lumina_settings")
    if type(saved) ~= "table" or saved.progress_look == nil and saved.cover_bar == nil then return end
    if saved.progress_look == "seal" then saved.cover_percent = nil end
    saved.progress_look, saved.cover_bar = nil, nil
    settings:saveSetting("lumina_settings", saved)
end

local BOOK_KEYS = {
    "chapter_left", "stable", "stable_count", "global_prev", "pages_mode", "pages_off",
    "pages_target", "pages_size", "pages_chars", "pages_orig", "pages_pub",
}

-- The mark is only put on a book that had something to copy. It also keeps a
-- setting deleted later from coming back.
function Migrate.book(ds)
    if not ds or ds:readSetting(DONE) then return end
    local found = false
    for _i, key in ipairs(BOOK_KEYS) do
        local old = ds:readSetting("kikome_" .. key)
        if old ~= nil then
            found = true
            if ds:readSetting("lumina_" .. key) == nil then ds:saveSetting("lumina_" .. key, copy(old)) end
        end
    end
    if found then ds:saveSetting(DONE, true) end
end

function Migrate.read(ds, key)
    local value = ds:readSetting("lumina_" .. key)
    if value == nil and not ds:readSetting(DONE) then value = ds:readSetting("kikome_" .. key) end
    return value
end

return Migrate
