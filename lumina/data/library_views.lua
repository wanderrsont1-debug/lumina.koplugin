-- lumina/data/library_views.lua — Lumina
-- How each tab of the Library shows what it has: a grid, a list or only the names, the format of its list and, for the folders,
-- whether their grid is a timeline. Every tab has its own, chosen with the adjust button (the chips of Home are kept the same way, by library_shelf.lua).
--
--   LibraryViews.of(tab)            "list", "grid" or "names"
--   LibraryViews.set(tab, view)
--   LibraryViews.look(tab)          the format of its list: "rows", "dense" or "roomy"
--   LibraryViews.setLook(tab, look)
--   LibraryViews.canHaveTimeline(tab)    only Files
--   LibraryViews.timeline(tab)      is its grid a timeline?
--   LibraryViews.setTimeline(tab, on)
--   LibraryViews.allLike(tab, tabs) do all of `tabs` (a list of ids) show their things as `tab` does? (The timeline is not
--                                   counted: it is only for one of them, which keeps it)
--   LibraryViews.putInAll(tab, tabs)   makes it so. Returns what they had, for putBack
--   LibraryViews.putBack(before)
--   LibraryViews.anyRows(tabs)      is there one with the list whose number of rows is chosen in Settings?
--
-- Up to 1.1.3 there was one view and one format for all the tabs: a tab with nothing of its own follows them.

local LuminaPrefs = require("lumina.data.prefs")

local KEY, OLD_KEY = "lumina_mybooks_views", "lumina_mybooks_view"
local OLD_LOOK = "my_books"                 -- see LuminaPrefs.listLook
local VIEWS = { list = true, grid = true, names = true }

local LibraryViews = {}

local function read(key) return G_reader_settings and G_reader_settings:readSetting(key) end

local function saved()
    local own = read(KEY)
    return type(own) == "table" and own or {}
end

local function save(views)
    if G_reader_settings then G_reader_settings:saveSetting(KEY, views) end
end

local function lookId(tab) return OLD_LOOK .. "_" .. tab end

function LibraryViews.of(tab)
    local view = saved()[tab]
    if VIEWS[view] then return view end
    view = read(OLD_KEY)
    return VIEWS[view] and view or "list"
end

function LibraryViews.set(tab, view)
    local views = saved()
    views[tab] = view
    save(views)
end

function LibraryViews.look(tab) return LuminaPrefs.listLook(lookId(tab), OLD_LOOK) end

function LibraryViews.setLook(tab, look) LuminaPrefs.setListLooks({ [lookId(tab)] = look }) end

function LibraryViews.canHaveTimeline(tab) return LuminaPrefs.canHaveTimeline(lookId(tab)) end

function LibraryViews.timeline(tab) return LuminaPrefs.timeline(lookId(tab)) end

function LibraryViews.setTimeline(tab, on) LuminaPrefs.setTimeline(lookId(tab), on) end

function LibraryViews.allLike(tab, tabs)
    local view, look = LibraryViews.of(tab), LibraryViews.look(tab)
    for _i, id in ipairs(tabs) do
        if LibraryViews.of(id) ~= view then return false end
        if view == "list" and LibraryViews.look(id) ~= look then return false end
    end
    return true
end

function LibraryViews.putInAll(tab, tabs)
    local before = { views = {}, looks = LuminaPrefs.get("list_looks") }
    for id, view in pairs(saved()) do before.views[id] = view end
    local view, look = LibraryViews.of(tab), LibraryViews.look(tab)
    local views, looks = saved(), {}
    for _i, id in ipairs(tabs) do views[id], looks[lookId(id)] = view, look end
    save(views)
    -- (a grid has no format to give: each list keeps its own for when it comes back)
    if view == "list" then LuminaPrefs.setListLooks(looks) end
    return before
end

function LibraryViews.putBack(before)
    save(before.views)
    LuminaPrefs.set("list_looks", before.looks)
end

function LibraryViews.anyRows(tabs)
    for _i, id in ipairs(tabs) do if LibraryViews.look(id) == "rows" then return true end end
    return false
end

return LibraryViews
