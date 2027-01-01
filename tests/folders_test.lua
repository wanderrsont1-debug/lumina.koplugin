-- Run from the plugin folder: luajit tests/folders_test.lua
-- The folders of the books, for "Continue and folders" (Home) and the index (Library).
package.path = "./?.lua;" .. package.path
local Folders = require("lumina.data.folders")

local R = "/books"
local files = {
    R .. "/King/Tower/v10.epub", R .. "/King/Tower/v2.epub", R .. "/King/Tower/v1.epub",     -- author / series / volumes
    R .. "/Asimov/Robots/a.epub", R .. "/Asimov/Foundation/b.epub",                             -- two series
    R .. "/Dune.epub", R .. "/Emma.epub",                                                       -- in no folder
    R .. "/Mixed/one.epub", R .. "/Mixed/Sub/two.epub",                                         -- a book beside a folder
    R .. "/A/B/C/deep.epub",
    "/elsewhere/x.epub",                                                                        -- not in the library folder
}
local volumes = { ["v10.epub"] = 10, ["v2.epub"] = 2, ["v1.epub"] = 1 }
local function volume(f) return volumes[f:match("[^/]+$")] end
local folders, loose = Folders.split(R, files, volume)
local function names(list) local t = {} for i, f in ipairs(list) do t[i] = (type(f) == "table" and f.name or f):match("[^/]+$") end return table.concat(t, " ") end

assert(names(folders) == "A Asimov King Mixed", names(folders))
-- A shorter name goes first: the extension is not a part of it.
do
    local Alphabet = require("lumina.data.alphabet")
    local few = { R .. "/D/Dune Messiah.epub", R .. "/D/Dune.pdf", R .. "/D/Água.epub", R .. "/D/Dune.epub", R .. "/D/Zen" }
    assert(names(Folders.split(R, few)[1].files) == "Água.epub Dune.epub Dune.pdf Dune Messiah.epub Zen")
    assert(Alphabet.fileKey("/x/Dune.epub") < Alphabet.fileKey("/a/Dune Messiah.epub") and Alphabet.fileKey("/x/Dune.epub") < Alphabet.fileKey("/x/Dune.pdf"))
    assert(Alphabet.fileKey("/x/.hidden") and Alphabet.fileKey(nil))
end
assert(names(loose) == "Dune.epub Emma.epub", "the loose ones, as they came: " .. names(loose))
local by = {}
for _i, f in ipairs(folders) do by[f.name] = f end

-- The folder that only holds another one is gone through; the others stay.
assert(by.King.open == R .. "/King/Tower" and by.King.inner == "Tower" and by.King.path == R .. "/King")
assert(by.A.open == R .. "/A/B/C" and by.A.inner == "C", "as many as there are")
assert(by.Asimov.open == by.Asimov.path and by.Asimov.inner == nil, "two folders: both are to be seen")
assert(by.Mixed.open == by.Mixed.path and by.Mixed.inner == nil, "a book beside the folder: it would not be seen")
assert(Folders.through(R .. "/Nothing", files) == R .. "/Nothing", "a folder with no books is itself")

-- The books: by folder, by volume (2 before 10), by name.
assert(names(by.King.files) == "v1.epub v2.epub v10.epub", names(by.King.files))
assert(names(by.Asimov.files) == "b.epub a.epub", "one series after the other: " .. names(by.Asimov.files))
assert(names(by.Mixed.files) == "one.epub two.epub", "the ones of the folder itself come first")

-- Back: to where the reader was, never above the library folder.
assert(Folders.up(R, R .. "/King/Tower", files) == R, "King was gone through")
assert(Folders.up(R, R .. "/A/B/C", files) == R)
assert(Folders.up(R, R .. "/Asimov/Robots", files) == R .. "/Asimov", "Asimov was seen")
assert(Folders.up(R, R .. "/Mixed", files) == R)
assert(Folders.up(R, R, files) == R)
assert(Folders.up(R, "/elsewhere/deep", files) == R, "from outside, to the start")
assert(Folders.up(R, "/bookshop/x", files) == R, "a name that starts the same is another folder")

assert(Folders.trail(R, R .. "/King/Tower") == "King  \u{203A}  Tower")
assert(Folders.trail(R, R .. "/King") == "King")
assert(Folders.trail(R, "/elsewhere/deep") == "deep")

-- The root of the disk, and a home folder saved with a "/" at the end.
local top = Folders.split("", { "/King/Tower/v1.epub", "/loose.epub" })
assert(#top == 1 and top[1].path == "/King" and top[1].open == "/King/Tower")
assert(Folders.up("", "/King/Tower", { "/King/Tower/v1.epub" }) == "")
local doubled = Folders.split(R, { R .. "//King/Tower/v1.epub" })
assert(#doubled == 1 and doubled[1].open == R .. "/King/Tower" and doubled[1].files[1] == R .. "//King/Tower/v1.epub",
    "the path of the book stays as it was")
local none, no_loose = Folders.split(R, {})
assert(#none == 0 and #no_loose == 0)
print("ok")
