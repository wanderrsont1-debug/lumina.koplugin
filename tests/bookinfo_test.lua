-- Run from the plugin folder: luajit tests/bookinfo_test.lua
-- A book sent while KOReader is open gets its title and cover without closing it: the cover browser writes to the
-- "-wal" file of its database, and the database itself stays as it was until KOReader closes.
package.path = "./?.lua;" .. package.path
local DB = "/s/bookinfo_cache.sqlite3"
local files = { [DB] = { mode = "file", size = 1000, modification = 5 }, ["/d/cache"] = { mode = "directory" } }
local saved, rows, queries, now = nil, {}, 0, 100
os.time = function() return now end      -- luacheck: ignore

package.preload["libs/libkoreader-lfs"] = function() return {
    attributes = function(path, key) local a = files[path] if a and key then return a[key] end return a end,
    mkdir = function() end,
} end
package.preload["logger"] = function() return { warn = function() end } end
package.preload["lumina.data.perf"] = function() return { start = function() end, log = function() end } end
package.preload["datastorage"] = function() return { getSettingsDir = function() return "/s" end, getDataDir = function() return "/d" end } end
package.preload["persist"] = function() return { new = function() return {
    load = function() return saved end,
    save = function(_, what) saved = what end,
} end } end

-- The cover browser: `rows` is what its database has, and `job` says if it is reading books now.
local job, asked = false, 0
local BIM = { openDbConnection = function() end }
BIM.db_conn = { exec = function()
    queries = queries + 1
    local r = { {}, {}, {}, {}, {}, {}, {}, {}, {}, {} }
    for i, b in ipairs(rows) do
        r[1][i], r[2][i], r[3][i], r[4][i], r[7][i], r[8][i] = "/b/", b, "Title of " .. b, "Author", "Y", "Y"
    end
    return r
end }
function BIM:isExtractingInBackground() return job end
function BIM:extractInBackground(list) job, asked = true, asked + #list end
function BIM:getBookInfo(file)
    for _i, b in ipairs(rows) do
        if "/b/" .. b == file then
            return { has_cover = "Y", cover_fetched = "Y", cover_bb = { stride = 10, getWidth = function() return 10 end, getHeight = function() return 15 end } }
        end
    end
end
package.preload["bookinfomanager"] = function() return BIM end

local later, told = nil, 0
package.preload["device"] = function() return { screen = { getWidth = function() return 600 end, getHeight = function() return 800 end } } end
package.preload["ui/event"] = function() return { new = function(_, name) return name end } end
package.preload["ui/uimanager"] = function() return {
    scheduleIn = function(_, _s, fn) later = fn end,
    unschedule = function() later = nil end,
    broadcastEvent = function() told = told + 1 end,
} end
package.preload["lumina.data.cover_disk"] = function() return { load = function() end, save = function() end, remove = function() end } end

local Info = require("lumina.data.bookinfo")
local Covers = require("lumina.data.covers")

rows = { "old.epub" }
assert(Info.get("/b/old.epub").title == "Title of old.epub" and queries == 1)
local plain = Info.fingerprint()
files[DB .. "-wal"] = { mode = "file", size = 0, modification = 90 }
assert(Info.fingerprint() == plain, "only opened: the saved copy still serves")

-- A new book: no title and no cover yet, and it is asked for.
now = 101
assert(Info.get("/b/new.epub") == nil and Covers.get("/b/new.epub", 100, 150) == nil and queries == 1)
Covers.ensure({ "/b/old.epub", "/b/new.epub" })
assert(asked == 1, "only the new one is read")

-- It was read: only the "-wal" file changed. All in the same second, the worst case.
rows = { "old.epub", "new.epub" }
files[DB .. "-wal"] = { mode = "file", size = 4096, modification = 101 }
job = false
later()
assert(told == 1, "the open screens are told")
assert(Info.get("/b/new.epub") and Info.get("/b/new.epub").title == "Title of new.epub", "its title, with KOReader still open")
assert(Covers.get("/b/new.epub", 100, 150), "its cover, with KOReader still open")
assert(asked == 1, "and it is not read again")

-- Another write of the same size, later: seen too.
now, rows = 110, { "old.epub", "new.epub", "third.epub" }
files[DB .. "-wal"] = { mode = "file", size = 4096, modification = 109 }
assert(Info.get("/b/third.epub"), "a write that only changes the time")

-- KOReader closed: everything went into the database, and the next start sees it.
now, files[DB], files[DB .. "-wal"] = 120, { mode = "file", size = 1000, modification = 119 }, nil
Info.forget()
assert(Info.get("/b/third.epub") and saved.fingerprint == Info.fingerprint())
-- The Library makes its list again when they arrive: drawn from the old one, a new book had its cover and no author.
local f = assert(io.open("lumina/ui/mybooks.lua")) local source = f:read("*a") f:close()
local function body(name) return assert(source:match("\n(function LuminaMyBooks:" .. name .. "%(%).-\nend)\n"), name) end
local Books = assert(loadstring("local LuminaMyBooksData = ... local LuminaMyBooks = {}\n" .. body("refreshCovers") .. "\n"
    .. body("readBooks") .. "\nreturn LuminaMyBooks"))({ getBooks = function() return { "with its author" } end })
Books.books, Books.applyList = { "no author" }, function(self) self.list = self.books end
Books.refreshList = function(self) self.drawn = self.list[1] end
Books:refreshCovers()
assert(Books.drawn == "with its author", "the list is made again before it is drawn")
print("ok")
