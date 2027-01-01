-- lumina/ui/settings.lua — Lumina
-- Lumina Settings: a full-screen window in the style of the Kindle settings
-- screen. Shared status bar on top, then a header (back arrow inside a
-- submenu, title, close button), a thin divider and rows of
-- icon / text / value-or-chevron. No frame, border, radius or shadow.
--
-- Structure follows scrubber_settings.lua:
--   getPageDefinition(page_id) -> { title = ..., items = {...} }
--   pushView(page_id) / popView() with a history; a pop without history closes.
--
-- Item format (the only one this file uses):
--   { section = "General" }                        a small gray heading
--   { kind = "note", text = "...", lines = 2 }     a short gray explanation (2 lines unless `lines` says more), not tappable
--   {
--     text     = "Battery",                       row label
--     icon     = "grid.svg",                      string, or a list of names to try in order
--     kind     = "submenu" | "toggle" | "action" | "radio",
--     value    = "5",                             text on the right (optional)
--     bold     = true,                            bold label (optional)
--     disabled = true,                            gray, not tappable (optional)
--     desc     = "...",                           what the row does (kept for the code; nothing shows it:
--                                                  what needs saying goes in a note row under it)
--     -- submenu: target = page_id               tap pushes that page
--     -- toggle:  setting = "transition",        tap flips the pref (true / nil);
--     --          default = false                drawn with the same on / off glyph as scrubber_settings
--     -- action:  callback = function() end      tap runs it
--     separator = true,                           a thin light gray line under the row (optional)
--     on_hold  = function() end,                  runs when the row is held (optional; the rows of KOReader's menus)
--     added    = true,                            a small tick after the name: already added (Add a chip)
--     -- radio:   checked = bool,                a choice inside a choice page: draws a check,
--     --          on_pick = function() end       tap runs on_pick and goes back one level
--     --          sub = a second line, small   thumb = function(w, h): a drawing before the name
--     --          stay = true                    ...unless `stay`: it stays on the page (KOReader's menus)
--   }
-- Pages: "root" (the main screen) has one row for each place, and each place is one page:
--   "home"      its top ("home_top"), its tabs ("shelves"), what its tab shows, the boards under the covers of each tab
--               ("shelf_boards"), covers per page ("home_grid")
--   "library"   its tabs ("library_tabs", "library_tab:collections"), its folders, covers per page ("library_grid")
--   "grid"      what is only for the grids of covers, the same on Home and in the Library
--   "lists"     what is only for the lists
--   "covers"    what both have: how every cover looks, and what stands for a group of books
--   "reading"   from opening a book to its end ("stable_pages")
--   "bars"      the fonts ("fonts", "font_primary", "font_secondary"), the bottom bar and the status bar
--               ("bar_show" and "bar_action", "clock_layout" and in it "look:clock_place", "clock_hour", "clock_date" and "clock_pattern", "battery")
--   "sleep_screen"
--   "actions"   your own actions ("actions_list", "action:<id>", and which ones, in what order, the card at the top of
--               Home shows, "actions_top") and the Action center, off by default ("center_items": what it shows
--               and in what order; "center_action:<id>": shown on Home, shown in documents)
--   "koreader_menus"
--   "system"    updates ("update_channel"), the covers that are missing, restart, exit, reset and about
-- "cover_labels" (in Grid view) are the switches of what is drawn on the covers of the grids.
-- "look:<setting>" is one choice of how the top of Home or one of the two bars looks (see LOOKS).
-- "koreader_menus" lists the tabs of KOReader's menu and "kor:..." are their pages, drawn
-- from KOReader's own rows (ui/koreader_pages.lua), so all its settings are here too.

local Blitbuffer      = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device          = require("device")
local Event           = require("ui/event")
local Font            = require("ui/font")
local FrameContainer  = require("ui/widget/container/framecontainer")
local Geom            = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan  = require("ui/widget/horizontalspan")
local Toast           = require("lumina.ui.toast")
local InputContainer  = require("ui/widget/container/inputcontainer")
local LeftContainer   = require("ui/widget/container/leftcontainer")
local LineWidget      = require("ui/widget/linewidget")
local OverlapGroup    = require("ui/widget/overlapgroup")
local GridPicker      = require("lumina.ui.grid_picker")
local RightContainer  = require("ui/widget/container/rightcontainer")
local TextBoxWidget   = require("ui/widget/textboxwidget")
local TextWidget      = require("ui/widget/textwidget")
local UIManager       = require("ui/uimanager")
local VerticalGroup   = require("ui/widget/verticalgroup")
local _               = require("lumina.i18n")
local LuminaChips     = require("lumina.data.chips")
local CenterItems     = require("lumina.data.center_items")
local LuminaClock     = require("lumina.data.clock")
local CustomActions   = require("lumina.data.custom_actions")
local LuminaCovers    = require("lumina.data.covers")
local LuminaFonts     = require("lumina.data.fonts")
local LuminaLibrary   = require("lumina.data.library")
local LuminaMeta      = require("lumina.meta")
local LuminaPrefs     = require("lumina.data.prefs")
local LuminaTabs      = require("lumina.data.tabs")
local LuminaEditors   = require("lumina.ui.editors")
local LuminaMetrics   = require("lumina.ui.metrics")
local LuminaTaps      = require("lumina.ui.taps")
local LuminaWidgets   = require("lumina.ui.widgets")

local Screen = Device.screen

local BATTERY_LABELS = { fill = _("Fill"), percent = _("Percentage") }
local HOME_TOP_LABELS = {
    current = _("Current book"), goal = _("Daily goal"), quote = _("Highlight of the day"),
    week = _("Your week"), calendar = _("Reading calendar"), clock = _("Clock"),
    finish = _("End of the book"), year = _("Books of the year"),
    series = _("Series and next book"), month = _("This month"), streak = _("Streak and records"),
    actions = _("Actions"),
}
local HOME_TOP_ICONS = {
    current = "book-open-text", goal = "target", quote = "quote", week = "stats", calendar = "calendar-days", clock = "clock",
    finish = "flag", year = "trophy", series = "library-big", month = "chart-line", streak = "flame",
    actions = "zap",
}
-- The choices of how the top of Home and the two bars look: { setting, what it is called, its explanation, { id, name, under it,
-- a shorter name for the row that opens the page } }
-- (card: their drawings are a card, not a whole Home)
local LOOKS = {
    home_top_layout = {
        title = _("Format"), icon = "adjust.svg",
        desc = _("How many views are shown at a time, and how they share the top."),
        { "one", _("One view at a time"), _("Swipe it or tap its arrows to see the others") },
        { "pair", _("Two views side by side"), _("The views you turned on, two by two") },
        { "lead", _("One large and two small"), _("The first one large, and the next two beside it"), _("1 large, 2 small") },
        { "trio", _("Three in a row"), _("Three at once, narrow and as tall as the top") },
        { "quad", _("Four small ones"), _("Four at once, all the same size") },
        { "strip", _("In one line"), _("The first two views, short; more room for the shelves") },
    },
    top_look = {
        title = _("Card design"), icon = "palette.svg", card = true,
        desc = _("How the cards of the views are drawn."),
        { "fresh", _("New"), _("What matters large, the details around it") },
        { "classic", _("Classic"), _("As they were before, with a choice of drawing for each card") },
    },
    current_layout = {
        title = _("Current book"), icon = "book-open-text.svg",
        desc = _("The size of its card and what it shows."),
        { "cover", _("Cover beside the text"), _("Title, page, time left and buttons") },
        { "compact", _("Compact"), _("Title, percentage and one button to read") },
        { "showcase", _("Showcase"), _("A big cover in the middle, with the screen upright") },
    },
    current_buttons = {
        title = _("Buttons"), icon = "square.svg", card = true,
        desc = _("The buttons on the card of the current book."),
        { "all", _("Three buttons"), _("Read now, annotations and edit") },
        { "read", _("Only Read now"), _("Hold the card for the annotations and to edit") },
        { "none", _("No buttons"), _("Tap the card to read; hold it for the rest") },
    },
    recent_look = {
        title = _("How to show them"), icon = "gallery-horizontal-end.svg", card = true,
        desc = _("How the card of the current book shows the last three."),
        { "swipe", _("Swipe"), _("One at a time: swipe the card to see the one before") },
        { "covers", _("Three in sight"), _("The other two as small covers; tap one to open it") },
    },
    goal_look = {
        title = _("Daily goal"), icon = "target.svg", card = true,
        desc = _("How its card shows what you read today."),
        { "ring", _("Ring"), _("The percentage in a ring, the numbers beside it") },
        { "bar", _("Bar"), _("The same numbers over and under a wide bar") },
        { "number", _("Big number"), _("The minutes of today, large enough to read from afar") },
    },
    week_look = {
        title = _("Your week"), icon = "stats.svg", card = true,
        desc = _("How its card shows the last seven days."),
        { "bars", _("Bars"), _("One for each day, with the goal as a dotted line") },
        { "circles", _("Circles"), _("One for each day, with a check when you reach the goal") },
        { "line", _("Line"), _("From day to day, to see the ups and downs") },
    },
    calendar_look = {
        title = _("Reading calendar"), icon = "calendar-days.svg", card = true,
        desc = _("How far back its card goes."),
        { "squares", _("Small squares"), _("The last weeks, darker the more you read") },
        { "month", _("This month"), _("Larger, with the number of each day") },
        { "weeks", _("Week by week"), _("A bar with the time of each week") },
    },
    quote_look = {
        title = _("Highlight of the day"), icon = "highlight.svg", card = true,
        desc = _("What goes with the sentence on its card."),
        { "marks", _("Quotation mark"), _("A big one beside the sentence") },
        { "beside", _("Book cover"), _("The cover of its book beside the sentence") },
        { "black", _("Black background"), _("White letters, the card that stands out the most") },
    },
    clock_look = {
        title = _("Clock"), icon = "clock.svg", card = true,
        desc = _("How its card shows the time."),
        { "digital", _("Digital"), _("The time in large numbers") },
        { "analog", _("Analog"), _("A dial with hands and numbers, and the day") },
    },
    -- The drawing of three tabs of Statistics (Settings > Reading a book):
    stats_week = {
        title = _("Chart of the week"), icon = "chart-line.svg", card = true,
        desc = _("How Statistics shows the last seven days."),
        { "bars", _("Bars"), _("To compare one day with another") },
        { "line", _("Line"), _("From day to day, to see the ups and downs") },
    },
    stats_month = {
        title = _("Chart of the month"), icon = "calendar-days.svg", card = true,
        desc = _("How Statistics shows the days of a month."),
        { "month", _("Days joined"), _("A band joins the days you read one after the other") },
        { "minutes", _("With the minutes"), _("The same, with what you read on each day beside it") },
        { "growing", _("Circles that grow"), _("The more you read, the bigger the circle") },
    },
    stats_year = {
        title = _("Chart of the year"), icon = "grid-3x3.svg", card = true,
        desc = _("How Statistics shows the twelve months."),
        { "bars", _("Bars"), _("The hours of each month") },
        { "line", _("Line"), _("From month to month, to see the ups and downs") },
        { "days", _("Every day"), _("The whole year, with a square for each day") },
    },
    -- The status bar and the bottom bar (Settings > Bars and fonts):
    clock_place = {
        title = _("Clock position"), icon = "panel-top.svg", card = true,
        desc = _("Where the status bar shows the time."),
        { "left", _("On the left"), _("In the corner, lined up with the cards") },
        { "center", _("In the middle"), _("In the middle of the bar") },
    },
    bar_icons = {
        title = _("Icons"), icon = "shapes.svg", card = true,
        desc = _("Brightness, Wi-Fi and search in the status bar: each with its icon, or one button that lists them."),
        { "each", _("Apart"), _("Each one with its own icon") },
        { "button", _("A single button"), _("It opens a list with them; the battery stays beside it") },
    },
    nav_look = {
        title = _("Bottom bar"), icon = "panel-bottom.svg", card = true,
        desc = _("How the bar shows Home and Library."),
        { "named", _("Black button"), _("The screen you are on in black, with its name") },
        { "icons", _("Only icons"), _("A line marks the screen you are on") },
        { "names", _("Icons with names"), _("Home and Library written under them") },
        { "pill", _("Floating pill"), _("The buttons together in the middle, with the screen you are on in black") },
        { "off", _("Hidden"), _("Home and Library go to the status bar; more room for the books") },
    },
    -- The books and the groups (Settings > Grid view, List view, Covers and groups):
    cover_look = {
        title = _("Covers in grid view"), icon = "grid.svg", card = true,
        desc = _("Covers all alike, or each one as wide as it really is."),
        { "same", _("All alike"), _("The covers in even columns") },
        { "even", _("Same height"), _("Each cover as wide as it really is") },
    },
    progress_look = {
        title = _("Progress on the covers"), icon = "stats.svg", card = true,
        desc = _("At the foot of the cover, or in a round seal in its corner."),
        { "foot", _("On the cover"), _("The bar, the percentage and the pages you choose") },
        { "seal", _("Round seal"), _("The percentage in the corner") },
        { "off", _("Off"), _("Only the covers") },
    },
    group_picture = {
        title = _("Picture of the group"), icon = "book-image.svg", case = true,
        desc = _("The covers that stand for a series, an author, a genre, a collection or a folder. Where the name goes is in Grid view."),
        { "band", _("Paper band"), _("The books in a pile, held together") },
        { "sheets", _("Card"), _("The first cover, with two sheets behind it") },
        { "mosaic", _("Mosaic"), _("The first cover, with two more beside it") },
        { "four", _("Four covers"), _("Two by two. With two or three books, the mosaic") },
        { "plain", _("Only the first cover"), _("With nothing beside it") },
    },
    group_foot = {
        title = _("Foot of the groups"), icon = "panel-bottom.svg", foot = true,
        desc = _("In grid view, where the picture of a series, an author, a genre, a collection or a folder has its name and how many books it has."),
        { "black", _("Simple"), _("The name, how many books and the bar") },
        { "seam", _("Bar on the edge"), _("The progress is the line between the covers and the name") },
        { "seal", _("Seal"), _("How many books, on a seal, and the name under it") },
        { "centered", _("Centered"), _("The name, how many books and the bar in the middle") },
        { "lined", _("Thin line"), _("With a thin line around the text") },
        { "framed", _("Frame"), _("The covers set into the card") },
        { "graphite", _("Graphite"), _("Always dark grey, and no line over it") },
    },
    group_paper = {
        title = _("Background of the foot"), icon = "contrast.svg", ground = true,
        desc = _("What is behind the name of a group, by day and in night mode."),
        { "black", _("Black"), _("With white letters") },
        { "white", _("White"), _("With black letters") },
    },
    list_look = {
        title = _("List format"), icon = "layout-list.svg", card = true,
        desc = _("How books, authors, series, genres and collections look in list view, everywhere. The adjust button changes it for one tab of Home, or for the Library."),
        { "rows", _("Normal"), _("Cover, title, author, pages and progress") },
        { "dense", _("Compact list"), _("Twice as many on a page, without the time left") },
        { "roomy", _("Roomy list"), _("A big cover and the start of the synopsis, or the titles of the group") },
    },
    state_look = {
        title = _("Progress in the lists"), icon = "book-check.svg", card = true,
        desc = _("How the lists of Home and of the Library tell what you read of each book."),
        { "tags", _("Normal"), _("A bar with the percentage, or a tag") },
        { "signs", _("Only icons"), _("A ring that closes as you read, a check, a pause") },
        { "words", _("Only text"), _("The percentage, or Read and On hold") },
        { "on_cover", _("On the cover"), _("As in grid view, with the same choices. Not in the compact list, whose covers are too small") },
    },
    outline_look = {
        title = _("Cover outline"), icon = "square.svg", card = true,
        desc = _("How the outline of the covers looks, on Home and in the Library."),
        { "thin", _("Thin"), _("A fine line, almost black") },
        { "thick", _("Thick and black"), _("In night mode it is grey, so that it does not weigh") },
        { "off", _("No outline"), _("The covers with nothing around them") },
    },
    corner_look = {
        title = _("Rounded corners"), icon = "square-round-corner.svg", card = true,
        desc = _("How round the corners of the covers are, with the pictures of the groups and the case of a series."),
        { "little", _("A little"), _("Almost straight, as a paper book") },
        { "middle", _("Normal"), _("Soft corners") },
        { "much", _("Very round"), _("They can cut a bit of the cover") },
        { "off", _("Straight"), _("The covers as they are") },
    },
    home_folders = {
        title = _("Home tab"), icon = "folder.svg", card = true,
        desc = _("What the Home tab shows, one thing at a time. A tap on the name of the page changes it too."),
        { "volumes", _("Next volumes"), _("What comes after the books you are reading") },
        { "folders", _("Folders"), _("Your folders, and a card for the loose books") },
        { "picks", _("Random picks"), _("Books to begin, and a button to draw others") },
        { "queue", _("My queue"), _("What you will read, in the order you want") },
    },
    library_folders = {
        title = _("Folders in the Library"), icon = "folders.svg", card = true,
        desc = _("How the folders look in the Library. With the index, the tab is called Folders and it is turned on."),
        { "inside", _("Normal"), _("One folder inside the other") },
        { "index", _("Index beside the books"), _("The folders on the left, always in sight") },
    },
}
local SLEEP_LABELS = {
    cover = _("Featured cover"), quote = _("Highlight of the day"), reading = _("My reading"),
    rotate = _("Take turns"), koreader = _("KOReader's own"),
}
local STABLE_LABELS  = { off = _("Off"), koreader = _("KOReader"), metadata = _("Metadata") }

-- "6 of 7": how many things the Action center shows, your actions included.
local function centerCount()
    local on, total = CenterItems.count(require("lumina.ui.controls").available)
    return string.format(_("%d of %d"), on + CustomActions.shownCount("center"), total + #CustomActions.list())
end

local LuminaSettings = InputContainer:extend{
    -- Not modal: its editors and the stats popup open on top of it.
    -- Full screen, so the nav bar of the screen below stays covered.
    covers_fullscreen = true,
    name = "lumina_settings",
    history = nil,
    current_view = "root",
}
LuminaWidgets.addScreenEvents(LuminaSettings)

---------------------------------------------------------------------------
-- Icons
---------------------------------------------------------------------------

-- Folders where Lumina's SVG icons may live, relative to this file
-- (lumina/ui/settings.lua). The first one that holds the file wins.
local here = debug.getinfo(1, "S").source:match("^@?(.*[/\\])") or "./"
local ICON_DIRS = {
    here .. "../icons/",
    here .. "icons/",
    here .. "../../icons/",
    here .. "../assets/icons/",
}

local _path_cache = {}

-- Path of an icon file, or nil when no folder has it.
local function getSvgPath(filename)
    if not filename or filename == "" then return nil end
    local cached = _path_cache[filename]
    if cached ~= nil then return cached or nil end
    -- A direct path (starts with "/" on Android, or relative like "plugins/..." on Kindle).
    if filename:sub(1, 1) == "/" or filename:find("[/\\]") then
        local f = io.open(filename, "r")
        if f then
            f:close()
            _path_cache[filename] = filename
            return filename
        end
        if filename:sub(1, 1) == "/" then
            _path_cache[filename] = false
            return nil
        end
    end
    for _i, dir in ipairs(ICON_DIRS) do
        local p = dir .. filename
        local f = io.open(p, "r")
        if f then
            f:close()
            _path_cache[filename] = p
            return p
        end
    end
    _path_cache[filename] = false
    return nil
end

-- A new icon widget (never shared between rows: widgets are freed with
-- their parent), or nil when the file is missing or fails to load.
-- `filename` may be a list of names; the first one found is used.
local function loadSvg(filename, size, fgcolor)
    local names = type(filename) == "table" and filename or { filename }
    for _i, name in ipairs(names) do
        local path = getSvgPath(name)
        if path then
            local ImageWidget = require("ui/widget/imagewidget")
            local ok, widget = pcall(function()
                return ImageWidget:new{
                    file = path,
                    width = size,
                    height = size,
                    alpha = true,
                    fgcolor = fgcolor or Blitbuffer.COLOR_BLACK,
                    original_in_nightmode = false,
                    file_do_cache = false,
                }
            end)
            if ok and widget then return widget end
        end
    end
    return nil
end

---------------------------------------------------------------------------
-- Actions
---------------------------------------------------------------------------

-- Open Lumina screens redraw their status bar (the battery style changed).
local function broadcastChange()
    UIManager:broadcastEvent(Event:new("LuminaSettingsChanged"))
end

local function prepareCovers()
    local files = {}
    for i, book in ipairs(LuminaLibrary.scan()) do files[i] = book.file end
    local n = LuminaCovers.prepareAll(files)
    local text
    if n == nil then
        text = _("Covers cannot be prepared right now. The cover browser is busy or not enabled.")
    elseif n == 0 then
        text = _("Every book already has its cover.")
    else
        text = string.format(_("Preparing %d covers in the background."), n)
    end
    Toast.show(text, { timeout = 4 })
end

---------------------------------------------------------------------------
-- Pages
---------------------------------------------------------------------------

-- Closes the Lumina screen this window was opened over (Home, My Books...).
-- Those screens carry `lumina_tab`.
local function closeLuminaScreens()
    local found = {}
    for _i, entry in ipairs(UIManager._window_stack or {}) do
        local w = entry.widget
        if w and w.lumina_tab then found[#found + 1] = w end
    end
    for _i, w in ipairs(found) do UIManager:close(w) end
end

-- A page of radio rows: one row per option, the current one checked.
-- Picking one sets it and goes back to the page that opened this one.
local function radioPage(title, options, current, set)
    local items = {}
    for _i, opt in ipairs(options) do
        items[#items + 1] = {
            text = opt.label, kind = "radio", checked = (opt.id == current),
            on_pick = function() set(opt.id) end,
        }
    end
    return { title = title, items = items }
end

local function isLandscape()
    return require("lumina.ui.metrics").isLandscape()
end

-- The two screens with covers per page to choose (Home's shelves and the Library in grid view).
local GRIDS = {
    home_grid = {
        presets = LuminaPrefs.HOME_GRIDS, get = LuminaPrefs.homeGrid, set = LuminaPrefs.setHomeGrid,
        custom = LuminaPrefs.homeCustomGrid,
        measure = function(grid) return require("lumina.ui.home").measureGrid(grid) end,
    },
    library_grid = {
        presets = LuminaPrefs.LIBRARY_GRIDS, get = LuminaPrefs.libraryGrid, set = LuminaPrefs.setLibraryGrid,
        custom = LuminaPrefs.libraryCustomGrid,
        measure = function(grid) return require("lumina.ui.mybooks").measureGrid(grid) end,
    },
}

-- "5 × 2" (columns x rows) for a grid of one of those screens, as it comes out on it (see ui/grid_picker.lua), "6 × 3 · 90%" for a
-- custom one; nil is the automatic one.
local function gridLabel(G, id)
    if not id then return _("Automatic") end
    local m, _c, _r, size, custom = G.measure(id), LuminaPrefs.gridParts(id)
    return m.cols .. " × " .. m.rows .. (custom and (" · " .. size .. "%") or "")
end

-- The custom grid to start from: the last one, else what the screen shows now.
local function customStart(G, landscape)
    local id = G.custom(landscape)
    if id then return id end
    local cols, rows = LuminaPrefs.gridParts(G.get(landscape))
    if cols then return LuminaPrefs.gridId(cols, rows, 100) end
    return GridPicker.start(G.measure)
end

-- The page that chooses how many covers a page holds, for the way the screen is held
-- now: automatic, custom (a page of its own) or one of those on offer.
function LuminaSettings:gridPage(page_id)
    local G = GRIDS[page_id]
    local landscape = isLandscape()
    local current = G.get(landscape)
    local options, there = { { id = "auto", label = gridLabel(G, nil) } }, {}
    for _i, id in ipairs(G.presets[landscape and "landscape" or "portrait"]) do
        -- (two of them may come out alike: only one is there, the one that was chosen if it was)
        local label = gridLabel(G, id)
        if not there[label] then
            there[label] = { id = id, label = label }
            options[#options + 1] = there[label]
        elseif id == current then
            there[label].id = id
        end
    end
    local page = radioPage(_("Covers per page"), options, current or "auto", function(id)
        G.set(landscape, id ~= "auto" and id or nil)
    end)
    local function thumbOf(id)
        return function(w, h) return GridPicker.thumb(G.measure(id), w, h) end
    end
    for i, opt in ipairs(options) do page.items[i].thumb = thumbOf(opt.id ~= "auto" and opt.id or nil) end
    local last = G.custom(landscape)
    table.insert(page.items, 2, {
        text = _("Custom"), kind = "action", chevron = true, no_icon = true,
        thumb = thumbOf(last or customStart(G, landscape)),
        checked = current ~= nil and current == last, value = last and gridLabel(G, last) or nil,
        callback = function()
            G.set(landscape, customStart(G, landscape))
            self:pushView(page_id .. "_custom")
        end,
    })
    table.insert(page.items, 1, { kind = "note", text = landscape
        and _("Columns × rows. Fewer covers are bigger. This choice is for the screen held sideways.")
        or _("Columns × rows. Fewer covers are bigger. This choice is for the screen held upright.") })
    page.items[#page.items + 1] = { kind = "note", text = _("In Folders, the timeline comes close to it.") }
    return page
end

-- The custom one: its columns, rows and size of the covers (ui/grid_picker.lua).
function LuminaSettings:customGridPage(page_id)
    local G = GRIDS[page_id]
    local landscape = isLandscape()
    return {
        title = _("Custom"),
        items = {
            { kind = "note", text = landscape and _("This choice is for the screen held sideways.")
                or _("This choice is for the screen held upright.") },
            {
                kind = "panel",
                build = function(w, h)
                    return GridPicker.build{
                        w = w, h = h, grid = customStart(G, landscape), measure = G.measure,
                        on_change = function(id)
                            G.set(landscape, id)
                            self:refreshList()
                        end,
                    }
                end,
            },
        },
    }
end

-- The codes of the custom clock pattern, in the order the page lists them:
-- the code, what it is, and a sample from now on the page itself. (Hold-only
-- descriptions were too hidden: nobody knew what %K or %a were.)
local function patternCodes()
    return {
        { "%K", _("Time") },
        { "%a", _("Weekday, short") },
        { "%A", _("Weekday") },
        { "%e", _("Day") },
        { "%d", _("Day, two digits") },
        { "%b", _("Month, short") },
        { "%B", _("Month") },
        { "%m", _("Month, number") },
        { "%Y", _("Year") },
        { "%n", _("New line (two lines at most)") },
    }
end

-- Writes the custom clock pattern, in the plugin's own text prompt.
function LuminaSettings:editClockPattern()
    require("lumina.ui.rename_prompt").show{
        title = _("Custom pattern"),
        text = LuminaClock.customPattern(),
        placeholder = LuminaClock.DEFAULT_PATTERN,
        validate = function(pattern)
            if LuminaClock.expand(pattern):match("^%s*$") then
                return _("The pattern shows nothing.")
            end
        end,
        on_save = function(pattern)
            LuminaPrefs.set("clock_pattern", pattern)
            LuminaPrefs.set("clock_layout", "custom")
            broadcastChange()
            -- What it comes out as, so a wrong code shows at once.
            Toast.show(LuminaClock.preview("custom"))
            self:refresh()
        end,
    }
end

-- These have a switch of their own (they are two settings): off is one of the choices of the page.
local SWITCHES = { outline_look = "cover_outline", corner_look = "rounded_corners", progress_look = "progress_show", nav_look = "nav_show" }
local function lookNow(name)
    if name == "home_top_layout" then return LuminaPrefs.topLayout() end
    if name == "current_buttons" then return LuminaPrefs.currentButtons() end
    return SWITCHES[name] and LuminaPrefs.get(SWITCHES[name]) == false and "off" or LuminaPrefs.choice(name)
end

-- The row that opens the page of one of the LOOKS, with the choice made now.
-- (`text`: another name for it than the title of its page)
local function lookRow(name, text)
    local look, value = LOOKS[name], nil
    for _i, o in ipairs(look) do
        if o[1] == lookNow(name) then value = o[4] or o[2] end
    end
    return { text = text or look.title, icon = look.icon, kind = "submenu", target = "look:" .. name, value = value, desc = look.desc }
end

-- Black or white, for the foot of the groups. Graphite has a grey of its own: there is nothing to choose.
local function footGroundRow()
    local row = lookRow("group_paper")
    if LuminaPrefs.choice("group_foot") == "graphite" then
        row.disabled, row.value, row.sub = true, nil, _("Graphite has a grey of its own")
    end
    return row
end

-- The switches of what the status bar has, and "4 of 5" for the row that opens them.
local BAR_ROWS = {
    clock = { _("Time and date"), "clock.svg" }, brightness = { _("Brightness"), "brightness.svg" }, wifi = { _("Wi-Fi"), "wifi.svg" },
    battery = { _("Battery"), "battery-medium.svg" }, search = { _("Search"), "search.svg" },
    today = { _("Read today"), "timer.svg", _("A tap opens the statistics") },
    library = { _("Books in the library"), "library-big.svg", _("Only how many there are") },
    memory = { _("Free memory"), "memory-stick.svg", _("The RAM the device has left. A tap can free up some") },
    storage = { _("Free storage"), "hard-drive.svg", _("The space left for books") },
    night = { _("Night mode"), "contrast.svg", _("A tap turns it on and off") },
    action = { _("One of your actions"), "zap.svg" },
}
local function barShown()
    local on, items = 0, {}
    local function add(id)
        local row, off = BAR_ROWS[id], id == "action" and #CustomActions.list() == 0
        if not off and LuminaPrefs.barShows(id) then on = on + 1 end
        items[#items + 1] = {
            text = row[1], icon = row[2], sub = off and _("Create one first, in Actions") or id == "action" and _("Any shortcut you like, always at hand") or row[3],
            kind = "toggle", disabled = off,
            get = function() return not off and LuminaPrefs.barShows(id) end,
            set = function(shown)
                LuminaPrefs.set("bar_show_" .. id, shown)
                broadcastChange()
            end,
        }
        if id == "action" and not off and LuminaPrefs.barShows(id) then
            items[#items + 1] = { text = _("Which action"), icon = "list.svg", kind = "submenu", target = "bar_action", under = true,
                value = require("lumina.ui.bar_items").action().name }
        end
    end
    for _i, id in ipairs(LuminaPrefs.BAR_ITEMS) do add(id) end
    items[#items + 1] = { section = _("More for the bar") }
    for _i, id in ipairs(LuminaPrefs.BAR_EXTRAS) do add(id) end
    items[#items + 1] = { kind = "note", text = _("Brightness and Wi-Fi are also in the Action center. The search opens only from this bar.") }
    items[#items + 1] = { kind = "note", text = _("If they do not all fit beside the clock, the storage leaves first, then the memory, the time read today and the number of books.") }
    return items, string.format(_("%d of %d"), on, #LuminaPrefs.BAR_ITEMS + #LuminaPrefs.BAR_EXTRAS)
end

-- The clock rows of Settings > Bars and fonts > Status bar. How the time and the date are written and the
-- custom pattern are inside the page of the clock (see "clock_layout").
function LuminaSettings:clockItems()
    return {
        {
            text = _("What the bar shows"), icon = "list-checks.svg", kind = "submenu", target = "bar_show", value = select(2, barShown()),
            desc = _("The time, the brightness, the Wi-Fi, the battery and the search, and also the time read today, how many books you have, the free memory or an action of yours: each one with its switch."),
        },
        {
            text = _("Time and date"), icon = "clock.svg", kind = "submenu", target = "clock_layout",
            value = LuminaClock.preview(),
            desc = _("What the status bar shows where the time is: the time alone, or with the weekday and the date, and how each one is written. Tap the clock in the status bar to see the full date."),
        },
    }
end

-- The switches of what is drawn on the covers of the grids (see ui/cover_labels.lua). The ones of how far a book is go with the
-- progress on the cover: with another place for it, or without it, they have nothing to do.
local COVER_LABELS = {
    cover_bar = { _("Progress bar"), "panel-bottom.svg", _("At the foot of the books you are reading"), progress = true },
    cover_percent = { _("Percentage"), "percent.svg", _("In the top right corner, also in the ones on hold"), progress = true },
    cover_pages = { _("Number of pages"), "files.svg", _("Beside the bar, where the cover has room for both"), progress = true },
    cover_volume = { _("Volume"), "library-big.svg", _("In the books of a series, if it is not under the cover already") },
    cover_favorite = { _("Favorite ribbon"), "bookmark.svg", _("At the top of the books that are in Favorites") },
}

local function coverLabels()
    local on_cover, items = LuminaPrefs.progressLook() == "foot", { { section = _("Progress") } }
    local on, total = 0, 0
    for _i, name in ipairs(LuminaPrefs.COVER_LABELS) do
        local o = COVER_LABELS[name]
        local works = on_cover or not o.progress
        if works then
            total = total + 1
            if LuminaPrefs.get(name) ~= false then on = on + 1 end
        end
        if not o.progress and not items.book then
            items.book = true
            items[#items + 1] = { section = _("Book") }
        end
        items[#items + 1] = {
            text = o[1], icon = o[2], kind = "toggle", setting = name, default = true, disabled = not works,
            sub = works and o[3] or _("Only with the progress on the cover"),
        }
    end
    return items, string.format(_("%d of %d"), on, total)
end

-- The row that opens the covers per page of Home ("home_grid") or of the Library ("library_grid"), each in the page of its screen.
local function perPageRow(id)
    local home = id == "home_grid"
    return {
        text = _("Covers per page"), icon = "grid.svg", kind = "submenu", target = id,
        value = gridLabel(GRIDS[id], LuminaPrefs[home and "homeGrid" or "libraryGrid"](isLandscape())),
        desc = home and _("How many covers a page of Home's shelves holds in grid view, as columns × rows. Fewer covers are bigger.")
            or _("How many covers a page of the Library holds in grid view, as columns × rows. Fewer covers are bigger."),
    }
end

-- The way to which buttons the Actions card has (under: right below the switch of the card).
local function topActionsRow(under)
    return {
        text = under and _("Which actions") or _("On the card at the top of Home"), icon = under and "list.svg" or "grid.svg",
        kind = "submenu", target = "actions_top", under = under,
        -- (with no action made yet there is nothing to count: "0 of 0" says nothing)
        value = #CustomActions.list() > 0 and string.format(_("%d of %d"), CustomActions.shownCount("top"), #CustomActions.list()) or nil,
        desc = not under and _("Which buttons the Actions card shows, and in what order.") or nil,
    }
end

-- The switches of the shelf boards, one for each tab of Home that is on, and "5 of 6" for the row that opens them.
local function shelfBoards()
    local on, items = 0, { { kind = "note", text = _("The boards the covers stand on, in grid view. Only the tabs that are on.") } }
    for _i, c in ipairs(LuminaChips.list()) do
        if c.enabled then
            if LuminaChips.shelvesOn(c.id) then on = on + 1 end
            items[#items + 1] = {
                text = c.label, icon = "shelving-unit.svg", kind = "toggle",
                get = function() return LuminaChips.shelvesOn(c.id) end,
                set = function(yes) LuminaChips.setShelves(c.id, yes) end,
            }
        end
    end
    return items, string.format(_("%d of %d"), on, #items - 1)
end

local function shelfBoardsRow()
    return { text = _("Shelf boards"), icon = "shelving-unit.svg", kind = "submenu", target = "shelf_boards", value = select(2, shelfBoards()) }
end

-- Where the tabs of Home are (see LuminaPrefs.homeTabsAway): only the black button of the bottom bar can have them. Without it they
-- are always in their row: the switch is grey and on, whatever was chosen, as it says what the screen shows.
local function tabsRow()
    local works = LuminaPrefs.hasHomeButton()
    return {
        text = _("Show the tabs"), icon = "eye.svg", kind = "toggle", setting = "home_tabs_row", default = false, disabled = not works,
        get = not works and function() return true end or nil,
        sub = not works and _("Always in sight with this bottom bar")
            or LuminaPrefs.homeTabsAway() and _("They are in the black button, and the covers are bigger") or _("In a row over the covers"),
    }
end

-- The icon of a row for an action: its own icon (an svg or png file, or one of the
-- plugin's own as "lumina:<name>", see action_icon.lua), else the bolt.
local function actionRowIcon(c)
    local names = {}
    local ok, ActionIcon = pcall(require, "lumina.ui.action_icon")
    local path = ok and ActionIcon and ActionIcon.path(c.icon) or nil
    if path then names[#names + 1] = path end
    names[#names + 1] = "zap.svg"
    return names
end

-- Pages are built fresh on every redraw, so values are always current.
function LuminaSettings:getPageDefinition(page_id)
    local done = function() self:refresh() end

    -- The main screen: one row for each place, with what is inside it. It fits on one page.
    if page_id == "root" then
        local function place(name, icon, target, sub, value)
            return { text = name, sub = sub, icon = icon, kind = "submenu", target = target, value = value }
        end
        local sleep = SLEEP_LABELS[LuminaPrefs.get("sleep_screen")]
        return { title = _("Settings"), items = {
            place(_("Home"), "home.svg", "home", _("Its top, its tabs, the shelf boards and the covers per page")),
            place(_("Library"), "my-books.svg", "library", _("Its tabs, the folders and the covers per page")),
            place(_("Grid view"), "grid.svg", "grid", _("What the covers show, and the foot of the groups")),
            place(_("List view"), "list.svg", "lists", _("The format of the rows and how they tell the progress")),
            place(_("Covers and groups"), "image.svg", "covers", _("Outline, corners, shadow, and the picture of series and folders")),
            place(_("Bars and fonts"), "type.svg", "bars", _("Clock, battery, icons and letters")),
            place(_("Sleep screen"), "moon.svg", "sleep_screen", _("What shows while the device sleeps"), sleep),
            place(_("Reading a book"), "book-open-text.svg", "reading", _("Opening, end of the book, statistics and charts")),
            place(_("Actions"), "zap.svg", "actions", _("Your shortcuts and the Action center")),
            place(_("KOReader Settings"), { "koreader.svg", "tool-case.svg" }, "koreader_menus", _("The menus of KOReader itself")),
            place(_("System"), "settings.svg", "system", _("Updates, missing covers, restart, exit and about")),
        } }
    end

    -- Home: what is over its shelves, what they show and how.
    if page_id == "home" then
        local page = { title = _("Home"), items = {
            {
                text = _("Top of Home"), icon = "home.svg", kind = "submenu", target = "home_top",
                value = (function()
                    if LuminaPrefs.get("home_top_show") == false then return _("Off") end
                    local out = {}
                    for _i, id in ipairs(LuminaPrefs.homeTopEnabled()) do
                        if HOME_TOP_LABELS[id] then out[#out + 1] = HOME_TOP_LABELS[id] end
                    end
                    return #out > 0 and table.concat(out, ", ") or _("Current book")
                end)(),
                desc = _("What Home shows above the shelves: turn on one or more views and put them in the order you like. The first one opens by default."),
            },
            {
                text = _("Tabs"), icon = "panel-top.svg", kind = "submenu", target = "shelves",
                desc = _("The chips along the top of Home: their order, which are on, and folder chips."),
            },
            tabsRow(),
            lookRow("home_folders", _("The Home tab shows")),
            shelfBoardsRow(),
            perPageRow("home_grid"),
        } }
        if not LuminaPrefs.hasHomeButton() then      -- (right under the switch, which is grey then)
            table.insert(page.items, 4, { kind = "note", text = _("To hide the tabs, choose Black button in Bars and fonts > Bottom bar.") })
        end
        return page
    end

    -- What is only for the grids.
    if page_id == "grid" then
        return { title = _("Grid view"), items = {
            { kind = "note", text = _("Only where the books are shown as covers, on Home and in the Library.") },
            { section = _("Covers") },
            lookRow("progress_look"),
            {
                text = _("What the covers show"), icon = "tags.svg", kind = "submenu", target = "cover_labels", value = select(2, coverLabels()),
                desc = _("The bar, the percentage, the pages, the volume and the ribbon of the favorites: each one with its switch."),
            },
            lookRow("cover_look"),
            { section = _("Series, authors, genres, collections and folders") },
            {
                text = _("Gather the volumes of a series"), sub = _("Among the other books, a series is one cover only"), icon = "gallery-horizontal-end.svg", kind = "toggle",
                setting = "series_case", default = false,
                desc = _("Among the other books, a series is one thing only, with the foot of the groups: tap it to open it. In grid view, on Home (not in Recent) and in the Library."),
            },
            lookRow("group_foot"),
            footGroundRow(),
        } }
    end

    if page_id == "shelf_boards" then return { title = _("Shelf boards"), items = (shelfBoards()) } end

    if page_id == "cover_labels" then return { title = _("What the covers show"), items = (coverLabels()) } end

    -- What is only for the lists.
    if page_id == "lists" then
        local page = { title = _("List view"), items = {
            { kind = "note", text = _("Only where the books are shown in rows, on Home and in the Library.") },
            lookRow("list_look"),
            lookRow("state_look"),
        } }
        if LuminaPrefs.choice("state_look") == "on_cover" and LuminaPrefs.progressLook() == "off" then
            page.items[#page.items + 1] = { kind = "note", text = _("The progress on the covers is off, in Grid view: until it is on, the lists show the usual bar.") }
        end
        page.items[#page.items + 1] = {
            text = _("Stripes in night mode"), icon = "moon.svg", kind = "toggle",
            setting = "night_stripes", default = false,
            desc = _("In night mode, the lists of the Library have every other row on grey, with no lines between them. By day they stay the same."),
        }
        return page
    end

    -- What the grids and the lists have in common: the covers, and what stands for a group of books.
    if page_id == "covers" then
        return { title = _("Covers and groups"), items = {
            { kind = "note", text = _("Both in grid view and in list view.") },
            { section = _("Covers") },
            lookRow("outline_look"),
            lookRow("corner_look"),
            {
                text = _("Shadow of the covers"), icon = "layers.svg", kind = "toggle",
                setting = "cover_shadow", default = true,
                desc = _("A firm shadow at the right of every cover and a little under it, as if the book had thickness. In night mode it is a faint glow."),
            },
            { section = _("Series, authors, genres, collections and folders") },
            lookRow("group_picture"),
            {
                text = _("Progress of the group"), icon = "stats.svg", kind = "toggle",
                setting = "group_show", default = true,
                desc = _("How much of each series, author, genre and collection you have read: the bar and \"1 of 3 read\". Off: only how many books it has."),
            },
        } }
    end

    -- From the book being opened to its end.
    if page_id == "reading" then
        return { title = _("Reading a book"), items = {
            {
                text = _("Stable pages"), icon = "file-text.svg", kind = "submenu", target = "stable_pages",
                value = STABLE_LABELS[require("lumina.data.stable_pages").globalMode()] or STABLE_LABELS.off,
                desc = _("Off: stable pages off in every book. KOReader numbering: every book shows stable pages, with KOReader's own count. Metadata page count: books with their pages written in Edit use that number, the others use KOReader's. With no choice made, Lumina follows KOReader's own setting. A book can have its own choice."),
            },
            {
                text = _("End of book page"), sub = _("The time it took, the stars and the next volume"), icon = "book-check.svg", kind = "toggle",
                setting = "end_of_book", default = true,
                desc = _("When a book ends: how long it took, stars to rate it and the next volume of its series. Off: what KOReader does. Another action chosen in KOReader (End of document action) is respected."),
            },
            {
                text = _("Opening and closing"), sub = _("A strip with the name of the book, at the foot of the screen"), icon = "book-open.svg", kind = "toggle",
                setting = "transition", default = false,
                desc = _("A strip along the foot of the screen, with \"Opening\" or \"Closing\" and the name of the book, instead of KOReader's messages. Off: the same as KOReader."),
            },
            {
                text = _("Instant exit from books"), sub = _("The book stays ready, and Home shows at once"), icon = "zap.svg", kind = "toggle",
                setting = "hot_park", default = true,
            },
            { section = _("Statistics") },
            {
                text = _("Statistics and goals"), sub = _("Opens the screen where the goals are set"), icon = "stats.svg", kind = "action", chevron = true,
                callback = function() require("lumina.ui.general_stats").show() end,
            },
            lookRow("stats_week"),
            lookRow("stats_month"),
            lookRow("stats_year"),
        } }
    end

    -- The status bar, the bottom bar and the letters.
    if page_id == "bars" then
        local page = { title = _("Bars and fonts"), items = {
            {
                text = _("Fonts"), icon = { "type.svg", "pencil.svg" }, kind = "submenu", target = "fonts",
                desc = _("A primary font for most of the text and a secondary one for the details. By default both are KOReader's font."),
            },
            lookRow("nav_look"),
            { section = _("Status bar") },
        } }
        for _i, item in ipairs(self:clockItems()) do page.items[#page.items + 1] = item end
        for _i, item in ipairs({
            lookRow("bar_icons", _("Icons of the bar")),
            {
                text = _("Battery drawing"), icon = "battery-medium.svg", kind = "submenu", target = "battery",
                value = BATTERY_LABELS[LuminaPrefs.get("battery")] or BATTERY_LABELS.fill,
                desc = _("Show the charge as a fill inside the icon, or as a number."),
            },
        }) do page.items[#page.items + 1] = item end
        return page
    end

    -- Library (My Books): how it lays out its books.
    if page_id == "library" then
        return {
            title = _("Library"),
            items = {
                {
                    text = _("Tabs"), icon = "panel-top.svg", kind = "submenu", target = "library_tabs",
                    desc = _("The tabs along the top of the Library: Books, Authors, Series, Collections, Genres and Files. Put them in the order you like and turn off the ones you do not use."),
                },
                lookRow("library_folders"),
                perPageRow("library_grid"),
            },
        }
    end

    -- The Library's tabs: switch, name and up / down arrows, as the chips of
    -- Home. Collections opens its own options.
    if page_id == "library_tabs" then
        local tabs = LuminaTabs.list()
        local items = {}
        for i, t in ipairs(tabs) do
            items[#items + 1] = {
                kind = "chip", source = "tabs", chip_id = t.id, text = t.label,
                enabled = t.enabled, has_page = (t.id == "collections"),
                can_up = (i > 1), can_down = (i < #tabs),
            }
        end
        return { title = _("Library tabs"), items = items }
    end

    -- The Collections tab of the Library: whether Favorites, To be read and
    -- "Uncollected" (the books in no collection) are listed in it. (Home has its own switches, in its Tabs.)
    if page_id == "library_tab:collections" then
        return {
            title = _("Collections"),
            items = {
                { section = _("Show in Collections") },
                {
                    text = _("To be read"), icon = "book-plus.svg", kind = "toggle",
                    get = function() return LuminaChips.libraryCollectionShown("tbr") end,
                    set = function(on) LuminaChips.setLibraryCollectionShown("tbr", on) end,
                    desc = _("List the To be read collection in the Library's Collections. Off: it is hidden there. Home has its own switch in Home > Tabs."),
                },
                {
                    text = _("Favorites"), icon = "like.svg", kind = "toggle",
                    get = function() return LuminaChips.libraryCollectionShown("favorites") end,
                    set = function(on) LuminaChips.setLibraryCollectionShown("favorites", on) end,
                    desc = _("List the Favorites collection in the Library's Collections. Off: it is hidden there. Home has its own switch in Home > Tabs."),
                },
                {
                    text = _("Uncollected"), icon = "inbox.svg", kind = "toggle",
                    get = function() return LuminaChips.libraryCollectionShown(LuminaChips.NO_COLLECTION) end,
                    set = function(on) LuminaChips.setLibraryCollectionShown(LuminaChips.NO_COLLECTION, on) end,
                    desc = _("A list in the Library's Collections with the books that are in no collection. A book leaves it when you add it to one. Off: the list is hidden there. Home has its own switch in Home > Tabs."),
                },
            },
        }
    end

    -- Actions Manager: the way in to your actions and to the places that show
    -- them (the card at the top of Home, the Action center).
    if page_id == "actions" then
        local list = CustomActions.list()
        return {
            title = _("Actions"),
            items = {
                {
                    text = _("Your Actions"), icon = "zap.svg", kind = "submenu", target = "actions_list",
                    value = tostring(#list),
                    desc = _("The actions you made: a name, an icon and what they run. Make new ones, change or delete them."),
                },
                topActionsRow(),
                { section = _("Action center") },
                { kind = "note", text = _("A first tab in KOReader's menu, on Home and in books, with quick settings and your actions.") },
                {
                    text = _("Action center"), icon = "layout-dashboard.svg", kind = "toggle",
                    get = function() return LuminaPrefs.get("action_center") == true end,
                    set = function(on)
                        LuminaPrefs.set("action_center", on and true or false)
                        -- Off: KOReader's own tabs are always back (Hide KOReader menu is undone).
                        -- The menus take it the next time they open.
                        if not on then LuminaPrefs.set("action_center_hide_menu", false) end
                    end,
                },
                {
                    text = _("What it shows"), icon = "list-checks.svg", kind = "submenu", target = "center_items",
                    value = centerCount(),
                    desc = _("What the Action center shows and in what order: its buttons, brightness and warmth, and your actions."),
                },
                -- (the same switch as its Hide / Show button, for when that button is off)
                {
                    text = _("Hide KOReader menu"), icon = "eye-off.svg", kind = "toggle",
                    disabled = LuminaPrefs.get("action_center") ~= true,
                    get = function() return LuminaPrefs.get("action_center_hide_menu") == true end,
                    set = function(on) LuminaPrefs.set("action_center_hide_menu", on and true or false) end,
                    desc = _("The other tabs of KOReader's menu go and only the Action center stays, as with its Hide menu button."),
                },
            },
        }
    end

    -- Your Actions: the library. Every action exists once, here; the places
    -- that show them only pick from this list.
    if page_id == "actions_list" then
        local Flow = require("lumina.ui.action_flow")
        local changed = function() LuminaPrefs.touch(); self:refresh() end
        local list = CustomActions.list()
        local items = {}
        for _i, c in ipairs(list) do
            items[#items + 1] = {
                text = c.name, icon = actionRowIcon(c), kind = "submenu", target = "action:" .. c.id,
                desc = CustomActions.describe(c),
            }
        end
        if #list == 0 then
            items[#items + 1] = { kind = "note", text = _("No actions yet. Tap New action to make one.") }
        end
        items[#items + 1] = {
            text = _("New action"), icon = "plus.svg", kind = "action",
            desc = _("Pick what it runs (a KOReader action or a plugin), then give it a name and an icon."),
            callback = function() Flow.add(changed) end,
        }
        return { title = _("Your Actions"), items = items }
    end

    -- One action: on the card of Home or not, rename it, change its icon or what it runs, delete it.
    if page_id:sub(1, 7) == "action:" then
        local Flow = require("lumina.ui.action_flow")
        local c = CustomActions.get(page_id:sub(8))
        if not c then return { title = _("Your Actions"), items = {} } end
        local changed = function() LuminaPrefs.touch(); self:refresh() end
        return {
            title = c.name,
            -- the action's own icon next to its name; it follows Change icon
            -- (the page is built again after every change)
            title_icon = actionRowIcon(c),
            items = {
                {
                    text = _("On the card at the top of Home"), icon = "grid.svg", kind = "toggle",
                    get = function() return CustomActions.isShown("top", c.id) end,
                    set = function(on) CustomActions.setShown("top", c.id, on); LuminaPrefs.touch() end,
                    desc = _("The Actions card has a button for this action. Off: it stays in your actions, without that button."),
                },
                {
                    text = _("Action center"), icon = "layout-dashboard.svg", kind = "submenu", target = "center_action:" .. c.id,
                    value = (CustomActions.isShown("center", c.id) or CustomActions.isShown("center_docs", c.id))
                        and _("On") or _("Off"),
                    desc = _("Where the Action center shows this action: on Home, in books."),
                },
                {
                    text = _("When tapped"), icon = "hand.svg", kind = "submenu", target = "action_run:" .. c.id,
                    value = (CustomActions.runMode(c) == "menu") and _("Show a menu")
                        or (c.kind == "multi" and _("One after another") or _("Run it")),
                    desc = _("What happens when you tap this action: run it, or show a menu with what it runs."),
                },
                { text = _("Rename"), icon = "pencil.svg", kind = "action",
                  callback = function() Flow.rename(c, changed) end },
                { text = _("Change icon"), icon = "image.svg", kind = "action",
                  callback = function() Flow.changeIcon(c, changed) end },
                {
                    text = _("Change what it runs"), icon = "settings-2.svg", kind = "action",
                    value = CustomActions.kindLabel(c),
                    desc = CustomActions.describe(c),
                    callback = function() Flow.changeTarget(c, changed) end,
                },
                { section = _("Action") },
                {
                    text = _("Delete action"), icon = "trash-2.svg", kind = "action",
                    desc = _("Deletes it for good, from every place that shows it."),
                    callback = function()
                        Flow.confirmDelete(c, function()
                            LuminaPrefs.touch()
                            -- not back to another page of the action that is gone
                            for i = #self.history, 1, -1 do
                                if self.history[i]:match(":(.*)$") == c.id then table.remove(self.history, i) end
                            end
                            self:popView()
                        end)
                    end,
                },
            },
        }
    end

    -- How an action behaves when tapped: run, or show a menu. With several things to run,
    -- "run" means one after another.
    if page_id:sub(1, 11) == "action_run:" then
        local c = CustomActions.get(page_id:sub(12))
        if not c then return { title = _("Your Actions"), items = {} } end
        local run_id = "sequence"
        local run_label = (c.kind == "multi") and _("One after another") or _("Run it")
        return radioPage(_("When tapped"), {
            { id = run_id, label = run_label },
            { id = "menu", label = _("Show a menu") },
        }, CustomActions.runMode(c), function(mode)
            if c.kind == "multi" then
                c.mode = mode
            else
                c.mode = (mode == "menu") and "menu" or nil
            end
            if not CustomActions.save(c) then
                require("lumina.ui.toast").error(_("The action could not be saved."))
            end
            LuminaPrefs.touch()
        end)
    end

    -- The actions of the card at the top of Home: the same rows as the tabs of Home (a switch, the name, up and down).
    if page_id == "actions_top" then
        local entries = CustomActions.surfaceList("top")
        local on = false
        for _i, id in ipairs(LuminaPrefs.homeTopEnabled()) do on = on or id == "actions" end
        local items = { {
            kind = "note", lines = 3,
            text = on and _("The buttons of the Actions card, in this order: the first 10 when it is alone, the first 6 in half of the top or in a narrow place, and the first 3 in a low one. In the small places they have only the icon.")
                or _("The Actions card is off. Turn it on in Home > Top of Home to see these buttons."),
        } }
        if #entries == 0 then
            items[#items + 1] = { text = _("No actions yet."), kind = "action", disabled = true }
        else
            items[#items + 1] = { section = _("Actions") }
        end
        for i, e in ipairs(entries) do
            items[#items + 1] = {
                kind = "chip", source = "actions", surface = "top", chip_id = e.action.id, text = e.action.name,
                enabled = e.enabled, has_page = false,
                can_up = (i > 1), can_down = (i < #entries),
            }
        end
        items[#items + 1] = { section = _("Add") }
        items[#items + 1] = {
            text = _("Show the + button"), icon = "square-plus.svg", kind = "toggle",
            get = function() return not CustomActions.addTileHidden() end,
            set = function(yes) CustomActions.setAddTileHidden(not yes); LuminaPrefs.touch() end,
            desc = _("It makes a new action, and is only where the card would have an empty place."),
        }
        return { title = _("On the card at the top of Home"), items = items }
    end

    -- What the Action center shows and in what order, in the order it is drawn: the buttons, the
    -- sliders, your actions and the Hide button.
    if page_id == "center_items" then
        local available = require("lumina.ui.controls").available
        local items = {
            {
                kind = "note", lines = 3,
                text = (LuminaPrefs.get("action_center") == true)
                    and _("Turn on what you want in the menu. Hold a row and drag it to change the order.")
                    or _("The Action center is off. Turn it on in Settings > Actions to see these items."),
            },
        }
        local function addGroup(title, group)
            local list = CenterItems.list(group, available)
            if #list == 0 then return end
            items[#items + 1] = { section = title }
            for i, e in ipairs(list) do
                items[#items + 1] = {
                    kind = "chip", source = "center_items", surface = group, chip_id = e.id, text = e.label,
                    enabled = e.enabled, has_page = CenterItems.isTile(e.id),
                    can_up = (i > 1), can_down = (i < #list),
                }
            end
        end
        addGroup(_("Buttons"), "tiles")
        items[#items + 1] = {
            text = _("Add a button"), icon = "plus.svg", kind = "action",
            desc = _("Runs what you choose: a KOReader action, one of its menus or a plugin. It goes with Wi-Fi and Night mode if it turns something on and off, or first among the actions."),
            callback = function()
                require("lumina.ui.action_flow").add(function(id)
                    if id then self:setTile(id, true) end
                    LuminaPrefs.touch()
                    self:refresh()
                end)
            end,
        }
        addGroup(_("Light"), "light")
        items[#items + 1] = { section = _("Actions") }
        local entries = {}
        for _i, e in ipairs(CustomActions.surfaceList("center")) do
            if not CenterItems.isTile(e.action.id) then entries[#entries + 1] = e end
        end
        for i, e in ipairs(entries) do
            items[#items + 1] = {
                kind = "chip", source = "actions", surface = "center", chip_id = e.action.id, text = e.action.name,
                -- on when it shows on Home or in books; the page of the row says which
                enabled = e.enabled or CustomActions.isShown("center_docs", e.action.id), has_page = true,
                can_up = (i > 1), can_down = (i < #entries),
            }
        end
        items[#items + 1] = {
            text = _("Add an action"), icon = "plus.svg", kind = "action",
            desc = _("Runs a KOReader action or a plugin. You give it a name and an icon."),
            callback = function()
                require("lumina.ui.action_flow").add(function() LuminaPrefs.touch(); self:refresh() end)
            end,
        }
        addGroup(_("KOReader menu"), "menu")
        return { title = _("Action center items"), items = items }
    end

    -- One action in the Action center: shown when it opens on Home, shown when it opens in a book.
    if page_id:sub(1, 14) == "center_action:" then
        local c = CustomActions.get(page_id:sub(15))
        if not c then return { title = _("Action center"), items = {} } end
        return {
            title = c.name,
            title_icon = actionRowIcon(c),
            items = {
                {
                    text = _("Show in Home"), icon = "home.svg", kind = "toggle",
                    get = function() return CustomActions.isShown("center", c.id) end,
                    set = function(on) CustomActions.setShown("center", c.id, on); LuminaPrefs.touch() end,
                    desc = _("The Action center shows this action when it opens on Home."),
                },
                {
                    text = _("Show in documents"), icon = "book-open-text.svg", kind = "toggle",
                    get = function() return CustomActions.isShown("center_docs", c.id) end,
                    set = function(on) CustomActions.setShown("center_docs", c.id, on); LuminaPrefs.touch() end,
                    desc = _("The Action center shows this action when it opens inside a book."),
                },
                {
                    text = _("Bring to the top"), icon = "maximize.svg", kind = "toggle",
                    get = function() return CenterItems.isTile(c.id) end,
                    set = function(on) self:setTile(c.id, on) end,
                    desc = _("On: with Wi-Fi and Night mode if it turns something on and off, or before the other actions. Off: among the other actions."),
                },
                {
                    text = _("Edit or delete"), icon = "pencil.svg", kind = "submenu", target = "action:" .. c.id,
                },
            },
        }
    end

    -- KOReader's own menus (Settings, Tools, Search, ...), one row per tab. A row opens
    -- that tab of KOReader's menu on its own (ui/koreader_menu.lua), above this window.
    if page_id:sub(1, 4) == "kor:" then
        return require("lumina.ui.koreader_pages").page(self, page_id)
    end
    if page_id == "koreader_menus" then
        local Menus = require("lumina.data.koreader_menu")
        local Pages = require("lumina.ui.koreader_pages")
        local items = {}
        local function addRoots(roots, scope)
            for _i, r in ipairs(roots) do
                items[#items + 1] = {
                    text = r.title, icon = r.icon .. ".svg", kind = "submenu",
                    target = Pages.registerRoot(self, scope, r),
                }
            end
        end
        -- KOReader has a menu for the library and another for a book. The library's tabs:
        -- the file browser's menu; with no file browser yet (a book is parked under
        -- Lumina) their names only, and the file browser is made when one is opened.
        local fm_menu = Menus.fileBrowserMenu()
        local roots = fm_menu and Menus.roots({ fm_menu }) or {}
        if #roots == 0 then roots = Menus.staticRoots() end
        local reader_menu = Menus.readerMenu()
        if reader_menu then items[#items + 1] = { section = _("Library") } end
        addRoots(roots, "library")
        -- the book's tabs, when a book is open (or parked): they have tabs of their own
        -- (Typesetting, Navigation) and the others hold more settings
        if reader_menu then
            items[#items + 1] = { section = _("Book") }
            addRoots(Menus.roots({ reader_menu }), "book")
        end
        items[#items + 1] = {
            kind = "note",
            text = _("These are KOReader's own menus. What you change in them is KOReader's, not Lumina's."),
        }
        return { title = _("KOReader Settings"), items = items }
    end

    -- What is rarely used, about Lumina itself.
    if page_id == "system" then
        -- The row shows the Lumina logo that About uses; info.svg if missing.
        local about_icon = { "info.svg" }
        local logo = LuminaMeta.icon("lumina.svg")
        if logo then table.insert(about_icon, 1, logo) end
        return {
            title = _("System"),
            items = {
                {
                    text = _("Check for updates"), icon = "cloud-download.svg", kind = "action",
                    value = LuminaMeta.VERSION,
                    desc = _("Looks on GitHub for a newer version of Lumina."),
                    callback = function() require("lumina.ui.update").check(done) end,
                },
                {
                    text = _("Update channel"), icon = "flask-conical.svg", kind = "submenu", target = "update_channel",
                    value = LuminaPrefs.choice("update_channel") == "beta" and _("Beta") or _("Stable"),
                },
                { section = _("Lumina") },
                {
                    text = _("Load missing covers"), sub = _("Reads the cover of the books that have none"), icon = "image.svg", kind = "action",
                    value = _("Start"),
                    desc = _("Read the cover of every book that has none yet, in the background. Can take several minutes."),
                    callback = function()
                        LuminaEditors.confirm(_("Load the missing covers for all books now?"), _("Start"), prepareCovers)
                    end,
                },
                {
                    text = _("Restart Lumina"), icon = "refresh-cw.svg", kind = "action",
                    callback = function() self:restartLumina() end,
                },
                {
                    text = _("Exit Lumina"), icon = "log-out.svg", kind = "action",
                    callback = function() self:exitLumina() end,
                },
                {
                    text = _("Reset to defaults"), icon = "undo.svg", kind = "action",
                    value = _("Reset"),
                    desc = _("Put every Lumina setting back as it was when first installed."),
                    callback = function()
                        LuminaEditors.confirm(_("Reset all Lumina settings?"), _("Reset"), function()
                            LuminaPrefs.resetAll()
                            broadcastChange()
                            UIManager:broadcastEvent(Event:new("LuminaIconsChanged"))
                        end, done)
                    end,
                },
                {
                    text = _("About"), icon = about_icon, kind = "action",
                    callback = function()
                        -- Guarded: a missing or broken About module shows its
                        -- error instead of taking KOReader down.
                        local ok, err = pcall(function() require("lumina.ui.about").show() end)
                        if not ok then
                            Toast.error(tostring(err))
                        end
                    end,
                },
            },
        }
    end

    -- The tabs of Home: the chips along its top.
    if page_id == "shelves" then
        local chips = LuminaChips.list()
        local items = {}
        for i, c in ipairs(chips) do
            -- (only the tabs with something of their own to choose have a page)
            items[#items + 1] = {
                kind = "chip", chip_id = c.id, text = c.label,
                enabled = c.enabled, is_custom = (c.kind == "folder" or c.kind == "collection"),
                has_page = c.kind == "folder" or c.kind == "collection" or c.id == "collections",
                can_up = (i > 1), can_down = (i < #chips),
            }
        end
        items[#items + 1] = {
            text = _("Add a chip"), icon = "plus.svg", kind = "action",
            desc = _("A chip for one folder of your books, or for one collection. The chip takes its name."),
            callback = function()
                if LuminaChips.isFull() then
                    Toast.error(string.format(_("Maximum of %d chips on. Turn one off first."), LuminaChips.MAX))
                    return
                end
                self:pushView("chip_folders:" .. LuminaChips.rootDir())
            end,
        }
        return { title = _("Home tabs"), items = items }
    end

    -- One chip's own options.
    if page_id:sub(1, 5) == "chip:" then
        local id = page_id:sub(6)
        local chip
        for _i, c in ipairs(LuminaChips.list()) do
            if c.id == id then chip = c; break end
        end
        if not chip then return { title = _("Home tabs"), items = {} } end
        local items = {}
        -- The Collections chip: whether Favorites, To be read and "No collection
        -- yet" are listed in it.
        -- (They also have chips of their own, off by default.)
        if id == "collections" then
            items[#items + 1] = { section = _("Show in Collections") }
            items[#items + 1] = {
                text = _("To be read"), icon = "book-plus.svg", kind = "toggle",
                get = function() return LuminaChips.collectionShown("tbr") end,
                set = function(on) LuminaChips.setCollectionShown("tbr", on) end,
                desc = _("List the To be read collection here, on Home. Off: it is hidden from this Collections. The Library has its own switch in Library > Tabs > Collections."),
            }
            items[#items + 1] = {
                text = _("Favorites"), icon = "like.svg", kind = "toggle",
                get = function() return LuminaChips.collectionShown("favorites") end,
                set = function(on) LuminaChips.setCollectionShown("favorites", on) end,
                desc = _("List the Favorites collection here, on Home. Off: it is hidden from this Collections. The Library has its own switch in Library > Tabs > Collections."),
            }
            items[#items + 1] = {
                text = _("Uncollected"), icon = "inbox.svg", kind = "toggle",
                get = function() return LuminaChips.collectionShown(LuminaChips.NO_COLLECTION) end,
                set = function(on) LuminaChips.setCollectionShown(LuminaChips.NO_COLLECTION, on) end,
                desc = _("A list in this Collections, on Home, with the books that are in no collection. A book leaves it when you add it to one. Off: the list is hidden here. The Library has its own switch in Library > Tabs > Collections."),
            }
        end
        if chip.kind == "folder" or chip.kind == "collection" then
            items[#items + 1] = {
                text = _("Remove chip"), icon = "trash-2.svg", kind = "action",
                desc = (chip.kind == "folder")
                    and _("Takes this folder's chip off the shelves. The folder and its books stay.")
                    or _("Takes this collection's chip off the shelves. The collection and its books stay."),
                callback = function()
                    LuminaEditors.confirm(string.format(_("Remove \"%s\" from the shelves?"), chip.label), _("Remove"), function()
                        LuminaChips.remove(id)
                        self:popView()
                    end)
                end,
            }
        end
        return { title = chip.label, items = items }
    end

    -- Choosing a folder for a new chip. The page id carries the folder path,
    -- so Back goes to the folder above.
    if page_id:sub(1, 13) == "chip_folders:" then
        local path = page_id:sub(14)
        local root = LuminaChips.rootDir()
        local files = {}
        local ok, books = pcall(LuminaLibrary.scan)
        if ok and type(books) == "table" then
            for _i, b in ipairs(books) do
                if b.file then files[#files + 1] = b.file end
            end
        end
        local at_root = (path == root or path == "")
        -- Folders and collections that already have a chip get a tick.
        local has_chip = {}
        for _i, c in ipairs(LuminaChips.list()) do has_chip[c.id] = true end
        local items = {}
        -- From the first page the chips are split in two sections: Folders and
        -- Collections. Inside a folder there are only its folders.
        if at_root then items[#items + 1] = { section = _("Folders") } end
        local n_folders = 0
        for _i, name in ipairs(LuminaChips.subfolders(files, path)) do
            n_folders = n_folders + 1
            items[#items + 1] = {
                text = name, icon = "folder.svg", kind = "submenu",
                target = "chip_folders:" .. path .. "/" .. name,
                added = has_chip["folder:" .. path .. "/" .. name],
            }
        end
        if n_folders == 0 then
            items[#items + 1] = { text = _("No folders here."), kind = "action", disabled = true }
        end
        if at_root then
            items[#items + 1] = { section = _("Collections") }
            local names = LuminaChips.collectionNames()
            for _i, cname in ipairs(names) do
                items[#items + 1] = {
                    text = cname, icon = "book-marked.svg", kind = "action",
                    added = has_chip["collection:" .. cname],
                    desc = _("Adds a chip with this collection's name, showing its books."),
                    callback = function()
                        local ok_add, why = LuminaChips.addCollection(cname)
                        if not ok_add then
                            local msg = (why == "dup") and _("That collection already has a chip.")
                                or string.format(_("Maximum of %d chips on. Turn one off first."), LuminaChips.MAX)
                            Toast.error(msg)
                            return
                        end
                        self:backToShelves()
                    end,
                }
            end
            if #names == 0 then
                items[#items + 1] = { text = _("No collections to add."), kind = "action", disabled = true }
            end
        end
        -- Only once a folder is open: the folder you are in is the one added.
        if not at_root then
            items[#items + 1] = { section = _("This folder") }
            items[#items + 1] = {
                text = _("Add this folder as a chip"), icon = "plus.svg", kind = "action",
                added = has_chip["folder:" .. path],
                desc = _("Adds a chip with this folder's name, showing the books under it."),
                callback = function()
                    local ok_add, why = LuminaChips.add(path)
                    if not ok_add then
                        local msg = (why == "dup") and _("That folder already has a chip.")
                            or string.format(_("Maximum of %d chips on. Turn one off first."), LuminaChips.MAX)
                        Toast.error(msg)
                        return
                    end
                    self:backToShelves()
                end,
            }
        end
        return {
            title = at_root and _("Add a chip") or path:match("([^/]+)$"),
            items = items,
        }
    end

    -- Choice pages: same window, same style, a check on the current option.
    if page_id == "bar_show" then
        return { title = _("What the bar shows"), items = (barShown()) }
    elseif page_id == "bar_action" then
        local options = {}
        for i, c in ipairs(CustomActions.list()) do options[i] = { id = c.id, label = c.name } end
        local now = require("lumina.ui.bar_items").action()
        return radioPage(_("Which action"), options, now and now.id, function(id)
            LuminaPrefs.set("bar_action", id)
            broadcastChange()
        end)
    elseif page_id == "clock_hour" then
        local options = {}
        for i, id in ipairs(LuminaClock.HOURS) do
            local time = LuminaClock.timeText(nil, id)
            options[i] = { id = id, label = id == "auto" and string.format(_("As in KOReader (%s)"), time) or time }
        end
        return radioPage(_("Time format"), options, LuminaClock.hour(), function(id)
            LuminaPrefs.set("clock_hour", id)
            broadcastChange()
        end)
    elseif page_id == "clock_date" then
        local options = {}
        for i, id in ipairs(LuminaClock.DATES) do options[i] = { id = id, label = LuminaClock.dateText(id) } end
        return radioPage(_("Date format"), options, LuminaClock.dateId(), function(id)
            LuminaPrefs.set("clock_date", id)
            broadcastChange()
        end)
    elseif page_id == "clock_layout" then
        -- Each option is drawn as it would look now, so there is nothing to
        -- translate; the custom one has no preview of its own (see its row).
        local options = {}
        for _i, id in ipairs(LuminaClock.LAYOUTS) do
            options[#options + 1] = {
                id = id,
                label = (id == "custom") and _("Custom pattern") or LuminaClock.preview(id),
            }
        end
        local page = radioPage(_("Time and date"), options, LuminaClock.layout(), function(id)
            LuminaPrefs.set("clock_layout", id)
            broadcastChange()
            -- Choosing the custom pattern opens its page, with the codes listed.
            if id == "custom" then UIManager:nextTick(function() self:pushView("clock_pattern") end) end
        end)
        page.items[#page.items + 1] = { section = _("Format and place") }
        if LuminaClock.hasTime() then
            page.items[#page.items + 1] = {
                text = _("Time format"), icon = "clock.svg", kind = "submenu", target = "clock_hour", value = LuminaClock.timeText(),
            }
        end
        if LuminaClock.hasDate() then
            page.items[#page.items + 1] = {
                text = _("Date format"), icon = "calendar.svg", kind = "submenu", target = "clock_date", value = LuminaClock.dateText(),
            }
        end
        page.items[#page.items + 1] = lookRow("clock_place")
        if LuminaClock.layout() == "custom" then
            page.items[#page.items + 1] = { section = _("Pattern") }
            page.items[#page.items + 1] = {
                text = _("Custom pattern"), icon = "pencil.svg", kind = "submenu", target = "clock_pattern",
                value = LuminaClock.customPattern(),
                desc = _("Write what the clock shows, or go back to the default pattern."),
            }
        end
        return page
    elseif page_id == "clock_pattern" then
        local pattern = LuminaClock.customPattern()
        local items = {
            {
                text = _("Edit pattern"), icon = "pencil.svg", kind = "action",
                value = pattern,
                desc = _("Write the pattern with the codes below. Any other text stays as written."),
                callback = function() self:editClockPattern() end,
            },
            {
                text = _("Reset to default"), icon = "undo.svg", kind = "action",
                disabled = (pattern == LuminaClock.DEFAULT_PATTERN),
                desc = string.format(_("Goes back to the default pattern: %s"), LuminaClock.DEFAULT_PATTERN),
                callback = function()
                    LuminaPrefs.set("clock_pattern", nil)
                    broadcastChange()
                    Toast.show(LuminaClock.preview("custom"))
                    done()
                end,
            },
            { section = _("Codes: other text stays as written") },
        }
        for _i, code in ipairs(patternCodes()) do
            -- No callback: a row to read. The value is what the code gives now.
            items[#items + 1] = {
                text = code[1] .. "   " .. code[2], kind = "action",
                value = (code[1] ~= "%n") and LuminaClock.expand(code[1]) or nil,
            }
        end
        return { title = _("Custom pattern"), items = items }
    elseif page_id == "update_channel" then
        local Update = require("lumina.ui.update")
        local items = {}
        for _i, o in ipairs({
            { "stable", _("Stable"), _("The published versions. The one for every day") },
            { "beta", _("Beta"), _("The next version, still being tried out") },
        }) do
            items[#items + 1] = {
                text = o[2], sub = o[3], kind = "radio", stay = true, checked = o[1] == Update.channel(),
                on_pick = function() Update.choose(o[1], done) end,
            }
        end
        items[#items + 1] = { kind = "note", text = string.format(_("You have version %s. Choosing a channel downloads nothing: that is done by Check for updates."), Update.version()) }
        return { title = _("Update channel"), items = items }
    elseif page_id == "stable_pages" then
        local SP = require("lumina.data.stable_pages")
        local own, effective = SP.ownChoice(), SP.globalMode()
        local function finish(save)
            save()
            -- the book that is open (parked under Lumina) does not load again: it gets it now
            pcall(function() SP.applyOpen() end)
            done()
        end
        local function pick(id)
            -- a tap on the option with the dot takes the choice away: Lumina follows KOReader's switch again
            if id == own then return finish(function() SP.clearGlobalMode() end) end
            -- from "no stable pages" to some, every book is numbered differently: say so first
            if effective ~= "off" or id == "off" then
                return finish(function() SP.setGlobalMode(id) end)
            end
            require("lumina.ui.confirm_sheet").show{
                title = _("Stable pages in all books"),
                message = _("Every book you open will show stable pages: the page numbers and the total no longer change with the font size. Books you are already reading may show a different page number and total. Nothing is deleted. To change one book, use Edit > More options."),
                confirm_text = _("Turn on"),
                on_confirm = function() finish(function() SP.setGlobalMode(id) end) end,
            }
        end
        local items = {
            { kind = "note", text = _("Page numbers that stay the same whatever the font size, as in a printed book.") },
            { kind = "note", text = _("Bold: in use now. Dot: your choice, for all books; tap it again to follow KOReader's setting.") },
        }
        local options = {
            { id = "off", label = _("Off") },
            { id = "koreader", label = _("KOReader numbering") },
            { id = "metadata", label = _("Metadata page count (or KOReader's)") },
        }
        for _i, opt in ipairs(options) do
            items[#items + 1] = {
                text = opt.label, kind = "radio",
                dot = (own == opt.id), bold = (effective == opt.id),
                on_pick = function() pick(opt.id) end,
            }
        end
        return { title = _("Stable pages"), items = items }
    elseif page_id == "home_top" then
        local list = LuminaPrefs.homeTopList()
        local layout = LuminaPrefs.topLayout()
        local items = {
            {
                text = _("Show the top of Home"), icon = "home.svg", kind = "toggle", setting = "home_top_show", default = true,
                desc = _("The grey block over the shelves. Off: the shelves take the whole screen."),
            },
        }
        if LuminaPrefs.get("home_top_show") == false then
            items[2] = { kind = "note", text = _("The shelves take the whole screen.") }
            return { title = _("Top of Home"), items = items }
        end
        -- Only the choices that change something: the ones of the views that are on. The card of the current
        -- book has other shapes when it is alone, and the compact one has its own button; in one line every
        -- view has a drawing of its own.
        local looks, on, count = { "home_top_layout" }, {}, 0
        for _i, entry in ipairs(list) do
            on[entry.id] = entry.enabled
            count = count + (entry.enabled and 1 or 0)
        end
        local drawn = {}      -- (the views with more than one drawing)
        for _i, id in ipairs({ "goal", "quote", "week", "calendar", "clock" }) do
            if on[id] then drawn[#drawn + 1] = id .. "_look" end
        end
        if layout ~= "strip" and (count > 1 or #drawn > 0) then looks[2] = "top_look" end
        if layout == "one" and on.current then
            looks[#looks + 1] = "current_layout"
            if LuminaPrefs.choice("current_layout") ~= "compact" then looks[#looks + 1] = "current_buttons" end
        end
        if layout ~= "strip" and LuminaPrefs.choice("top_look") == "classic" then
            for _i, name in ipairs(drawn) do looks[#looks + 1] = name end
        end
        for _i, name in ipairs(looks) do
            items[#items + 1] = lookRow(name)
        end
        items[#items + 1] = { section = _("Views") }
        items[#items + 1] = {
            kind = "note",
            text = layout == "one" and _("Turn on the views you want and put them in order. The first one is shown when Home opens; swipe it or tap its arrows to switch.")
                or layout == "pair" and _("Turn on the views you want and put them in order: they are shown two by two.")
                or layout == "lead" and _("Turn on the views you want and put them in order: they are shown three by three, and the first of each three is the large one.")
                or layout == "trio" and _("Turn on the views you want and put them in order: they are shown three by three.")
                or layout == "quad" and _("Turn on the views you want and put them in order: they are shown four by four.")
                or _("Turn on the views you want and put them in order: the line shows the first two."),
        }
        for i, entry in ipairs(list) do
            items[#items + 1] = {
                kind = "chip", source = "home_top", chip_id = entry.id,
                text = HOME_TOP_LABELS[entry.id] or entry.id, icon = HOME_TOP_ICONS[entry.id],
                enabled = entry.enabled, has_page = false,
                can_up = (i > 1), can_down = (i < #list),
            }
            if entry.id == "series" and entry.enabled then
                for _j, o in ipairs({ { "volumes", _("Other books in the series"), "book-copy" }, { "next", _("Next volume"), "arrow-right" } }) do
                    items[#items + 1] = {
                        text = o[2], icon = o[3] .. ".svg", kind = "toggle", under = true,
                        get = function() return LuminaPrefs.choice("series_card") == o[1] end,
                        set = function(yes)
                            LuminaPrefs.setSeriesCard(o[1], yes)
                            broadcastChange()
                        end,
                    }
                end
            elseif entry.id == "current" and entry.enabled and layout ~= "strip" then
                items[#items + 1] = {
                    text = _("Show the last three"), icon = "history.svg", kind = "toggle", setting = "current_recent", default = false, under = true,
                }
                if LuminaPrefs.recentLook() then
                    local row = lookRow("recent_look")
                    row.under = true
                    items[#items + 1] = row
                end
            elseif entry.id == "clock" and entry.enabled then
                items[#items + 1] = { text = _("Line from a book"), sub = _("One that mentions the time. Only in English"), icon = "book-open-text.svg", kind = "toggle", setting = "clock_quote", default = false, under = true }
            elseif entry.id == "actions" and entry.enabled then
                items[#items + 1] = topActionsRow(true)
            end
        end
        -- (what needs saying about a view, only while it is on)
        if on.current and layout ~= "strip" and LuminaPrefs.recentLook() then
            items[#items + 1] = {
                kind = "note", lines = 3,
                text = LuminaPrefs.recentLook() == "swipe"
                    and _("Swipe the card of the current book to see the two you opened before it; after the last one it starts again. To see another card, tap the marks of the cards. Finished books are left out.")
                    or _("The card of the current book also has the covers of the two you opened before it: tap one to open it. Finished books are left out."),
            }
        end
        if on.actions then
            items[#items + 1] = {
                kind = "note", lines = 3,
                text = layout == "strip" and _("The Actions card does not show in one line: its buttons need the height of a card.")
                    or _("The Actions card has up to 10 buttons when it is alone and 6 beside another card. With three or four cards at a time it has only icons: up to 6 in a narrow place and 3 in a low one."),
            }
        end
        if on.quote then
            items[#items + 1] = {
                kind = "note", lines = 3,
                text = _("The highlight of the day shows when a book you have opened has a highlighted sentence."),
            }
        end
        if on.series then
            items[#items + 1] = {
                kind = "note", lines = 3,
                text = _("Series and next book shows while you are reading a series with more than one volume in your library. In the last volume there is no next one: it shows the covers of the series."),
            }
        end
        return { title = _("Top of Home"), items = items }
    elseif page_id:sub(1, 5) == "look:" then
        local name = page_id:sub(6)
        local look, items = LOOKS[name], {}
        local note = look.note
        if name == "home_top_layout" and LuminaPrefs.choice("top_look") ~= "fresh" then      -- (see LuminaPrefs.topLayout)
            local fits = { title = look.title }
            for _i, o in ipairs(look) do if LuminaPrefs.TOP_EACH[o[1]] <= 2 then fits[#fits + 1] = o end end
            look, note = fits, _("With three or four views at a time the cards need their new design: choose it in Card design.")
        elseif name == "current_buttons" and lookNow(name) ~= LuminaPrefs.choice(name) then      -- (see LuminaPrefs.currentButtons)
            look = { title = look.title, card = look.card, look[2], look[3] }
            note = _("With the last three books in sight on the card there is no room for the three buttons.")
        end
        for _i, o in ipairs(look) do
            local id = o[1]
            items[#items + 1] = {
                text = o[2], sub = o[3], kind = "radio", stay = true, checked = id == lookNow(name),
                thumb = look.case and function(w, h) return require("lumina.ui.case_card").thumb(id, w, h) end
                    or look.foot and function(w, h) return require("lumina.ui.group_foot").thumb(id, w, h) end
                    or look.ground and function(w, h) return require("lumina.ui.group_foot").thumb(LuminaPrefs.choice("group_foot"), w, h, id) end
                    or function(w, h) return require("lumina.ui.home_thumb").of(id == "off" and "no_" .. name or id, w, h) end,
                thumb_w = look.card and 72 or 48, thumb_h = look.card and 48 or 64,
                on_pick = function()
                    if name == "home_top_layout" then
                        local also = LuminaPrefs.setHomeTopLayout(id)
                        if also then
                            for i, view in ipairs(also) do also[i] = HOME_TOP_LABELS[view] end
                            Toast.show(string.format(_("Also turned on: %s"), table.concat(also, ", ")))
                        end
                    elseif name == "library_folders" then
                        if LuminaTabs.setFolders(id) then
                            Toast.show(string.format(_("Also turned on: %s"), _("Folders")))
                        end
                    elseif name == "home_folders" then
                        if LuminaTabs.setHome(id) then
                            Toast.show(string.format(_("Also turned on: %s"), _("Folders in the Library")))
                        end
                    else
                        if SWITCHES[name] then LuminaPrefs.set(SWITCHES[name], id ~= "off") end
                        if id ~= "off" then LuminaPrefs.set(name, id) end
                    end
                    if name == "clock_place" or name == "bar_icons" then broadcastChange() end
                    self:refresh()
                end,
            }
        end
        if note then items[#items + 1] = { kind = "note", text = note } end
        return { title = look.title, items = items }
    elseif page_id == "sleep_screen" then
        local items = {}
        local current = LuminaPrefs.get("sleep_screen")
        for _i, o in ipairs({
            { "cover", _("The cover of your book and how much is left") },
            { "quote", _("A sentence you highlighted") },
            { "reading", _("The month, the days in a row and your book") },
            { "rotate", _("A different one each time it sleeps") },
            { "koreader", _("As it is now, with KOReader's options") },
        }) do
            local id = o[1]
            items[#items + 1] = {
                text = SLEEP_LABELS[id], sub = o[2], kind = "radio", stay = true, checked = id == current,
                thumb = function(w, h) return require("lumina.ui.sleep_screen").thumb(id, w, h) end,
                thumb_w = 52, thumb_h = 62,
                on_pick = function()
                    LuminaPrefs.set("sleep_screen", id)
                    done()
                end,
            }
        end
        if current ~= "koreader" then
            items[#items + 1] = { section = _("What to show") }
            items[#items + 1] = { text = _("Battery"), icon = "battery-medium.svg", kind = "toggle", setting = "sleep_battery", default = true }
            items[#items + 1] = { text = _("Percentage read"), icon = "percent.svg", kind = "toggle", setting = "sleep_percent", default = true }
            items[#items + 1] = { text = _("How long is left"), icon = "hourglass.svg", kind = "toggle", setting = "sleep_time_left", default = true }
        end
        return { title = _("Sleep screen"), items = items }
    elseif page_id == "battery" then
        return radioPage(_("Battery"), {
            { id = "fill", label = BATTERY_LABELS.fill },
            { id = "percent", label = BATTERY_LABELS.percent },
        }, LuminaPrefs.get("battery") or "fill", function(id)
            LuminaPrefs.set("battery", id)
            broadcastChange()
        end)
    elseif page_id == "home_grid" or page_id == "library_grid" then
        return self:gridPage(page_id)
    elseif page_id == "home_grid_custom" or page_id == "library_grid_custom" then
        return self:customGridPage((page_id:gsub("_custom$", "")))
    end

    -- Fonts: the two fonts (opened from Bars and fonts), and one choice page for each.
    if page_id == "fonts" then
        return {
            title = _("Fonts"),
            items = {
                { kind = "note", text = _("Primary: most of the text. Secondary: the details, like notes, values and section headings.") },
                {
                    text = _("Primary font"), font_role = "primary", kind = "submenu", target = "font_primary",
                    value = LuminaFonts.name("primary"),
                    desc = _("Most of the text: titles, rows, menus, buttons, tabs, chips, names and the status bar."),
                },
                {
                    text = _("Secondary font"), font_role = "secondary", kind = "submenu", target = "font_secondary",
                    value = LuminaFonts.name("secondary"),
                    desc = _("The details: authors, book counts, section headings, notes, hints, values and counters."),
                },
                {
                    text = _("Reset fonts"), icon = "undo.svg", kind = "action",
                    disabled = not (LuminaFonts.chosen("primary") or LuminaFonts.chosen("secondary")),
                    desc = _("Both fonts go back to KOReader's font."),
                    callback = function()
                        LuminaFonts.reset()
                        broadcastChange()
                        done()
                    end,
                },
            },
        }
    elseif page_id == "font_primary" or page_id == "font_secondary" then
        -- One row per font, each written in its own font. The first is KOReader's.
        local role = (page_id == "font_primary") and "primary" or "secondary"
        local current = LuminaFonts.chosen(role)
        local items = {
            {
                text = _("KOReader font"), kind = "radio", checked = (current == nil), system_font = true,
                on_pick = function() LuminaFonts.set(role, nil) broadcastChange() end,
            },
        }
        local found = (current == nil)
        for _i, f in ipairs(LuminaFonts.list()) do
            if f.path == current then found = true end
            items[#items + 1] = {
                text = f.label, kind = "radio", checked = (f.path == current), font = f.path,
                on_pick = function() LuminaFonts.set(role, f.path) broadcastChange() end,
            }
        end
        -- The chosen font is no longer in the list (the file was removed): still shown, checked.
        if not found then
            table.insert(items, 2, {
                text = LuminaFonts.name(role), kind = "radio", checked = true,
                on_pick = function() end,
            })
        end
        return {
            title = (role == "primary") and _("Primary font") or _("Secondary font"),
            items = items,
        }
    end

    -- Unknown page: an empty one, never a crash.
    return { title = _("Settings"), items = {} }
end

---------------------------------------------------------------------------
-- Restart and exit Lumina
---------------------------------------------------------------------------

-- Closes this window without the refresh of onClose (used when Lumina is
-- about to go away).
function LuminaSettings:closeAll()
    self.closed = true
    UIManager:close(self)
    closeLuminaScreens()
end

function LuminaSettings:exitLumina()
    self:closeAll()
end

-- Restarts Lumina inside KOReader: closes it, forgets every loaded Lumina
-- module (so the code and its caches are read again from disk) and opens
-- Home fresh. KOReader itself keeps running.
function LuminaSettings:restartLumina()
    self:closeAll()
    for name in pairs(package.loaded) do
        if name:match("^lumina%.") then package.loaded[name] = nil end
    end
    UIManager:nextTick(function()
        local ok, err = pcall(function() require("lumina.ui.router").show("home") end)
        if not ok then
            Toast.error(_("Lumina failed to restart.") .. "\n" .. tostring(err))
        end
    end)
end

---------------------------------------------------------------------------
-- Navigation
---------------------------------------------------------------------------

function LuminaSettings:pushView(target)
    table.insert(self.history, self.current_view)
    self.current_view = target
    self.page = 1
    self:refresh()
end

-- Back one level; with no history left it closes the window.
function LuminaSettings:popView()
    if #self.history > 0 then
        self.current_view = table.remove(self.history)
        self.page = 1
        self:refresh()
    else
        self:onClose()
    end
end

-- Leaves the folder picker, however deep it went, and lands on the tabs of Home.
function LuminaSettings:backToShelves()
    while self.current_view:sub(1, 13) == "chip_folders:" and #self.history > 0 do
        self.current_view = table.remove(self.history)
    end
    self.page = 1
    self:refresh()
end

---------------------------------------------------------------------------
-- Layout
---------------------------------------------------------------------------

local function scale(px) return Screen:scaleBySize(px) end

local function rowHeight() return scale(64) end
local function sectionHeight() return scale(44) end

-- A note holds two lines of small text, or item.lines when it says so.
local function noteHeight(item)
    local lines = math.max(2, (item and item.lines) or 2)
    return scale(64 + 28 * (lines - 2))
end

local function itemHeight(item)
    if item.section then return sectionHeight() end
    if item.kind == "note" then return noteHeight(item) end
    if item.kind == "panel" then return item.h end
    if item.sub and item.kind == "radio" then return scale(76) end
    return item.tight or rowHeight()
end

-- First item of every page. A section heading never ends a page, and the rows that belong to the one over them (under) are in
-- the same one.
local function paginate(items, max_h)
    local starts = { 1 }
    local used, i = 0, 1
    while i <= #items do
        local h = itemHeight(items[i])
        local need = h
        if items[i].section and items[i + 1] then need = need + itemHeight(items[i + 1]) end
        local j = i + 1
        while not items[i].under and items[j] and items[j].under do
            need, j = need + itemHeight(items[j]), j + 1
        end
        if used > 0 and used + need > max_h then
            starts[#starts + 1] = i
            used = 0
        else
            used = used + h
            i = i + 1
        end
    end
    return starts
end

-- A chip row: a grip on the left (hold the row and drag it to put it elsewhere),
-- the name, and the switch (on / off) on the right. The taps are split up by
-- chipZones(); the grip itself has no tap: the drag starts with a hold, anywhere
-- on the row.
local function chipGeometry(w)
    local grip_w = scale(48)
    local tog_w  = scale(56)
    return grip_w, tog_w
end

-- Tap zones of a chip row, relative to the row's left edge.
local function chipZones(w)
    local grip_w, tog_w = chipGeometry(w)
    return {
        grip   = { x = 0, w = grip_w },
        text   = { x = grip_w, w = w - grip_w - tog_w },
        toggle = { x = w - tog_w, w = tog_w },
    }
end

local function buildChipRow(item, w)
    local row_h = rowHeight()
    local grip_w, tog_w = chipGeometry(w)
    local is_on = item.enabled
    local color = is_on and Blitbuffer.COLOR_BLACK or Blitbuffer.COLOR_DARK_GRAY

    local switch = LuminaWidgets.switch(is_on)
    -- The grip: six dots. Black while the row is being dragged, gray otherwise. None on a row
    -- that is alone in its list: it has nowhere to go.
    local grip_sz = scale(22)
    local movable = item.can_up or item.can_down or item.dragging
    local grip = not movable and HorizontalSpan:new{ width = 0 } or loadSvg("grip-vertical.svg", grip_sz,
        item.dragging and Blitbuffer.COLOR_BLACK or Blitbuffer.COLOR_DARK_GRAY)
    if not grip then
        grip = TextWidget:new{
            text = "\u{2261}", face = Font:getFace("cfont", scale(24)), bold = true,
            fgcolor = Blitbuffer.COLOR_DARK_GRAY,
        }
    end
    local chev_sz = scale(18)
    -- What it is, when the row has an icon: grey while it is off.
    local icon_sz, icon_gap = scale(22), scale(14)
    local icon = item.icon and loadSvg(item.icon .. ".svg", icon_sz) or nil
    if icon and not is_on then icon = LuminaWidgets.faded(icon) end
    local name = TextWidget:new{
        text = item.text, face = LuminaWidgets.face(18),
        fgcolor = color, max_width = w - grip_w - tog_w - chev_sz - scale(16) - (icon and icon_sz + icon_gap or 0),
        truncate_with_ellipsis = true,
    }
    -- A small, soft chevron right after the name: the chip opens its own options.
    -- (a Library tab without options of its own has no chevron)
    local chevron = (item.has_page ~= false) and loadSvg("chevron-right.svg", chev_sz, Blitbuffer.COLOR_DARK_GRAY) or nil

    local group = OverlapGroup:new{
        dimen = Geom:new{ w = w, h = row_h },
        LeftContainer:new{
            dimen = Geom:new{ w = w, h = row_h },
            HorizontalGroup:new{
                CenterContainer:new{ dimen = Geom:new{ w = grip_w, h = row_h }, grip },
                HorizontalGroup:new{
                    align = "center",
                    icon or HorizontalSpan:new{ width = 0 },
                    HorizontalSpan:new{ width = icon and icon_gap or 0 },
                    name,
                    chevron and HorizontalSpan:new{ width = scale(8) } or HorizontalSpan:new{ width = 0 },
                    chevron or HorizontalSpan:new{ width = 0 },
                },
            },
        },
        -- The switch sits flush with the right edge, like the switches of other rows.
        RightContainer:new{ dimen = Geom:new{ w = w, h = row_h }, switch },
    }
    local row = LuminaWidgets.fixed(w, row_h, group)
    if item.dragging then
        -- The row being dragged: a light background, so it can be followed as the
        -- rows move around it.
        return LuminaWidgets.fixed(w, row_h, FrameContainer:new{
            bordersize = 0, padding = 0, margin = 0,
            background = Blitbuffer.Color8(0xE4), radius = scale(10),
            row,
        })
    end
    return row
end

-- The face of a row's label. A row of a font list is written in its own font,
-- so the choice can be seen before it is made.
local function rowFace(item)
    local face
    if item.font then face = LuminaFonts.faceForPath(item.font, 18) end
    if not face and item.system_font then face = LuminaFonts.systemFace(18) end
    return face or LuminaWidgets.face(18)
end

-- One row, exactly w x row_h. With item.sub (a taller row) a second line, small, under the name.
local function buildRow(item, w)
    local row_h    = itemHeight(item)
    local icon_sz  = scale(26)
    local icon_gap = scale(18)
    local gap      = scale(12)
    local chev_sz  = scale(22)
    local color    = item.disabled and Blitbuffer.COLOR_DARK_GRAY or Blitbuffer.COLOR_BLACK

    -- Right side: value text, then a chevron (submenu), the switch
    -- (toggle) or a check (radio).
    local right = HorizontalGroup:new{}
    local right_w = 0
    local function addRight(widget, width, spaced)
        if spaced and #right > 0 then
            right[#right + 1] = HorizontalSpan:new{ width = gap }
            right_w = right_w + gap
        end
        right[#right + 1] = widget
        right_w = right_w + width
    end
    if item.value and item.kind ~= "toggle" then
        local value = TextWidget:new{
            text = item.value,
            face = item.font_role and LuminaFonts.face(item.font_role, 16) or LuminaWidgets.secondaryFace(16),
            fgcolor = LuminaWidgets.subtitleColor(),
            max_width = math.floor(w * 0.34),
        }
        addRight(value, value:getSize().w)
    end
    if item.kind == "action" and item.checked then
        local check = loadSvg("check.svg", chev_sz, color)
        if check then addRight(check, chev_sz, true) end
    end
    if item.kind == "submenu" or (item.kind == "action" and item.chevron) then
        local chevron = loadSvg("chevron-right.svg", chev_sz, color)
        if chevron then addRight(chevron, chev_sz, true) end
    elseif item.kind == "toggle" then
        local on
        if item.get then
            on = item.get()
        else
            on = LuminaPrefs.get(item.setting)
            if on == nil then on = item.default end
        end
        local switch, switch_w = LuminaWidgets.switch(on, item.disabled)
        addRight(switch, switch_w, true)
    elseif item.kind == "radio" and item.dot ~= nil then
        -- Squares, as in Book settings: a dot marks the choice made, bold marks what is in use.
        local mark = loadSvg(item.dot and "square-dot.svg" or "square.svg", chev_sz, color)
        if mark then addRight(mark, chev_sz, true) end
    elseif item.kind == "radio" and item.checked then
        local check = loadSvg("check.svg", chev_sz, color)
        if check then addRight(check, chev_sz, true) end
    end

    -- Left side: icon (blank space when the file is missing, so the labels
    -- stay aligned; radio rows have no icon) and the label.
    local left = HorizontalGroup:new{}
    local lead_w = 0
    if item.under then      -- (a choice of the chip row over it: in from its name)
        lead_w = chipGeometry(w) + scale(36)
        left[1] = HorizontalSpan:new{ width = lead_w }
    end
    if item.font_role then
        -- A font row: "Aa" written in that font instead of an icon.
        local aa = TextWidget:new{ text = "Aa", face = LuminaFonts.face(item.font_role, 19), fgcolor = color }
        local aa_w = aa:getSize().w
        left[#left + 1] = aa
        left[#left + 1] = HorizontalSpan:new{ width = icon_gap + math.max(0, icon_sz - aa_w) }
        lead_w = math.max(icon_sz, aa_w) + icon_gap
    elseif item.kind ~= "radio" and not item.no_icon then
        left[#left + 1] = loadSvg(item.icon, icon_sz, color) or HorizontalSpan:new{ width = icon_sz }
        left[#left + 1] = HorizontalSpan:new{ width = icon_gap }
        lead_w = lead_w + icon_sz + icon_gap
    end
    if item.thumb then
        -- a drawing of what the row stands for (the grids of Covers per page, the sleep screens)
        local thumb_w, thumb_h = scale(item.thumb_w or 62), scale(item.thumb_h or 48)
        left[#left + 1] = item.thumb(thumb_w, thumb_h)
        left[#left + 1] = HorizontalSpan:new{ width = icon_gap }
        lead_w = lead_w + thumb_w + icon_gap
    end
    local text_w = w - lead_w - (right_w > 0 and right_w + gap or 0)
    -- A small grey tick right after the name: that folder / collection
    -- already has a chip.
    local tick, tick_w
    if item.added then
        tick = TextWidget:new{
            text = "✓", face = Font:getFace("cfont", scale(15)),
            fgcolor = item.disabled and Blitbuffer.COLOR_DARK_GRAY or LuminaWidgets.subtitleColor(),
        }
        tick_w = tick:getSize().w + scale(6)
        text_w = text_w - tick_w
    end
    local name = TextWidget:new{
        text = item.text, face = rowFace(item),
        bold = item.bold or false, fgcolor = color, max_width = text_w,
    }
    if item.sub then
        name = VerticalGroup:new{
            align = "left", name,
            TextWidget:new{
                text = item.sub, face = LuminaWidgets.secondaryFace(14),
                fgcolor = LuminaWidgets.subtitleColor(), max_width = text_w,
            },
        }
    end
    left[#left + 1] = name
    if tick then
        left[#left + 1] = HorizontalSpan:new{ width = scale(6) }
        left[#left + 1] = tick
    end

    local group = OverlapGroup:new{
        dimen = Geom:new{ w = w, h = row_h },
        LeftContainer:new{ dimen = Geom:new{ w = w, h = row_h }, left },
    }
    if #right > 0 then
        group[#group + 1] = RightContainer:new{ dimen = Geom:new{ w = w, h = row_h }, right }
    end
    -- A thin light gray line along the bottom of the row (KOReader's menus mark the end
    -- of a group of rows this way).
    if item.separator then
        local line_h = math.max(1, scale(1))
        local line = LineWidget:new{
            dimen = Geom:new{ w = w, h = line_h },
            background = Blitbuffer.COLOR_LIGHT_GRAY,
        }
        line.overlap_offset = { 0, row_h - line_h }
        group[#group + 1] = line
    end
    return LuminaWidgets.fixed(w, row_h, group)
end

local function buildSection(item, w)
    local h = sectionHeight()
    return LuminaWidgets.fixed(w, h, LeftContainer:new{
        dimen = Geom:new{ w = w, h = h },
        TextWidget:new{
            text = item.section, face = LuminaWidgets.secondaryFace(14),
            fgcolor = LuminaWidgets.subtitleColor(), max_width = w,
        },
    })
end

-- A short explanation under a section heading: gray, two lines at most (cut
-- with "…" beyond that), no icon and nothing to tap.
local function buildNote(item, w)
    local h = noteHeight(item)
    return LuminaWidgets.fixed(w, h, LeftContainer:new{
        dimen = Geom:new{ w = w, h = h },
        TextBoxWidget:new{
            text = item.text, face = LuminaWidgets.secondaryFace(15),
            fgcolor = LuminaWidgets.subtitleColor(),
            width = w, height = h - scale(8),
            height_adjust = true, height_overflow_show_ellipsis = true,
        },
    })
end

function LuminaSettings:build()
    local W, H = self.dimen.w, self.dimen.h
    local bar       = LuminaMetrics.statusBar()
    local margin    = bar.margin
    local content_w = W - 2 * margin
    local header_h  = scale(64)
    local line_h    = scale(3)
    local back_sz   = scale(28)
    local close_sz  = scale(26)
    local bar_w     = scale(24)
    local bar_gap   = scale(12)

    local data  = self:getPageDefinition(self.current_view)
    local items = data.items or {}
    local has_back = #self.history > 0

    -- Screen y where the rows start, and the room they have.
    local top_margin = bar.top
    local head_y     = bar.bottom
    local rows_top   = head_y + header_h + line_h
    local max_h      = H - rows_top - margin

    -- Pages. With one page the rows use the full width; with more, the
    -- page bar takes the right edge. (A panel takes what the rows of its page leave.)
    local rest = max_h
    for _i, item in ipairs(items) do
        if item.kind ~= "panel" then rest = rest - itemHeight(item) end
    end
    for _i, item in ipairs(items) do
        if item.kind == "panel" then item.h = math.max(1, rest) end
    end
    -- (the rows of the main screen get a little closer when that is all it takes to have them on one page)
    if self.current_view == "root" and rest < 0 and max_h / #items >= scale(56) then
        for _i, item in ipairs(items) do item.tight = math.floor(max_h / #items) end
    end
    self.page_starts = paginate(items, max_h)
    local list_w = content_w
    if #self.page_starts > 1 then list_w = content_w - bar_w - bar_gap end
    self.pages = #self.page_starts
    self.page = math.max(1, math.min(self.page or 1, self.pages))

    local first = self.page_starts[self.page]
    local last = (self.page_starts[self.page + 1] or (#items + 1)) - 1

    local list = VerticalGroup:new{ align = "left" }
    local hits = {}
    local chip_rows = {}   -- the chip rows of this page, to find the one a drag is over
    local cy = rows_top
    for i = first, last do
        local item = items[i]
        if item.section then
            list[#list + 1] = buildSection(item, list_w)
            cy = cy + sectionHeight()
        elseif item.kind == "note" then
            list[#list + 1] = buildNote(item, list_w)
            cy = cy + noteHeight(item)
        elseif item.kind == "panel" then
            -- It draws itself and says where its buttons are.
            local widget, zones = item.build(list_w, item.h)
            list[#list + 1] = widget
            for _j, z in ipairs(zones) do
                hits[#hits + 1] = {
                    rect = Geom:new{ x = margin + z.x, y = cy + z.y, w = z.w, h = z.h },
                    item = { kind = "action", callback = z.run },
                }
            end
            cy = cy + item.h
        else
            if item.kind == "chip" then
                item.dragging = self:isDragged(item)
                list[#list + 1] = buildChipRow(item, list_w)
                chip_rows[#chip_rows + 1] = { item = item, y = cy, h = itemHeight(item) }
                local z = chipZones(list_w)
                for zone_name, zr in pairs(z) do
                    hits[#hits + 1] = {
                        rect = Geom:new{ x = margin + zr.x, y = cy, w = zr.w, h = itemHeight(item) },
                        item = item, zone = zone_name,
                    }
                end
            else
                list[#list + 1] = buildRow(item, list_w)
                local over = item.under and chip_rows[#chip_rows]
                if over then over.h = over.h + itemHeight(item) end
            end
            if item.kind ~= "chip" and not item.disabled then
                hits[#hits + 1] = {
                    rect = Geom:new{ x = 0, y = cy, w = margin + list_w, h = itemHeight(item) },
                    item = item,
                }
            end
            cy = cy + itemHeight(item)
        end
    end
    self.hits = hits
    self.chip_rows = chip_rows
    -- the part of the screen the rows use: what a drag redraws
    self.list_rect = Geom:new{ x = 0, y = rows_top, w = W, h = max_h }

    self.bar = { w = bar_w, h = max_h, page = self.page, pages = self.pages, arrow = scale(22) }
    self.bar_rect = Geom:new{ x = margin + list_w, y = rows_top, w = bar_w + bar_gap + margin, h = max_h }

    -- Header: [back] title ........ [X]
    local close_hit = scale(64)
    self.close_rect = Geom:new{ x = W - margin - close_hit, y = head_y, w = close_hit + margin, h = header_h }
    -- The whole title line goes back (everything left of the X), not only the arrow.
    self.back_rect = has_back and Geom:new{ x = 0, y = head_y, w = self.close_rect.x, h = header_h } or nil

    local title_group = HorizontalGroup:new{}
    if has_back then
        title_group[#title_group + 1] = loadSvg("chevron-left.svg", back_sz)
            or TextWidget:new{ text = "‹", face = LuminaWidgets.face(30) }
        title_group[#title_group + 1] = HorizontalSpan:new{ width = scale(12) }
    end
    -- A page about one action shows the action's icon left of its name.
    local title_icon = data.title_icon and loadSvg(data.title_icon, scale(32)) or nil
    local title_room = content_w - close_sz - scale(80)
    if title_icon then
        title_group[#title_group + 1] = title_icon
        title_group[#title_group + 1] = HorizontalSpan:new{ width = scale(14) }
        title_room = title_room - scale(32) - scale(14)
    end
    title_group[#title_group + 1] = TextWidget:new{
        text = data.title or _("Settings"), face = LuminaWidgets.titleFace(24), bold = true,
        max_width = title_room,
    }
    local header = OverlapGroup:new{
        dimen = Geom:new{ w = content_w, h = header_h },
        LeftContainer:new{ dimen = Geom:new{ w = content_w, h = header_h }, title_group },
        RightContainer:new{
            dimen = Geom:new{ w = content_w, h = header_h },
            LuminaWidgets.icon("close", close_sz),
        },
    }

    -- Status bar and header keep the side margin; the divider below them runs
    -- edge to edge; the rows start at the side margin again.
    local top = FrameContainer:new{
        bordersize = 0, padding = 0,
        padding_top = top_margin, padding_left = margin, padding_right = margin,
        VerticalGroup:new{ align = "left", self.status_bar, header },
    }
    local divider = LineWidget:new{
        dimen = Geom:new{ w = W, h = line_h },
        background = Blitbuffer.COLOR_LIGHT_GRAY,
    }
    local rows = FrameContainer:new{
        bordersize = 0, padding = 0, padding_left = margin,
        self.pages > 1 and HorizontalGroup:new{
            align = "top",
            LuminaWidgets.fixed(list_w, max_h, list),
            HorizontalSpan:new{ width = bar_gap },
            LuminaWidgets.pageBar(self.bar),
        } or LuminaWidgets.fixed(list_w, max_h, list),
    }

    -- Plain white, edge to edge: no border, radius or shadow.
    return FrameContainer:new{
        width = W, height = H,
        bordersize = 0, padding = 0, margin = 0,
        background = Blitbuffer.COLOR_WHITE,
        VerticalGroup:new{ align = "left", top, divider, rows },
    }
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

function LuminaSettings:goToPage(page)
    page = math.max(1, math.min(self.pages or 1, page))
    if page == self.page then return end
    self.page = page
    self:refresh()
end

function LuminaSettings:onSettingsNextPage() self:goToPage(self.page + 1) return true end
function LuminaSettings:onSettingsPrevPage() self:goToPage(self.page - 1) return true end

-- Hardware Back key: one level up, or close from the root.
function LuminaSettings:onBack()
    self:popView()
    return true
end

function LuminaSettings:noRoomForTile()
    Toast.error(string.format(_("Maximum of %d buttons on. Turn one off first."), CenterItems.MAX_TILES))
end

-- An action at the top of the Action center (on) or among the others.
function LuminaSettings:setTile(id, on)
    if not on then
        CenterItems.removeTile(id)
        return
    end
    local ok, why = CenterItems.addTile(id)
    if not ok and why == "max" then self:noRoomForTile() end
end

-- Runs what a tapped row does.
function LuminaSettings:activate(item, zone)
    local done = function() self:refresh() end
    if item.kind == "chip" and item.source == "home_top" then
        if zone == "toggle" then
            local ok, why = LuminaPrefs.setHomeTopEnabled(item.chip_id, not item.enabled)
            if not ok and why == "last" then
                Toast.error(_("At least one option must stay on."))
            end
            broadcastChange()
            done()
        end
    elseif item.kind == "chip" and item.source == "center_items" then
        if zone == "toggle" then
            local ok, why = CenterItems.setEnabled(item.chip_id, not item.enabled)
            if not ok and why == "max" then self:noRoomForTile() end
            done()
        elseif zone == "text" and item.has_page then
            self:pushView("center_action:" .. item.chip_id)
        end
    elseif item.kind == "chip" and item.source == "actions" then
        -- Actions of a surface (the card of Home, the Action center): the switch changes
        -- what it shows (the order is changed by dragging the row).
        local surface = item.surface
        if zone == "toggle" then
            CustomActions.setShown(surface, item.chip_id, not item.enabled)
            -- the Action center has a second face, inside a book: the switch sets both
            if surface == "center" then CustomActions.setShown("center_docs", item.chip_id, not item.enabled) end
        elseif zone == "text" and item.has_page and surface == "center" then
            self:pushView("center_action:" .. item.chip_id)
            return
        else
            return
        end
        LuminaPrefs.touch()
        done()
    elseif item.kind == "chip" then
        -- The same rows serve the chips of Home and the Library's tabs.
        local is_tab = (item.source == "tabs")
        local list = is_tab and LuminaTabs or LuminaChips
        if zone == "toggle" then
            local ok, why = list.setEnabled(item.chip_id, not item.enabled)
            if not ok and why == "last" then
                Toast.error(is_tab and _("At least one tab must stay on.") or _("At least one chip must stay on."))
            elseif not ok and why == "max" then
                Toast.error(string.format(_("Maximum of %d chips on. Turn one off first."), LuminaChips.MAX))
            end
            done()
        elseif zone == "text" then
            if not is_tab then
                self:pushView("chip:" .. item.chip_id)
            elseif item.has_page then
                self:pushView("library_tab:" .. item.chip_id)
            end
        end
    elseif item.kind == "submenu" then
        if item.target then self:pushView(item.target) end
    elseif item.kind == "toggle" then
        if item.get and item.set then
            item.set(not item.get())
        else
            local on = LuminaPrefs.get(item.setting)
            if on == nil then on = item.default end
            LuminaPrefs.set(item.setting, not on)
        end
        done()
    elseif item.kind == "radio" then
        if item.on_pick then item.on_pick() end
        if not item.stay then self:popView() end
    elseif item.kind == "action" then
        if item.callback then item.callback() end
    end
end

---------------------------------------------------------------------------
-- Dragging rows to put them in order
--
-- Hold a row of a list that has an order (Home's views and chips, the Library's
-- tabs, the actions of Home and of the Action center) and drag it: as the finger
-- goes past the other rows the row takes their place, and what is dropped stays
-- where it is. At the first or last row of a page, holding it there a moment
-- turns the page and the row keeps going: that is how a row crosses to another page.
---------------------------------------------------------------------------

local function sameChip(a, b)
    return a ~= nil and b ~= nil and a.chip_id == b.chip_id and a.source == b.source
        and (a.surface or "") == (b.surface or "")
end

function LuminaSettings:isDragged(item)
    return self.drag ~= nil and sameChip(self.drag.item, item)
end

-- One place earlier (dir -1) or later (dir 1) in the list the row belongs to. False when it
-- is already at that end.
function LuminaSettings:moveChip(item, dir)
    if item.source == "home_top" then
        return LuminaPrefs.moveHomeTop(item.chip_id, dir)
    elseif item.source == "actions" then
        local moved = CustomActions.moveIn(item.surface, item.chip_id, dir,
            -- the actions brought to the top are not among the others
            item.surface == "center" and function(id) return not CenterItems.isTile(id) end or nil)
        LuminaPrefs.touch()
        return moved
    elseif item.source == "center_items" then
        return CenterItems.move(item.chip_id, dir, require("lumina.ui.controls").available)
    end
    local list = (item.source == "tabs") and LuminaTabs or LuminaChips
    return list.move(item.chip_id, dir)
end

-- Draws the rows again; only that part of the screen is refreshed.
function LuminaSettings:refreshList()
    if self.closed then return end
    self[1] = self:build()
    UIManager:setDirty(self, "ui", self.list_rect or self.dimen)
end

-- How long the row has to stay at the first / last row of a page for it to turn.
local DRAG_EDGE_DELAY = 0.7

-- The hold: which row is picked up.
function LuminaSettings:dragStart(ges)
    if self.drag then return true end
    local item = self:itemAt(ges.pos)
    -- a row with something to do on hold (KOReader's menus: set as default, help)
    if item and item.on_hold then
        item.on_hold()
        return true
    end
    if not (item and item.kind == "chip") then return false end
    if not (item.can_up or item.can_down) then return false end
    self.drag = { item = item, last_pos = ges.pos }
    self:refreshList()
    return true
end

-- Waits (or stops waiting) at an edge: dir -1 is the first row of a page that has
-- one before it, 1 the last row of a page that has one after it, 0 neither. When the
-- row stays there for DRAG_EDGE_DELAY, the page turns.
function LuminaSettings:dragWatchEdge(dir)
    local drag = self.drag
    if not drag or drag.edge == dir then return end
    if drag.timer then
        UIManager:unschedule(drag.timer)
        drag.timer = nil
    end
    drag.edge = dir
    if dir == 0 then return end
    local tick
    tick = function()
        if self.closed or self.drag ~= drag or drag.timer ~= tick then return end
        drag.timer = nil
        drag.edge = nil   -- after the turn, if it is still at an edge, it waits again
        self:dragTurnPage(dir)
    end
    drag.timer = tick
    UIManager:scheduleIn(DRAG_EDGE_DELAY, tick)
end

-- Is the row of `item` on the page that is shown?
function LuminaSettings:hasChip(item)
    for _i, r in ipairs(self.chip_rows or {}) do
        if sameChip(r.item, item) then return true end
    end
    return false
end

-- The row crosses to the neighbouring page (one place earlier / later in the list),
-- and then goes to the row that is under the finger, on that page.
function LuminaSettings:dragTurnPage(dir)
    local drag = self.drag
    if not drag then return end
    local target = (self.page or 1) + dir
    if target < 1 or target > (self.pages or 1) then return end
    -- (one that has others under it may need more than one place to be on that page: they all go together)
    local moved, there = false, false
    while not there do
        if not self:moveChip(drag.item, dir) then break end   -- its list ends on this page
        moved, drag.moved = true, true
        self.page = target
        self:refreshList()
        there = self:hasChip(drag.item)
    end
    if not moved then return end
    if not there then      -- (no room for all of them on that page: it is the first or the last of the list, on this one)
        self.page = target - dir
        self:refreshList()
    end
    if drag.last_pos then self:dragTo(drag.last_pos.y) end
end

-- Takes the row to the place at height y (among the rows of this page).
function LuminaSettings:dragTo(y)
    local drag = self.drag
    if not drag then return end
    -- only among the rows of its own list: a page can have several
    local rows = {}
    for _i, r in ipairs(self.chip_rows or {}) do
        if r.item.source == drag.item.source and r.item.surface == drag.item.surface then rows[#rows + 1] = r end
    end
    local from
    for i, r in ipairs(rows) do
        if sameChip(r.item, drag.item) then from = i break end
    end
    if not from or #rows == 0 then return end
    -- (a row may have others under it that go with it: it changes place when its own line would be where the finger is)
    local to, line = from, itemHeight(drag.item)
    for i = from + 1, #rows do
        if y >= rows[i].y + rows[i].h - rows[from].h then to = i end
    end
    for i = from - 1, 1, -1 do
        if y < rows[i].y + line then to = i end
    end
    if to ~= from then
        local dir = (to > from) and 1 or -1
        for _i = 1, math.abs(to - from) do self:moveChip(drag.item, dir) end
        drag.moved = true
        self:refreshList()
    end
    local edge = 0
    if to == 1 and (self.page or 1) > 1 then
        edge = -1
    elseif to == #rows and (self.page or 1) < (self.pages or 1) then
        edge = 1
    end
    self:dragWatchEdge(edge)
end

-- The finger moves: the row goes to the place under it.
function LuminaSettings:dragMove(ges)
    local drag = self.drag
    if not drag then return false end
    drag.last_pos = ges.pos
    self:dragTo(ges.pos.y)
    return true
end

-- The finger is lifted: the row stays where it is.
function LuminaSettings:dragEnd()
    local drag = self.drag
    if not drag then return false end
    if drag.timer then
        UIManager:unschedule(drag.timer)
        drag.timer = nil
    end
    self.drag = nil
    if drag.moved and drag.item.source == "home_top" then broadcastChange() end
    self:refreshList()
    -- (its new place may have left it on the page before or after: that is the one to show)
    local page = self.page
    for _i, other in ipairs({ page - 1, page + 1 }) do
        if self:hasChip(drag.item) then break end
        self.page = other
        self:refreshList()
    end
    if not self:hasChip(drag.item) then
        self.page = page
        self:refreshList()
    end
    return true
end

-- "Menu search" in KOReader's menus sends this event, which only KOReader's own menu
-- window listens to; here it opens the search of the pages of KOReader's menus.
function LuminaSettings:onShowMenuSearch()
    return require("lumina.ui.koreader_pages").search(self)
end

function LuminaSettings:itemAt(pos)
    for _i, hit in ipairs(self.hits or {}) do
        if pos:intersectWith(hit.rect) then return hit.item, hit.zone end
    end
    return nil
end

function LuminaSettings:init()
    local W, H = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = W, h = H }
    self.history = {}
    self.current_view = "root"
    self.page = 1
    if Device:hasKeys() then
        self.key_events = {
            Back = { { Device.input.group.Back } },
            SettingsNextPage = { { Device.input.group.PgFwd } },
            SettingsPrevPage = { { Device.input.group.PgBack } },
        }
    end
    self.start_revision = LuminaPrefs.revision()

    -- The shared status bar, made once and reused on every redraw.
    self.status_bar = LuminaWidgets.sharedStatusBar(self)
    self[1] = self:build()

    -- One tap zone for the whole screen; the handler finds the button or row.
    LuminaTaps.add(self, "LuminaSettingsTap", 0, 0, W, H, function(ges)
        -- A drag whose release never came: this tap only lets the row go.
        if self.drag then
            if self.drag.timer then UIManager:unschedule(self.drag.timer) end
            self.drag = nil
            self:refreshList()
            return
        end
        if self.back_rect and ges.pos:intersectWith(self.back_rect) then
            self:popView()
            return
        end
        if ges.pos:intersectWith(self.close_rect) then
            self:onClose()
            return
        end
        if self.pages > 1 and ges.pos:intersectWith(self.bar_rect) then
            LuminaWidgets.pageBarTap(ges.pos.y - self.bar_rect.y, self.bar, function(p) self:goToPage(p) end)
            return
        end
        local item, zone = self:itemAt(ges.pos)
        if item then self:activate(item, zone) end
    end)

    self:registerTouchZones({
        -- Hold a row and drag it (see "Dragging rows" above).
        { id = "LuminaSettingsHold", ges = "hold", screen_zone = { ratio_x = 0, ratio_y = 0, ratio_w = 1, ratio_h = 1 },
          handler = function(ges) return self:dragStart(ges) end },
        { id = "LuminaSettingsHoldPan", ges = "hold_pan", screen_zone = { ratio_x = 0, ratio_y = 0, ratio_w = 1, ratio_h = 1 },
          handler = function(ges) return self:dragMove(ges) end },
        { id = "LuminaSettingsHoldRelease", ges = "hold_release", screen_zone = { ratio_x = 0, ratio_y = 0, ratio_w = 1, ratio_h = 1 },
          handler = function() return self:dragEnd() end },
        -- Swipe up for the next page, down for the previous one.
        {
            id = "LuminaSettingsSwipe",
            ges = "swipe",
            screen_zone = { ratio_x = 0, ratio_y = 0, ratio_w = 1, ratio_h = 1 },
            handler = function(ges)
                if ges.direction == "north" then
                    self:goToPage(self.page + 1)
                elseif ges.direction == "south" then
                    self:goToPage(self.page - 1)
                else
                    return false
                end
                return true
            end,
        },
    })

    -- Touch the side bar and slide the finger: the bar and the page follow it.
    LuminaWidgets.registerBarDrag(self, {
        rect = function() return self.pages > 1 and self.bar_rect or nil end,
        bar  = function() return self.bar end,
        top  = function() return self.bar_rect.y end,
        goTo = function(page) self:goToPage(page) end,
    })
end

-- The screen was rotated or resized: build the page again at the new size.
-- (The tap zones cover the whole screen, so they need no change.)
function LuminaSettings:relayout()
    self.dimen.w, self.dimen.h = Screen:getWidth(), Screen:getHeight()
    self.status_bar = LuminaWidgets.sharedStatusBar(self)
    self[1] = self:build()
end

function LuminaSettings:paintTo(bb, x, y)
    -- Painted before the rotation event arrived: lay it out first.
    if not self.closed and LuminaMetrics.sizeChanged(self) then self:relayout() end
    InputContainer.paintTo(self, bb, x, y)
end

function LuminaSettings:refresh()
    if self.closed then return end
    self[1] = self:build()
    UIManager:setDirty(self, "ui", self.dimen)
end

-- The X and the last Back close the whole window. After a change the screen
-- below refreshes in full, clearing what the quick redraws left behind.
function LuminaSettings:onClose()
    if self.closed then return true end
    self.closed = true
    if LuminaPrefs.revision() ~= self.start_revision then
        UIManager:close(self, "full")
    else
        UIManager:close(self, "ui", self.dimen)
    end
    return true
end

-- `view` (optional): a page to open straight on, e.g. "shelves"; Back goes to the
-- main list from there.
function LuminaSettings.show(view)
    local w = LuminaSettings:new{}
    if type(view) == "string" and view ~= "root" then
        w.history = { "root" }
        w.current_view = view
        w.page = 1
        w[1] = w:build()
    end
    UIManager:show(w, "ui", w.dimen)
    return w
end

return LuminaSettings
