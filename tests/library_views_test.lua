-- Run from the plugin folder: luajit tests/library_views_test.lua
-- Each tab of the Library keeps its own view and format; what was chosen before 1.1.4, one for all, still counts for a tab
-- with nothing of its own.
local store = { lumina_mybooks_view = "grid", lumina_settings = { list_look = "rows" } }
_G.G_reader_settings = {
    readSetting = function(_s, k) return store[k] end,
    saveSetting = function(_s, k, v) store[k] = v end,
    delSetting = function(_s, k) store[k] = nil end,
    isTrue = function(_s, k) return store[k] == true end,
    nilOrTrue = function(_s, k) return store[k] == nil or store[k] == true end,
    flush = function() end,
}
local prefs = {}
package.loaded["lumina.data.prefs"] = {
    get = function(k) return prefs[k] end,
    set = function(k, v) prefs[k] = v end,
    listLook = function(where, older)
        local looks = prefs.list_looks or {}
        return looks[where] or (older and looks[older]) or "rows"
    end,
    setListLooks = function(looks)
        local out = {}
        for k, v in pairs(prefs.list_looks or {}) do out[k] = v end
        for k, v in pairs(looks) do out[k] = v end
        prefs.list_looks = out
    end,
    gridLook = function(where) return (prefs.grid_looks or {})[where] or "covers" end,
    setGridLooks = function(looks)
        local out = {}
        for k, v in pairs(prefs.grid_looks or {}) do out[k] = v end
        for k, v in pairs(looks) do out[k] = v end
        prefs.grid_looks = out
    end,
}
local Views = dofile("lumina/data/library_views.lua")
local TABS = { "books", "authors", "genres" }

-- nothing of its own: as it was
for _i, tab in ipairs(TABS) do assert(Views.of(tab) == "grid") end
assert(Views.allLike("books", TABS))

-- one tab changes, the others do not
Views.set("authors", "list")
assert(Views.of("authors") == "list" and Views.of("books") == "grid" and Views.of("genres") == "grid")
Views.setLook("authors", "dense")
assert(Views.look("authors") == "dense" and Views.look("books") == "rows")
assert(not Views.allLike("authors", TABS))

-- in all of them, and back
local before = Views.putInAll("authors", TABS)
for _i, tab in ipairs(TABS) do assert(Views.of(tab) == "list" and Views.look(tab) == "dense", tab) end
assert(Views.allLike("authors", TABS) and not Views.anyRows(TABS))
Views.putBack(before)
assert(Views.of("books") == "grid" and Views.look("books") == "rows")
assert(Views.of("authors") == "list" and Views.look("authors") == "dense")
assert(Views.anyRows(TABS) and not Views.anyRows({ "authors" }))

-- a grid put in all of them leaves the formats alone
before = Views.putInAll("books", TABS)
assert(Views.of("authors") == "grid" and Views.look("authors") == "dense")
Views.putBack(before)

-- each grid has its own drawing too, that goes to the others only when a grid is given
Views.setGrid("books", "wall")
assert(Views.grid("books") == "wall" and Views.grid("authors") == "covers" and not Views.allLike("books", { "books", "genres" }, true))
assert(Views.allLike("genres", { "books", "genres" }, false), "a list of genres does not show the drawing")
before = Views.putInAll("genres", TABS, false)
assert(Views.grid("books") == "wall" and Views.grid("genres") == "covers", "nor takes away the one of the others")
Views.putBack(before)
before = Views.putInAll("books", TABS, true)
assert(Views.grid("authors") == "wall" and Views.grid("genres") == "wall" and Views.allLike("books", TABS, true))
Views.putBack(before)
assert(Views.grid("books") == "wall" and Views.grid("genres") == "covers")
before = Views.putInAll("authors", TABS)      -- (a list)
assert(Views.grid("books") == "wall" and Views.grid("genres") == "covers")
Views.putBack(before)

-- the format all the tabs had before, and values that are not one of the views
prefs.list_looks = { my_books = "roomy" }
assert(Views.look("genres") == "roomy")
store.lumina_mybooks_views, store.lumina_mybooks_view = { books = "xyz" }, "abc"
assert(Views.of("books") == "list")
store.lumina_mybooks_views = "broken"
assert(Views.of("books") == "list")
Views.set("books", "names")
assert(Views.of("books") == "names")
print("library views: ok")
