-- Run from the plugin folder: luajit tests/open_folder_test.lua
-- A folder of the Home tab opens with its books in it (ui/library_shelf.lua, data/library.lua): a home folder saved with a "/"
-- at its end, and a status, a kind or a language left from another folder, showed it empty.
package.path = "./?.lua;" .. package.path

-- The scan: the same paths with and without the "/".
local home
G_reader_settings = { readSetting = function(_, k) return k == "home_dir" and home or nil end }
local tree = { ["/b"] = { "Ann", "One.epub" }, ["/b/Ann"] = { "Case" }, ["/b/Ann/Case"] = { "Two.epub" } }
package.preload["libs/libkoreader-lfs"] = function()
    return {
        attributes = function(path, what)
            local at = { mode = tree[path:gsub("(.)/+$", "%1")] and "directory" or "file", modification = 1, size = 1 }
            if what then return at[what] end
            return at
        end,
        dir = function(path)
            local i, names = 0, tree[path]
            return function() i = i + 1 return names[i] end
        end,
    }
end
package.preload["lumina.data.bookinfo"] = function() return {} end
package.preload["lumina.data.perf"] = function() return { start = function() end, log = function() end } end
package.preload["document/documentregistry"] = function() return { hasProvider = function() return true end } end
local Library = require("lumina.data.library")
for _i, dir in ipairs({ "/b", "/b/", "/b//" }) do
    home = dir
    Library.invalidate()
    local files = {}
    for i, b in ipairs(Library.scan()) do files[i] = b.file end
    table.sort(files)
    assert(table.concat(files, " ") == "/b/Ann/Case/Two.epub /b/One.epub", dir .. ": " .. table.concat(files, " "))
end

-- Another home folder: its books at once, not the ones of the folder before (they were kept for ten minutes).
local function names() local t = {} for i, b in ipairs(Library.scan()) do t[i] = b.file end table.sort(t) return table.concat(t, " ") end
home = nil
assert(names() == "" and Library.homeDir() == nil, "never chosen")
home = "/b/Ann/"
local before = Library.revision()
assert(names() == "/b/Ann/Case/Two.epub", "chosen: " .. names())
home = "/b"
assert(Library.revision() ~= before and names() == "/b/Ann/Case/Two.epub /b/One.epub", "changed: " .. names())
assert(Library.homeDir() == "/b")
home = "/b/One.epub"
assert(Library.homeDir() == nil and names() == "", "a folder that is not there any more")

-- The filters of the Home chip: taken from the shelf itself, with nothing else of it.
local f = assert(io.open("lumina/ui/library_shelf.lua"))
local source = f:read("*a")
f:close()
local body = assert(source:match("\nfunction LibraryShelf:showWhole%(%)\n.-\nend\n"), "showWhole is there")
local Shelf = {}
assert(loadstring("local LibraryShelf = ...\n" .. body))(Shelf)
local saved = 0
local shelf = { statuses = { folders = "finished", home = "reading" }, kinds = { folders = "epub" }, langs = {}, saveFilters = function() saved = saved + 1 end }
Shelf.showWhole(shelf)
assert(shelf.statuses.folders == nil and shelf.kinds.folders == nil and saved == 1, "taken off, and saved")
assert(shelf.statuses.home == "reading", "the ones of the other chips stay")
Shelf.showWhole(shelf)
assert(saved == 1, "with none on, nothing is written")
print("ok")
