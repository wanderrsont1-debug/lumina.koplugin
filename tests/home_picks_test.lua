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
local hist = {}
package.preload["readhistory"] = function() return { hist = hist } end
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
look = "folders" check(false, Queue.on()) look = "picks" check(true, Queue.on()) look = "volumes" check(false, Queue.on()) card = true check(true, Queue.on()) look, card = "queue", false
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
list = HomePicks.queue(lib, 3, 1)      -- (the card of Home: two more covers behind, and nobody measures those books)
check("f2 one t1", names(list)) assert(list[1].seconds == 7200 and not list[2].seconds)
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

check("old t2 far", names(HomePicks.waiting(HomePicks.open())))      -- (all of it, and nothing else)

-- ── The next volumes ──
local function volumes()
    local out = {}
    local vols, reading = HomePicks.volumes(HomePicks.open())
    for i, s in ipairs(vols) do out[i] = s.now.file .. ">" .. names(s.after) end
    return table.concat(out, " | "), reading
end
check("d1>d2", (volumes())) check(1, select(2, volumes()))       -- (Foundation was read and not begun again; Tower was not begun)
byFile("t1").status = "reading"
hist[1], hist[2] = { file = "t1", time = 200 }, { file = "d1", time = 100 }
check("t1>t2 | d1>d2", (volumes()))      -- the last one opened first
hist[1].time = 50 check("d1>d2 | t1>t2", (volumes()))
book("d3", { series = "Dune", n = 3 }) book("d4", { series = "Dune", n = 4.5 })
check("d1>d2 d3 d4 | t1>t2", (volumes()))
byFile("d2").status = "finished" check("d1>d3 d4 | t1>t2", (volumes()))
byFile("d3").status = "reading" hist[3] = { file = "d3", time = 300 }
check("d3>d4 | t1>t2", (volumes()))       -- two of a series at the same time: the last one opened
byFile("d4").status = "reading" hist[4] = { file = "d4", time = 400 }
byFile("d2").status = "unread"
check("d1>d2 | t1>t2", (volumes()))       -- (after the others there is nothing to begin)
byFile("t1").status = "onhold"
check("d1>d2", (volumes()))               -- a book on hold has no next one
byFile("t2").status = "onhold" byFile("t1").status = "reading"
check("d1>d2 | t1>t2", (volumes()))       -- but it can be the next one
byFile("t2").status = "finished"
local list_now, reading = volumes()
check("d1>d2", list_now) check(2, reading)      -- the last volume: nothing to show, but a series is being read

-- ── The series that is being read ──
local left_of = {}
package.preload["lumina.data.current_book"] = function() return { secondsLeft = function(file) return left_of[file] end } end
local function running()
    local at = HomePicks.open()
    local run = HomePicks.running(at)
    if not run then return "none" end
    return ("%s %d/%d read %d%s"):format(run.book.file, run.at, #run.volumes, run.read, run.percent and " at " .. run.percent or ""), HomePicks.toRead(at, run)
end
books, hist[1], hist[2], hist[3], hist[4] = {}, nil, nil, nil, nil
check("none", (running()))                                    -- an empty library
book("a1", { series = "A", n = 1 }) book("a2", { series = "A", n = 2 }) book("lone", { status = "reading", percent = 0.5 })
check("none", (running()))                                    -- a series that was not begun, and a book that is of none
byFile("a1").status, byFile("a1").percent = "reading", 0.25
check("a1 1/2 read 0 at 0.25", (running())) check(nil, select(2, running()))      -- (nobody knows how long they take)
byFile("a1").seconds_to_read = 8000 check(nil, select(2, running()))              -- (nor with one of them)
byFile("a2").seconds_to_read = 3000 check(9000, select(2, running()))             -- what is left of the first, and the second
left_of.a1 = 5000 check(8000, select(2, running())) left_of.a1 = nil              -- its own statistics know better
byFile("a1").status, byFile("a1").percent = "finished", 1
check("a2 2/2 read 1", (running())) check(3000, select(2, running()))             -- between two volumes: the one that comes next
byFile("a2").status = "onhold" check("none", (running()))                         -- on hold: it is not being read
byFile("a2").status = "finished" check("none", (running()))                       -- all of it was read
book("a4", { series = "A", n = 4, time = 1000 }) check("a4 3/3 read 2", (running()))
book("only", { series = "Only", n = 2, status = "reading", percent = 0.9 }) check("a4 3/3 read 2", (running()))      -- one volume alone is not a series
book("b1", { series = "B", n = 1, status = "reading", percent = 0.1 }) book("b2", { series = "B", n = 2 })
check("b1 1/2 read 0 at 0.1", (running()))                    -- one that is open comes before one that waits
byFile("a4").status, byFile("a4").percent = "reading", 7      -- (a percent that cannot be)
hist[1], hist[2] = { file = "a4", time = 300 }, { file = "b1", time = 200 } check("a4 3/3 read 2 at 1", (running())) check(0, select(2, running()))
hist[1].time = 100 check("b1 1/2 read 0 at 0.1", (running()))      -- two of them: the last one opened
byFile("b2").status, byFile("b2").percent = "reading", nil hist[3] = { file = "b2", time = 900 }
check("b2 2/2 read 0 at 0", (running()))                      -- and of two volumes at the same time too
hist[1], hist[2], hist[3] = nil, nil, nil

-- ── The draw ──
books, rc.coll["to be read"] = {}, {}
for i = 1, 12 do book(("alone%02d"):format(i)) end
book("s1", { series = "S", n = 1, status = "finished" }) book("s2", { series = "S", n = 2 }) book("s3", { series = "S", n = 3 })
book("r1", { series = "R", n = 1, status = "reading", percent = 0.2 }) book("h1", { status = "onhold" })
book("twice.epub", { title = "Twice", status = "finished" }) book("twice.pdf", { title = "Twice" })
local function files(list_) local out = {} for i, b in ipairs(list_) do out[i] = b.file end return out end
local function draw(last, room, seed, seen) local got, all = HomePicks.draw(HomePicks.open(), last, room, seed, seen) return files(got), all end
local half, all = draw({}, 99, 1)
check(18, all) check(9, #half)            -- (never more than half of the library: there are others to draw)
local has = {} for seed = 1, 60 do for _i, f in ipairs(draw({}, 9, seed)) do has[f] = true end end
for _i, b in ipairs(books) do assert((has[b.file] == true) == (b.file ~= "twice.pdf"), b.file .. ": any book, once") end
local one = draw({}, 5, 1)
check(5, #one) check(table.concat(one, " "), table.concat(draw({}, 5, 1), " "))
local seen_twice = {} for _i, f in ipairs(one) do assert(not seen_twice[f]) seen_twice[f] = true end
local different = false
for seed = 2, 9 do different = different or table.concat(draw({}, 5, seed), " ") ~= table.concat(one, " ") end
assert(different, "another day, other books")
check(table.concat(one, " "), table.concat(draw(one, 5, 77), " "))      -- they stay until others are asked for
byFile(one[2]).status = "finished"
check(table.concat(one, " "), table.concat(draw(one, 5, 77), " "))      -- also when one of them is read
local kept_book = byFile(one[2])
for i, b in ipairs(books) do if b == kept_book then table.remove(books, i) break end end
local after = draw(one, 5, 77)
for i = 1, 5 do assert((after[i] == one[i]) == (i ~= 2), "only the one that is gone gives its place") end
books[#books + 1] = kept_book
local others = draw(one, 5, 77, 5)
for _i, f in ipairs(others) do for _j, g in ipairs(one) do assert(f ~= g, "others are others") end end
others = draw(half, 9, 5, 9) check(9, #others)
for _i, f in ipairs(others) do for _j, g in ipairs(half) do assert(f ~= g, "and with half of the library too") end end
books = { books[1], books[2], books[3] }
one, all = draw({}, 6, 1) check(2, #one) check(3, all)
books = { books[1] } one, all = draw({}, 6, 1) check(1, #one) check(1, all)
one = draw({ "alone01" }, 6, 1, 1) check(1, #one)          -- (there is no other)
books = {} one, all = draw({ "x" }, 6, 1) check(0, #one) check(0, all)
print("ok")
