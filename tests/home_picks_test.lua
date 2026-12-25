-- Run from the plugin folder: luajit tests/home_picks_test.lua
-- The reader's queue (lumina/data/queue.lua) and what the Home tab offers with it (lumina/data/home_picks.lua).
package.path = "./?.lua;" .. package.path

-- ── What KOReader and the library say ──
local NOW, DAY = os.time(), 86400
local books = {}
local function book(file, o)
    o = o or {}
    books[#books + 1] = { file = file, title = o.title or file, sort_key = (o.title or file):lower(), authors = o.by or "x", series = o.series,
        series_index = o.n, status = o.status or "unread", percent = o.percent, mtime = o.mtime or NOW - 100 * DAY, seconds_to_read = o.time }
end
local function byFile(file) for _i, b in ipairs(books) do if b.file == file then return b end end end
local rc = { coll = { ["to be read"] = {} }, coll_settings = { ["to be read"] = {} }, writes = 0 }
function rc:addItem(file, name)
    local last = 0
    for _f, item in pairs(self.coll[name]) do last = math.max(last, item.order or 0) end
    self.coll[name][file] = { file = file, order = self.coll_settings[name].collate == nil and last + 1 or nil }
end
function rc:write() self.writes = self.writes + 1 end
local gone = {}
package.preload["libs/libkoreader-lfs"] = function() return { attributes = function(file) return not gone[file] and "file" or nil end } end
package.preload["readcollection"] = function() return rc end
package.preload["readhistory"] = function() return { hist = {} } end
package.preload["lumina.data.chips"] = function()
    local function name() return "to be read" end
    return { collectionKey = name, ensureTbr = name }
end
local look, card = "queue", false
package.preload["lumina.data.prefs"] = function() return { choice = function() return look end, homeTopHas = function(id) return id == "next" and card end } end
package.preload["lumina.data.mybooks"] = function()
    return {
        getBooks = function() return books end, resolve = function(list) return list end,
        entryOf = function(file) return { file = file, title = file, sort_key = file, status = "unread", mtime = 0 } end,
        statusOf = function(file) local b = byFile(file) return b and b.status or "unread" end,
    }
end
package.preload["lumina.data.reading_time"] = function()
    return { fill = function(list) for _i, b in ipairs(list) do b.seconds = b.seconds_to_read end end }
end
local Queue, HomePicks = require("lumina.data.queue"), require("lumina.data.home_picks")

local function check(want, got) assert(got == want, tostring(got) .. "   and not   " .. tostring(want)) end
local function names(list, field)
    local out = {}
    for i, e in ipairs(list) do out[i] = e.file .. (field and e[field] and ":" .. e[field] or "") end
    return table.concat(out, " ")
end

-- ── The queue ──
for _i, f in ipairs({ "a", "b", "c", "d" }) do book(f) end
book("begun", { status = "reading", percent = 0.3 })
check(true, Queue.on())
look = "mixed" check(false, Queue.on()) card = true check(true, Queue.on()) look, card = "queue", false
local rev = Queue.revision()
for _i, f in ipairs({ "a", "b", "c", "d" }) do assert(Queue.takes(f) and Queue.add(f) and not Queue.takes(f)) end
check("a b c d", table.concat(Queue.waiting(), " "))
assert(Queue.revision() ~= rev and rc.writes == 4, "saved each time, and Home knows")
rev = Queue.revision()
rc:addItem("x", "to be read") assert(Queue.revision() ~= rev, "and when it is put there by something else")
rc.coll["to be read"].x = nil check(rev, Queue.revision())
gone.b = true check("a c d", table.concat(Queue.waiting(), " ")) check(2, Queue.place("c")) gone.b = nil      -- (the file was deleted)
assert(not Queue.takes("begun"), "a book that was begun is not for the queue")
assert(Queue.up("d")) check("a b d c", table.concat(Queue.waiting(), " "))
assert(Queue.first("c")) check("c a b d", table.concat(Queue.waiting(), " "))
assert(not Queue.first("c") and not Queue.up("c"), "it is the first already")
assert(Queue.remove("a") and not Queue.remove("a")) check("c b d", table.concat(Queue.waiting(), " "))
byFile("b").status = "reading"                  -- it was begun: out of the queue, still in the collection
check("c d", table.concat(Queue.waiting(), " ")) check("c b d", table.concat(Queue.files(), " ")) check(2, Queue.place("d"))
assert(Queue.up("d")) check("d c", table.concat(Queue.waiting(), " "))
byFile("b").status = "unread"
rc.coll_settings["to be read"].collate = "title"      -- (KOReader kept it by title: its books have no order of their own)
for _f, item in pairs(rc.coll["to be read"]) do item.order = false end
assert(Queue.add("a") and rc.coll_settings["to be read"].collate == nil, "from now on in the order of the reader")
check("b c d a", table.concat(Queue.files(), " "))
assert(Queue.first("a"))
check("a", Queue.waiting()[1])

-- ── What Home offers ──
books, rc.coll["to be read"] = {}, {}
book("f1", { series = "Foundation", n = 1, status = "finished" }) book("f2", { series = "Foundation", n = 2, time = 7200 }) book("f3", { series = "Foundation", n = 3 })
book("d1", { series = "Dune", n = 1, status = "reading", percent = 0.4 }) book("d2", { series = "Dune", n = 2 })
book("t1", { series = "Tower", n = 1 }) book("t2", { series = "Tower", n = 2 })
book("one", { title = "One", mtime = NOW - 2 * DAY, time = 3600 }) book("old", { title = "Old", mtime = NOW - 400 * DAY })
book("read.epub", { title = "Read", status = "finished" }) book("read.pdf", { title = "Read" })

local lib = HomePicks.open()
local list, total = HomePicks.queue(lib, 9)
check("f2:next one:new t1:unread old:unread d2:later", names(list, "why")) check(0, total)
assert(not list[1].place and list[1].seconds == 7200)
Queue.add("old") Queue.add("t2")
list, total = HomePicks.queue(HomePicks.open(), 4)
check("old:1 t2:2 f2 one", names(list, "place")) check(2, total)      -- (nothing else of Tower: one of it is there)
check("later", list[2].why)
list, total = HomePicks.queue(HomePicks.open(), 1)
check("old", names(list)) check(2, total)

rc:addItem("far", "to be read")      -- a book of another folder: the menu and Home count it alike
list, total = HomePicks.queue(HomePicks.open(), 4)
check("old:1 t2:2 far:3 f2", names(list, "place")) check(3, total) check(3, Queue.place("far"))

books[#books].status, byFile("read.epub").status = "unread", "unread"      -- (the same book in two files, one of them in the queue)
Queue.add("read.epub")
assert(not names((HomePicks.queue(HomePicks.open(), 9))):find("read.pdf", 1, true), "it is not offered again as its other file")
byFile("read.epub").status = "finished"

local quick = HomePicks.quick(lib)
check("f2:next one:shortest old:waiting t1:random", names(quick, "pick"))
check(byFile("old").mtime, quick[3].since) check(nil, quick[1].since)
check(names(quick), names(HomePicks.quick(HomePicks.open())))          -- the same ones all day

local series, all = HomePicks.series(lib, 2)
check("d1:reading f2:unread", names(series, "status")) check(3, all)
check(3, #series[2].members) check("2", series[2].volume) check(7200, series[2].seconds)

local b, read = HomePicks.folder(lib, { "f1", "f2", "f3" })
check("f2", b.file) check(1, read)
check("d1", (HomePicks.folder(lib, { "d2", "d1" })).file)
check("f2", (HomePicks.folder(lib, { "t1", "t2", "f1", "f2", "f3" })).file)      -- (two series: the one that was begun)
check("t1", (HomePicks.folder(lib, { "t1", "t2", "f2", "f3" })).file)
b, read = HomePicks.folder(lib, { "read.epub", "read.pdf" })           -- (the other file of a book that was read)
check(nil, b) check(1, read)
byFile("d1").percent = 1      -- (read to the end, and nobody marked it)
b, read = HomePicks.folder(HomePicks.open(), { "d1", "d2" })
check("d2", b.file) check(1, read)
byFile("d1").status = "onhold"
check("d1", (HomePicks.folder(HomePicks.open(), { "d1", "d2" })).file)
b, read = HomePicks.folder(lib, { "unknown" })
check(nil, b) check(0, read)
print("ok")
