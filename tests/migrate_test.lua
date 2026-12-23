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
