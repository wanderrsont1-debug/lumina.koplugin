-- Run from the plugin folder: luajit tests/home_look_test.lua
-- How the top of Home and the two bars look (Settings > Home > Top of Home, Settings > General): what is saved,
-- and what the screens notice of it.
package.path = "./?.lua;" .. package.path
package.preload["lumina.i18n"] = function() return setmetatable({}, { __call = function(_, s) return s end }) end
local data = {}
G_reader_settings = {
    readSetting = function(_, k) return data[k] end,
    saveSetting = function(_, k, v) data[k] = v end,
    delSetting = function(_, k) data[k] = nil end,
}
local Prefs = require("lumina.data.prefs")
local function on() return table.concat(Prefs.homeTopEnabled(), ",") end
local function saved(t) data = { lumina_settings = t } end

-- Nothing chosen: Home as it always was.
saved(nil)
assert(Prefs.get("home_top_show") == true, "the top is there")
assert(Prefs.choice("top_look") == "fresh", "the new drawings")
assert(Prefs.choice("home_top_layout") == "one" and Prefs.choice("current_layout") == "cover"
    and Prefs.choice("current_buttons") == "all", "one view at a time, the cover beside the text, three buttons")

-- A word this version does not know is not used.
assert(Prefs.choice("goal_look") == "ring" and Prefs.choice("week_look") == "bars"
    and Prefs.choice("calendar_look") == "squares" and Prefs.choice("quote_look") == "marks"
    and Prefs.choice("clock_look") == "digital", "the drawings the cards always had")
saved({ home_top_layout = "circle", current_layout = 7, current_buttons = false })
assert(Prefs.choice("home_top_layout") == "one" and Prefs.choice("current_layout") == "cover"
    and Prefs.choice("current_buttons") == "all", "unknown words count as the default")

-- A format with more than one view needs them: the ones missing are turned on with the choice, in this order, and only then.
local function turnedOn(layout) local ids = Prefs.setHomeTopLayout(layout) return ids and table.concat(ids, ",") end
for _i, layout in ipairs({ "pair", "strip" }) do
    saved(nil)
    assert(turnedOn(layout) == "goal" and on() == "current,goal", layout .. ": the goal comes with it")
    assert(turnedOn(layout) == nil and on() == "current,goal", layout .. ": and only once")
    saved({ home_top_items = { { id = "goal", enabled = true } } })
    assert(turnedOn(layout) == "current" and on() == "goal,current", layout .. ": the goal was alone: the book")
    saved({ home_top_items = { { id = "clock", enabled = true }, { id = "week", enabled = true } } })
    assert(turnedOn(layout) == nil and on() == "clock,week", layout .. ": two are on already")
end
for _i, layout in ipairs({ "lead", "trio" }) do
    saved(nil)
    assert(turnedOn(layout) == "goal,week" and on() == "current,goal,week", layout .. ": the goal and the week come with it")
    assert(turnedOn(layout) == nil, layout .. ": and only once")
    saved({ home_top_items = { { id = "week", enabled = true }, { id = "clock", enabled = true } } })
    assert(turnedOn(layout) == "goal" and on() == "week,clock,goal", layout .. ": only what is missing")
end
saved(nil)
assert(turnedOn("quad") == "goal,week,calendar" and on() == "current,goal,week,calendar", "four: three come with the book")
assert(turnedOn("quad") == nil and turnedOn("lead") == nil and #Prefs.homeTopEnabled() == 4, "and none goes away with a smaller format")
saved({ home_top_items = { { id = "quote", enabled = true }, { id = "calendar", enabled = true } } })
assert(turnedOn("quad") == "goal,current" and on() == "quote,calendar,current,goal", "four: the calendar was there")
saved(nil)
assert(turnedOn("one") == nil and on() == "current", "one at a time turns nothing on")

-- Three or four at a time have drawings only in the new look: in the classic one they are two side by side, and what was chosen
-- stays kept.
for _i, layout in ipairs({ "one", "pair", "lead", "trio", "quad", "strip" }) do
    saved({ home_top_layout = layout })
    assert(Prefs.TOP_EACH[layout], layout .. ": how many at a time")
    assert(Prefs.topLayout() == layout, layout .. " in the new look")
    Prefs.set("top_look", "classic")
    assert(Prefs.topLayout() == (Prefs.TOP_EACH[layout] > 2 and "pair" or layout), layout .. " in the classic look")
    Prefs.set("top_look", "fresh")
    assert(Prefs.topLayout() == layout, layout .. ": it is back with the new look")
end

-- Home is drawn again when any of them changes: its signature says so.
saved(nil)
local seen = { [Prefs.homeTopSignature()] = true }
for _i, c in ipairs({
    { "home_top_show", false }, { "home_top_layout", "pair" }, { "home_top_layout", "strip" },
    { "home_top_layout", "lead" }, { "home_top_layout", "trio" }, { "home_top_layout", "quad" },
    { "top_look", "classic" }, { "current_layout", "compact" }, { "current_layout", "showcase" }, { "current_buttons", "read" }, { "current_buttons", "none" },
    { "goal_look", "bar" }, { "goal_look", "number" }, { "week_look", "circles" }, { "week_look", "line" },
    { "calendar_look", "month" }, { "calendar_look", "weeks" },
    { "quote_look", "beside" }, { "quote_look", "black" }, { "clock_look", "analog" }, { "series_card", "next" }, { "current_recent", true }, { { current_recent = true, recent_look = "covers" } },
}) do
    saved(nil)
    if type(c[1]) == "table" then saved(c[1]) c[1] = "the covers of the last three" else Prefs.set(c[1], c[2]) end
    local sig = Prefs.homeTopSignature()
    assert(not seen[sig], c[1] .. " = " .. tostring(c[2]) .. " changes the signature")
    seen[sig] = true
end

-- The last three books on the card of the current book: off until it is chosen. Beside the text there is then width only for Read now.
saved(nil)
assert(Prefs.get("current_recent") == false and Prefs.currentButtons() == "all", "off, with the three buttons")
assert(Prefs.recentLook() == nil, "and neither of the two ways")
Prefs.set("current_recent", true)
assert(Prefs.recentLook() == "swipe" and Prefs.currentButtons() == "all", "one at a time: the card has all its width")
Prefs.set("recent_look", "pile") assert(Prefs.recentLook() == "swipe", "a word that is not known")
Prefs.set("recent_look", "covers")
assert(Prefs.recentLook() == "covers" and Prefs.currentButtons() == "read", "the covers in sight: one button")
for _i, layout in ipairs({ "compact", "showcase" }) do Prefs.set("current_layout", layout) assert(Prefs.currentButtons() == "all", layout .. ": it has room") end
Prefs.set("home_top_layout", "pair") assert(Prefs.currentButtons() == "read", "alone in a pair it is the cover beside the text")
Prefs.set("current_buttons", "none") assert(Prefs.currentButtons() == "none", "who wants none has none")
Prefs.set("current_buttons", "all") Prefs.set("current_recent", false) assert(Prefs.currentButtons() == "all", "and the choice is back with it off")

-- The same for the status bar and the bottom bar.
saved(nil)
assert(Prefs.get("nav_show") == true and Prefs.choice("nav_look") == "named" and Prefs.choice("clock_place") == "left"
    and Prefs.choice("bar_icons") == "each", "the bars, with nothing chosen")
seen = { [Prefs.barsSignature()] = true }
for _i, c in ipairs({
    { "nav_show", false }, { "nav_look", "icons" }, { "nav_look", "names" }, { "nav_look", "pill" }, { "clock_place", "center" }, { "bar_icons", "button" },
    { "bar_show_clock", false }, { "bar_show_brightness", false }, { "bar_show_wifi", false }, { "bar_show_battery", false }, { "bar_show_search", false },
    { "bar_show_today", true }, { "bar_show_library", true }, { "bar_show_memory", true }, { "bar_show_storage", true }, { "bar_show_action", true }, { "bar_show_night", true },
}) do
    saved(nil)
    Prefs.set(c[1], c[2])
    local sig = Prefs.barsSignature()
    assert(not seen[sig], c[1] .. " = " .. tostring(c[2]) .. " changes the signature")
    seen[sig] = true
end

-- The same for the covers of the shelves, their progress and the cards of the groups.
saved(nil)
assert(Prefs.choice("cover_look") == "same" and Prefs.showsProgress() and Prefs.get("cover_title") == false and Prefs.choice("group_picture") == "mosaic"
    and Prefs.choice("group_foot") == "black" and Prefs.choice("group_paper") == "black" and Prefs.choice("list_look") == "rows" and Prefs.get("group_show") == true,
    "the shelves, with nothing chosen")
for _i, name in ipairs(Prefs.COVER_LABELS) do assert(Prefs.get(name) == true, name .. " starts on") end
seen = { [Prefs.shelfSignature()] = true }
for _i, c in ipairs({
    { "cover_look", "even" }, { "cover_title", true }, { "home_tabs_row", true },
    { "progress_show", false }, { "cover_percent", false }, { "cover_pages", false }, { "cover_volume", false },
    { "cover_favorite", false }, { "group_picture", "band" },
    { "group_picture", "sheets" }, { "group_picture", "four" }, { "group_picture", "plain" },
    { "group_foot", "seam" }, { "group_foot", "seal" }, { "group_foot", "centered" }, { "group_foot", "lined" }, { "group_foot", "framed" }, { "group_foot", "graphite" }, { "group_paper", "white" },
    { "list_look", "dense" }, { "list_look", "roomy" }, { "group_show", false }, { "series_case", true },
    { "home_folders", "volumes" }, { "home_folders", "picks" }, { "home_folders", "queue" }, { "state_look", "signs" }, { "state_look", "words" }, { "state_look", "on_cover" },
}) do
    saved(nil)
    Prefs.set(c[1], c[2])
    local sig = Prefs.shelfSignature()
    assert(not seen[sig], c[1] .. " = " .. tostring(c[2]) .. " changes the signature")
    seen[sig] = true
end
-- The tabs of Home: in the black button of the bottom bar, unless their row is on or there is no such button.
saved(nil)
assert(Prefs.homeTabsAway(), "with nothing chosen, in the button")
for _i, c in ipairs({ { home_tabs_row = true }, { nav_look = "icons" }, { nav_look = "names" }, { nav_look = "pill" }, { nav_show = false } }) do
    saved(c)
    assert(not Prefs.homeTabsAway(), next(c) .. ": the row stays")
    assert(Prefs.hasHomeButton() == (c.home_tabs_row == true), next(c) .. ": the button")
end
saved({ nav_look = "unknown" })
assert(Prefs.homeTabsAway(), "a word that is not known is the look with the button")
-- The format of each list: the one of Settings until one is chosen for it, and Settings again for all of them.
saved(nil)
Prefs.setListLooks({ home = "dense" })
assert(Prefs.listLook("home") == "dense" and Prefs.listLook("recents") == "rows" and Prefs.listLook("my_books") == "rows", "each its own")
local own = Prefs.shelfSignature()
assert(not seen[own], "one tab changes the signature")
Prefs.setListLooks({ recents = "roomy" })
assert(Prefs.listLook("home") == "dense" and Prefs.listLook("recents") == "roomy" and Prefs.shelfSignature() ~= own, "the others stay")
Prefs.set("list_look", "rows")
assert(Prefs.listLook("home") == "rows" and Prefs.listLook("recents") == "rows", "chosen in Settings: everywhere")
saved({ list_look = "roomy", list_looks = { home = "upside down" } })
assert(Prefs.listLook("home") == "roomy" and Prefs.listLook("tbr") == "roomy" and Prefs.listLook() == "roomy", "a word that is not known")
saved({ list_looks = "broken" })
assert(Prefs.listLook("home") == "rows" and Prefs.shelfSignature(), "and something that is not a list of them")
-- The timeline: only for the folders, and off until it is chosen. What 1.1.12 saved for a grid is the usual one.
saved(nil)
assert(Prefs.canHaveTimeline("folders") and not Prefs.canHaveTimeline("home") and not Prefs.canHaveTimeline(nil) and not Prefs.timeline("folders"))
own = Prefs.shelfSignature()
Prefs.setTimeline("folders", true)
assert(Prefs.timeline("folders") and not Prefs.timeline("my_books_files") and Prefs.shelfSignature() ~= own, "it changes the signature")
for _i, chip in ipairs({ "home", "recents", "series", "authors", "collections", "favorites", "tbr", "genres" }) do
    Prefs.setTimeline(chip, true)
    assert(not Prefs.timeline(chip), chip)
end
Prefs.setTimeline("folders", false)
assert(Prefs.shelfSignature() == own and Prefs.get("grid_looks") == nil, "and nothing is left of it")
for _i, look in ipairs({ "wall", "cards", "feature", "covers", 7, true }) do
    saved({ grid_look = look, grid_looks = { folders = look, home = look } })
    assert(not Prefs.timeline("folders") and not Prefs.timeline("home") and Prefs.shelfSignature() == own, tostring(look))
end
saved({ grid_looks = "broken" })
assert(not Prefs.timeline("folders") and Prefs.shelfSignature())
Prefs.setTimeline("folders", true)
assert(Prefs.timeline("folders"), "and it can still be chosen")
-- (names under the covers, and three pictures of a group, were taken out in 1.1.29: whoever had them gets the usual ones)
saved(nil)
local usual = Prefs.shelfSignature()
for _i, look in ipairs({ "box", "frame", "spines" }) do
    saved({ cover_name_show = true, cover_name = "title", group_picture = look })
    assert(Prefs.choice("group_picture") == "mosaic" and Prefs.shelfSignature() == usual, look)
end
saved({ progress_show = false })
assert(not Prefs.showsProgress())
-- (the shelf of spines was taken out: whoever had it chosen gets the covers)
saved({ cover_look = "spines" })
assert(Prefs.choice("cover_look") == "same", "no spines on the shelf any more")
saved({ cover_look = "real", group_picture = "pile", group_foot = "apart", group_paper = "grey" })
assert(Prefs.choice("cover_look") == "same" and Prefs.choice("group_picture") == "mosaic" and Prefs.choice("group_foot") == "black" and Prefs.choice("group_paper") == "black",
    "unknown words count as the default")

-- The outline, the corners and the shadow; the two switches count first.
saved(nil)
assert(Prefs.outlineLook() == "thin" and Prefs.cornerLook() == "middle" and Prefs.get("cover_shadow") == true
    and Prefs.get("night_stripes") == false and Prefs.choice("state_look") == "tags", "the covers and the lists, with nothing chosen")
seen = { [Prefs.coversSignature()] = true }
for _i, c in ipairs({ { "outline_look", "thick" }, { "corner_look", "little" }, { "corner_look", "much" }, { "cover_shadow", false },
    { "cover_outline", false }, { "rounded_corners", false } }) do
    saved(nil)
    Prefs.set(c[1], c[2])
    local sig = Prefs.coversSignature()
    assert(not seen[sig], c[1] .. " = " .. tostring(c[2]) .. " changes the signature")
    seen[sig] = true
end
saved({ cover_outline = false, outline_look = "thick", rounded_corners = false, corner_look = "much" })
assert(Prefs.outlineLook() == "off" and Prefs.cornerLook() == "off", "off, whatever was chosen")

-- Every choice of Settings has its drawing and is one that is known.
local source = assert(io.open("lumina/ui/settings.lua")):read("*a")
local drawings = assert(io.open("lumina/ui/home_thumb.lua")):read("*a")
local thumbs = assert(io.open("lumina/ui/case_card.lua")):read("*a")
local foot_source = assert(io.open("lumina/ui/group_foot.lua")):read("*a")
local feet = foot_source:match("local FEET = (%b{})")
for setting, block in source:match("local LOOKS = (%b{})"):gmatch("([%w_]+) = (%b{})") do
    local n = 0
    for id in block:gmatch('{ "([%w_]+)", _%(') do
        if id == "off" then   -- (a switch of its own keeps it, see SWITCHES there)
            assert(source:match("local SWITCHES = (%b{})"):find(setting .. ' = "', 1, true), setting .. " can be turned off")
            assert(drawings:find("DRAWINGS.no_" .. setting .. " = {", 1, true) or drawings:find('bar("no_' .. setting .. '"', 1, true), "no drawing for " .. setting .. " turned off")
            goto continue
        end
        n = n + 1
        saved({ [setting] = id })
        assert(Prefs.choice(setting) == id, setting .. ": " .. id .. " is not known")
        assert(drawings:find("\n    " .. id .. "%s+= {") or drawings:find('repeated("' .. id .. '"', 1, true)
            or drawings:find("DRAWINGS%." .. id .. "%s+= {") or drawings:find("[{ ]" .. id .. " = 0%.%d+")
            or setting == "group_foot" and feet:find("\n    " .. id .. "%s+= {")
            or drawings:find('bar("' .. id .. '"', 1, true) or setting == "group_picture" and (thumbs:match("local PLACES = (%b{})"):find("[{%s]" .. id .. " = ") or thumbs:find('self.look == "' .. id .. '"', 1, true)),
            "no drawing for " .. id)
        ::continue::
    end
    local count = { top_look = 2, recent_look = 2, clock_look = 2, nav_look = 4, group_picture = 5, group_foot = 7, home_folders = 4, home_top_layout = 6 }
    assert(n == (count[setting] or 3), setting .. " has all its choices")
end

-- The choices made in the row itself: all of them known, each setting in one row only and with no page of its own.
do
    local picks, n = source:match("local PICKS = (%b{})"), 0
    for setting, block in picks:gmatch("\n    ([%w_]+) = (%b{})") do
        n = n + 1
        local options = 0
        for id in block:gmatch('{ "([%w_]+)", _%(') do
            options = options + 1
            if id == "off" then
                assert(source:match("local SWITCHES = (%b{})"):find(setting .. ' = "', 1, true), setting .. " can be turned off")
            else
                saved({ [setting] = id })
                assert(Prefs.choice(setting) == id, setting .. ": " .. id .. " is not known")
            end
        end
        assert(options >= 2 and options <= 4, setting .. ": a row has room for a few choices")
        local _, rows = source:gsub('pickRow%("' .. setting .. '"', "")
        assert(rows == 1 and not source:find('lookRow("' .. setting .. '"', 1, true), setting .. " is in one row")
        assert(not source:match("local LOOKS = (%b{})"):find("\n    " .. setting .. " = {", 1, true), setting .. " has no page")
    end
    assert(n == 12, n .. " of them")
    for name in source:gmatch('pickRow%("([%w_]+)"') do assert(picks:find("\n    " .. name .. " = {", 1, true), "no choices for " .. name) end
    for _i, name in ipairs(Prefs.COVER_LABELS) do assert(source:match("local COVER_LABELS = (%b{})"):find(name .. " = {", 1, true), name) end
end

-- Settings: the main screen fits on one page (8 rows), and every row opens a page that is there, once.
local root = assert(source:match('if page_id == "root" then(.-)\n    end\n'), "the main screen")
local rows = 0
for line in root:gmatch("\n            place(%b())") do
    local target = line:match(', "([%w_]+)", _%(')
    rows = rows + 1
    assert(source:find('page_id == "' .. tostring(target) .. '"', 1, true), "no page for " .. line)
end
assert(rows == 8, "8 rows, and not " .. rows)
for target in source:gmatch('target = "([%w_]+)"') do
    assert(source:find('page_id == "' .. target .. '"', 1, true) or source:find("\n    " .. target .. " = {", 1, true), "no page for " .. target)
end
local opened = {}
for name in source:gmatch('lookRow%("([%w_]+)"') do
    assert(source:match("local LOOKS = (%b{})"):find("\n    " .. name .. " = {", 1, true), "no choices for " .. name)
    assert(not opened[name], name .. " is in two places")
    opened[name] = true
end

-- A page is opened from one row only: the covers per page were in the page of each screen and in Grid view too.
local rows_to = {}
for target in source:gmatch('target = "([%w_]+)"') do rows_to[#rows_to + 1] = target end
for id in source:gmatch('perPageRow%("([%w_]+)"') do rows_to[#rows_to + 1] = id end
local from = {}
for _, target in ipairs(rows_to) do
    assert(not from[target], target .. " is opened from two places")
    from[target] = true
end
assert(from.home_grid and from.library_grid and from.shelf_boards, "the covers per page of each screen, and the shelf boards")

-- The shelf boards are one page, with a switch for each tab of Home that is on, and the row says how many have them.
do
    local boards = { recents = true, series = false, authors = true, genres = true }
    local Chips = {
        list = function() return { { id = "recents", label = "Recent", enabled = true }, { id = "series", label = "Series", enabled = true },
            { id = "authors", label = "Authors", enabled = true }, { id = "genres", label = "Genres", enabled = false } } end,
        shelvesOn = function(id) return boards[id] end,
        setShelves = function(id, on) boards[id] = on end,
    }
    local code = assert(source:match("\nlocal (function shelfBoards%(%).-\nend)\n"), "the page of the shelf boards")
    local make = assert(loadstring("local LuminaChips, _ = ...\nlocal " .. code .. "\nreturn shelfBoards"))(Chips, function(t) return t end)
    local items, value = make()
    assert(#items == 4 and items[1].kind == "note" and value == "2 of 3", "a note and the three tabs that are on: " .. #items .. ", " .. value)
    assert(items[3].text == "Series" and items[3].get() == false)
    items[3].set(true)
    assert(boards.series and boards.recents and select(2, make()) == "3 of 3", "each switch is the one of its tab")
end

-- "Where the tabs are" says what the screen shows: with no black button the tabs are always in their row, and it cannot be touched.
do
    local black, away, set = false, true, nil
    local Prefs_ = { hasHomeButton = function() return black end, homeTabsAway = function() return black and away end, set = function(name, on) set = { name, on } end }
    local code = assert(source:match("\nlocal (function tabsRow%(%).-\nend)\n"), "the row of the tabs")
    local row = assert(loadstring("local LuminaPrefs, _ = ...\nlocal " .. code .. "\nreturn tabsRow"))(Prefs_, function(t) return t end)
    assert(row().disabled and row().get() == "row" and row().why, "in their row, grey, and why")
    black = true
    assert(not row().disabled and not row().why and row().get() == "button", "with the black button it is the choice that was made")
    away = false
    assert(row().get() == "row")
    row().set("row") assert(set[1] == "home_tabs_row" and set[2] == true)
    row().set("button") assert(set[2] == false)
end

-- The titles on the covers: only in the tabs that show the books one by one, and never inside a group.
do
    local shelf = assert(io.open("lumina/ui/library_shelf.lua")):read("*a")
    local code = assert(shelf:match("\n(function LibraryShelf:showsTitles%(%).-\nend)\n"))
    local LibraryShelf = {}
    assert(loadstring("local LibraryShelf, LuminaPrefs = ...\n" .. code))(LibraryShelf, Prefs)
    local function shows(tab, drill) return LibraryShelf.showsTitles({ tab = tab, drill = drill }) end
    saved({})
    assert(not shows("recents"), "off until it is turned on")
    saved({ cover_title = true })
    for _i, tab in ipairs({ "recents", "home", "favorites", "tbr", "collection:Summer" }) do
        assert(shows(tab) == true, tab)
        assert(not shows(tab, { name = "King" }), tab .. ", inside a group")
    end
    for _i, tab in ipairs({ "folders", "series", "authors", "collections", "genres" }) do assert(not shows(tab), tab) end
end

-- The index of the Library turns the Files tab on, and going back turns it off only when that is how it came on.
do
    package.loaded["lumina.i18n"] = package.loaded["lumina.i18n"] or function(t) return t end
    local Tabs = require("lumina.data.tabs")
    saved({})
    Tabs.setEnabled("files", false)
    assert(Tabs.setFolders("index") and Tabs.isEnabled("files"), "turned on")
    assert(not Tabs.setFolders("index"), "it was on already")
    Tabs.setFolders("inside")
    assert(not Tabs.isEnabled("files") and Prefs.choice("library_folders") == "inside", "as it was")
    Tabs.setEnabled("files", true)
    assert(not Tabs.setFolders("index"))
    Tabs.setFolders("inside")
    assert(Tabs.isEnabled("files"), "it was on before the index: it stays")

    -- The same when the folders leave the Home tab.
    saved({})
    assert(Prefs.choice("home_folders") == "folders", "the folders, until something is chosen")
    Tabs.setEnabled("files", false)
    assert(Tabs.setHome("picks") and Tabs.isEnabled("files") and Prefs.choice("home_folders") == "picks", "the folders are in the Library then")
    Tabs.setFolders("index")
    Tabs.setFolders("inside")
    assert(Tabs.isEnabled("files"), "Home still has no folders")
    Tabs.setEnabled("files", false)
    assert(not Tabs.setHome("queue") and not Tabs.isEnabled("files"), "the reader turned it off: from one page of books to another it stays so")
    Tabs.setEnabled("files", true)
    Tabs.setFolders("index")
    Tabs.setHome("folders")
    assert(Tabs.isEnabled("files"), "the index needs it")
    Tabs.setFolders("inside")
    assert(not Tabs.isEnabled("files"), "nothing needs it any more")
end
print("ok")
