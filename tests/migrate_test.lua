-- Run from the plugin folder: luajit tests/migrate_test.lua
-- KiKome's settings are copied to Lumina's names and stay as they were.
package.path = "./?.lua;" .. package.path
local function store(data)
    return {
        data = data, flushed = 0,
        readSetting = function(self, k) return self.data[k] end,
        saveSetting = function(self, k, v) self.data[k] = v end,
        delSetting = function(self, k) self.data[k] = nil end,
        flush = function(self) self.flushed = self.flushed + 1 end,
    }
end
local Migrate = require("lumina.data.migrate")

local actions = { items = { { name = "kobold", icon = "kobold:moon", module = "KiKomeScrubber", path = { "kobold_tab", "tools" } } } }
G_reader_settings = store{
    start_with = "kobold_home", language = "pt_BR", kobolds = 1,
    kobold_settings = { cover_rows = 7 }, kobold_mybooks_view = "grid",
    kikome_custom_actions = actions, kikome_shelf_chips = { "home" }, lumina_shelf_chips = { "mine" },
}
Migrate.settings()
local d = G_reader_settings.data
assert(d.lumina_settings.cover_rows == 7 and d.lumina_mybooks_view == "grid", "settings must be copied")
assert(d.lumina_shelf_chips[1] == "mine", "a setting Lumina already has must win")
assert(d.start_with == "lumina_home", "Start with must follow")
local new, old = d.lumina_custom_actions.items[1], actions.items[1]
assert(new.icon == "lumina:moon" and new.module == "lumina" and new.path[1] == "lumina_tab" and new.path[2] == "tools",
    "names inside a setting must follow")
assert(new.name == "kobold", "a name the user typed must stay")
assert(old.icon == "kobold:moon" and old.path[1] == "kobold_tab" and d.kobold_settings.cover_rows == 7, "the old settings must stay")
d.lumina_settings.cover_rows = 3
assert(d.kobold_settings.cover_rows == 7, "old and new must not share a table")
assert(d.lumina_kobolds == nil and d.lumins == nil and G_reader_settings.flushed == 1)
d.lumina_mybooks_view = nil
Migrate.settings()
assert(d.lumina_mybooks_view == nil, "the copy is made once")

-- The Home tab: what was over the folders is a page of its own, once.
package.preload["lumina.i18n"] = function() return function(t) return t end end
for old, new in pairs({ continue = "volumes", series = "volumes", quick = "picks", queue = "queue", mixed = "folders", folders = "folders" }) do
    G_reader_settings = store{ lumina_settings = { home_folders = old, home_loose = true, cover_rows = 3 }, lumina_library_tabs = { { id = "files", enabled = false } } }
    Migrate.home()
    local Prefs, Tabs = require("lumina.data.prefs"), require("lumina.data.tabs")
    assert(Prefs.choice("home_folders") == new, old .. " is " .. tostring(Prefs.choice("home_folders")))
    assert(G_reader_settings.data.lumina_settings.home_loose == nil and Prefs.get("cover_rows") == 3)
    assert(Tabs.isEnabled("files") == (new ~= "folders"), "the folders are still somewhere: " .. old)
    Tabs.setHome("folders")
    Migrate.home()
    assert(Prefs.choice("home_folders") == "folders", "what is chosen later stays")
end
G_reader_settings = store{}
Migrate.home()
assert(G_reader_settings.data.lumina_settings == nil)

-- The drawings of the grids that 1.1.12 and the betas had and are gone: every tab goes back to the usual one, without a word.
-- Only the timeline stays, and only for the folders.
do
    local Prefs = require("lumina.data.prefs")
    local TABS = { "my_books_books", "my_books_authors", "my_books_series", "my_books_collections", "my_books_genres", "my_books_files",
        "folders", "recents", "home", "series", "authors", "collections", "favorites", "tbr", "genres", "folder:/books" }
    local function kept() return G_reader_settings.data.lumina_settings end
    for _i, look in ipairs({ "wall", "cards", "feature", "covers", "mosaic", "", 7, true }) do
        local looks = {}
        for _j, tab in ipairs(TABS) do looks[tab] = look end
        G_reader_settings = store{ lumina_settings = { cover_rows = 3, list_looks = { home = "dense" }, grid_look = look, grid_looks = looks } }
        for _j, tab in ipairs(TABS) do assert(not Prefs.timeline(tab), "the usual one, also before the cleaning") end
        Migrate.grid()
        assert(kept().grid_look == nil and kept().grid_looks == nil, "nothing is left of " .. tostring(look))
        assert(kept().cover_rows == 3 and kept().list_looks.home == "dense", "the rest stays")
        for _j, tab in ipairs(TABS) do assert(not Prefs.timeline(tab), tab) end
        Prefs.setTimeline("folders", true)
        assert(Prefs.timeline("folders"), "it can be chosen afterwards")
    end
    -- a beta with the timeline in the folders and another drawing in the other tabs, or the timeline where it cannot be
    G_reader_settings = store{ lumina_settings = { grid_look = "wall",
        grid_looks = { my_books_files = "timeline", folders = "timeline", my_books_books = "wall", recents = "cards", home = "timeline" } } }
    Migrate.grid()
    assert(Prefs.timeline("my_books_files") and Prefs.timeline("folders") and not Prefs.timeline("home"))
    local left = {}
    for tab in pairs(kept().grid_looks) do left[#left + 1] = tab end
    table.sort(left)
    assert(table.concat(left, " ") == "folders my_books_files" and kept().grid_look == nil)
    local writes, save = 0, G_reader_settings.saveSetting
    G_reader_settings.saveSetting = function(...) writes = writes + 1 return save(...) end
    Migrate.grid()
    assert(writes == 0, "with nothing to clean, nothing is written")
    for _i, broken in ipairs({ { grid_looks = "broken" }, { grid_looks = {} }, {} }) do
        G_reader_settings = store{ lumina_settings = broken }
        Migrate.grid()
        assert(not Prefs.timeline("folders") and type(kept().grid_looks) ~= "string")
    end
    G_reader_settings = store{}
    Migrate.grid()
    assert(G_reader_settings.data.lumina_settings == nil)
end

-- 1.1.21 has another look for the covers and the bottom bar: the old one that was saved goes away once, whatever else was chosen
-- stays, and the old one can be chosen again.
do
    local Prefs = require("lumina.data.prefs")
    G_reader_settings = store{ lumina_settings = { nav_look = "icons", cover_shadow = false, cover_rows = 3 } }
    Migrate.look()
    assert(Prefs.choice("nav_look") == "named" and Prefs.get("cover_shadow") == true and Prefs.get("cover_rows") == 3)
    Prefs.set("nav_look", "icons") Prefs.set("cover_shadow", false)
    Migrate.look()
    assert(Prefs.choice("nav_look") == "icons" and Prefs.get("cover_shadow") == false, "what is chosen later stays")
    G_reader_settings = store{ lumina_settings = { nav_look = "pill", progress_show = false } }
    Migrate.look()
    assert(Prefs.choice("nav_look") == "pill" and not Prefs.showsProgress(), "another choice stays")
    G_reader_settings = store{}
    Migrate.look()
    assert(G_reader_settings.data.lumina_settings == nil)
end

-- 1.1.39 has no bar on the covers and no round seal: who had the seal sees the percentage, and nothing is left of the two.
do
    local Prefs = require("lumina.data.prefs")
    for _i, c in ipairs({ { "seal", true }, { "foot", false }, { "under", false }, { nil, false } }) do
        G_reader_settings = store{ lumina_settings = { progress_look = c[1], cover_bar = false, cover_percent = false, cover_pages = false, cover_rows = 3 } }
        Migrate.covers()
        local kept = G_reader_settings.data.lumina_settings
        assert(Prefs.get("cover_percent") == c[2] and kept.progress_look == nil and kept.cover_bar == nil, tostring(c[1]))
        assert(kept.cover_pages == false and kept.cover_rows == 3 and Prefs.showsProgress(), "the others stay")
        Prefs.set("cover_percent", false)
        Migrate.covers()
        assert(Prefs.get("cover_percent") == false, "what is chosen later stays")
    end
    G_reader_settings = store{}
    Migrate.covers()
    assert(G_reader_settings.data.lumina_settings == nil)
end

-- 1.1.24 has one choice for the date of the bar, where there were an order, a year and a layout in numbers: what the bar said stays.
do
    package.loaded["lumina.data.dates"] = package.loaded["lumina.data.dates"] or { format = function(code, t) return os.date(code, t) end }
    local Prefs = require("lumina.data.prefs")
    local Clock = require("lumina.data.clock")
    local T = os.time{ year = 2026, month = 11, day = 5, hour = 20, min = 27 }
    local function now(saved)
        G_reader_settings = store{ lumina_settings = saved }
        G_reader_settings.isTrue = function() return false end
        Migrate.clock()
        return table.concat(Clock.lines(T), " / "), Prefs.get("clock_layout")
    end
    for want, saved in pairs({
        ["20:27 \u{00B7} Thu 5 Nov"] = { clock_layout = "time_date", clock_year = false },
        ["20:27 \u{00B7} 05/11"] = { clock_layout = "time_numeric" },
        ["20:27 \u{00B7} 05/11/2026"] = { clock_layout = "time_numeric", clock_year = true },
        ["20:27 \u{00B7} 11/05/2026"] = { clock_layout = "time_numeric", clock_year = true, clock_date_order = "md" },
        ["20:27 \u{00B7} 11/05"] = { clock_layout = "time_numeric", clock_date_order = "md" },
        ["20:27, Thu Nov 5, 2026"] = { clock_layout = "time_date", clock_year = true, clock_date_order = "md" },
        ["Thu Nov 5"] = { clock_layout = "date", clock_date_order = "md" },
        ["20:27 / Thu 5 Nov 2026"] = { clock_layout = "two_lines", clock_year = true },
        ["Thu 20:27"] = { clock_layout = "day_time", clock_date_order = "md" },
        ["20:27"] = { clock_year = true },
    }) do
        local got = now(saved)
        assert(got == want, got .. ", not " .. want)
        local kept = G_reader_settings.data.lumina_settings
        assert(kept.clock_year == nil and kept.clock_date_order == nil)
        local layout, date = kept.clock_layout, kept.clock_date
        Migrate.clock()
        assert(kept.clock_layout == layout and kept.clock_date == date, "only once")
    end
    -- (a pattern that was written by hand is not lost: the closest one is used)
    local got, layout = now{ clock_layout = "date", clock_year = true, clock_pattern = "%K!" }
    assert(layout == "date" and Prefs.get("clock_pattern") == "%K!" and got == "5 Nov 2026", got)
    assert(now{ clock_layout = "custom", clock_year = true, clock_pattern = "%K!" } == "20:27!")
    G_reader_settings = store{}
    Migrate.clock()
    assert(G_reader_settings.data.lumina_settings == nil)
end

-- 1.1.25 has one picture for every group of books. The case a series had among the books goes on, now for all of them; else the one the
-- groups had, or the closest one that is left (three of them went away in 1.1.29). Only once: the volumes can be put together later with the usual picture.
do
    local Prefs = require("lumina.data.prefs")
    for _i, c in ipairs({
        { { series_case = true, case_look = "frame", group_look = "mosaic", mosaic_look = "pile" }, "mosaic" }, { { series_case = true, case_look = "band" }, "band" },
        { { series_case = true }, "mosaic" }, { { series_case = true, case_look = 7, group_look = "four" }, "mosaic" },
        { { series_case = false, case_look = "frame" }, "mosaic" }, { { case_look = "band", group_look = "sheets" }, "sheets" },
        { {}, "mosaic" }, { { group_look = "auto" }, "mosaic" }, { { group_look = "auto", card_look = "plain" }, "mosaic" },
        { { group_look = "four" }, "four" }, { { group_look = "plain" }, "plain" }, { { group_look = "pile" }, "band" },
        { { group_look = "box" }, "mosaic" }, { { group_look = "fan" }, "mosaic" }, { { group_look = "upside down" }, "mosaic" },
        { { card_look = "box", mosaic_look = "mosaic" }, "mosaic" }, { { mosaic_look = "first" }, "plain" },
        { { card_look = "fan", mosaic_look = "pile" }, "band" }, { { mosaic_look = "four", card_look = "sheets" }, "four" },
    }) do
        G_reader_settings = store{ lumina_settings = c[1] }
        c[1].cover_rows = 3
        Migrate.groups()
        assert(Prefs.choice("group_picture") == c[2], _i .. ": " .. Prefs.choice("group_picture") .. " and not " .. c[2])
        local kept = G_reader_settings.data.lumina_settings
        assert(kept.case_look == nil and kept.group_look == nil and kept.mosaic_look == nil and kept.card_look == nil and kept.cover_rows == 3)
    end
    G_reader_settings = store{ lumina_settings = {} }
    Migrate.groups()
    Prefs.set("series_case", true)
    Migrate.groups()
    assert(Prefs.choice("group_picture") == "mosaic", "what is chosen later stays")
    G_reader_settings = store{}
    Migrate.groups()
    assert(G_reader_settings.data.lumina_settings == nil)
end

local ds = store{ kikome_stable = "metadata", kikome_pages_orig = false, kikome_chapter_left = { pages = 4 } }
assert(Migrate.read(ds, "chapter_left").pages == 4 and ds.data.lumina_migrated == nil, "read must not write")
Migrate.book(ds)
assert(ds.data.lumina_stable == "metadata" and ds.data.lumina_pages_orig == false and ds.data.kikome_stable == "metadata")
ds:delSetting("lumina_stable")
ds:delSetting("lumina_chapter_left")
Migrate.book(ds)
assert(ds.data.lumina_stable == nil and Migrate.read(ds, "chapter_left") == nil, "a deleted setting must not come back")
local clean = store{ percent_finished = 0.5 }
Migrate.book(clean)
assert(clean.data.lumina_migrated == nil, "a book with nothing to copy must not be touched")
print("ok")
