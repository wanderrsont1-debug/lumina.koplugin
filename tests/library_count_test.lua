-- Run from the plugin folder: luajit tests/library_count_test.lua
-- How many books the library has, in the status bar (data/library.lua): the bar is drawn every minute, so the folders are walked only
-- when nothing is known of them, and the number follows a book that comes or goes.
package.path = "./?.lua;" .. package.path
local home, walks = nil, 0
local disk = { ["/b"] = { "Dune.epub", "Notes.jpg", "Herbert", "Dune.sdr" }, ["/b/Herbert"] = { "Messiah.pdf" }, ["/b/Dune.sdr"] = {} }
local times = { ["/b"] = 1, ["/b/Herbert"] = 1 }
package.preload["libs/libkoreader-lfs"] = function()
    return {
        attributes = function(path, what)
            local a = disk[path] and { mode = "directory", modification = times[path] } or { mode = "file", modification = 5, size = 9 }
            if what then return a[what] end
            return a
        end,
        dir = function(path)
            walks = walks + 1
            local i, list = 0, disk[path]
            return function() i = i + 1 return list[i] end
        end,
    }
end
for name, fake in pairs{
    ["lumina.data.perf"] = { start = function() end, log = function() end }, ["datastorage"] = {}, ["docsettings"] = {}, ["logger"] = {},
} do package.preload[name] = package.preload[name] or function() return fake end end
G_reader_settings = { readSetting = function(_, k) return k == "home_dir" and home or nil end }
local Library = require("lumina.data.library")

assert(Library.count() == nil and walks == 0, "no folder of books was chosen: no number")
home = "/b"
assert(Library.count() == 2 and walks == 2, "the books of every folder, and only the books")
for _i = 1, 20 do Library.count() end
assert(walks == 2, "the minutes that go by walk no folder")
assert(Library.count() == #Library.scan(), "the same number as the Library")

disk["/b/Herbert"][2], times["/b/Herbert"] = "Children.epub", 2        -- a book came, and the screen asks if anything changed
Library.revision()
assert(Library.count() == 3)
disk["/b/Herbert"], times["/b/Herbert"] = {}, 3
Library.invalidate()                                                   -- as after a book is deleted
assert(Library.count() == 1)
disk["/c"], times["/c"], home = {}, 1, "/c"
assert(Library.count() == 0, "another folder, with nothing in it")
print("ok")
