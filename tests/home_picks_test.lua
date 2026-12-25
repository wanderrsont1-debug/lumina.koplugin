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

-- ── The draw ──
books, rc.coll["to be read"] = {}, {}
for i = 1, 12 do book(("alone%02d"):format(i)) end
book("s1", { series = "S", n = 1, status = "finished" }) book("s2", { series = "S", n = 2 }) book("s3", { series = "S", n = 3 })
book("r1", { series = "R", n = 1, status = "reading" }) book("r2", { series = "R", n = 2 })
book("n1", { series = "N", n = 1 }) book("n2", { series = "N", n = 2 })
local function files(list_) local out = {} for i, b in ipairs(list_) do out[i] = b.file end return out end
local function draw(last, room, seed, seen) local got, all = HomePicks.draw(HomePicks.open(), last, room, seed, seen) return files(got), all end
local every, all = draw({}, 99, 1)
check(14, all) check(14, #every)
local has = {} for _i, f in ipairs(every) do assert(not has[f]) has[f] = true end
assert(has.s2 and has.n1 and not (has.s1 or has.s3 or has.r1 or has.r2 or has.n2), "only what can be begun now")
local one = draw({}, 5, 1)
check(5, #one) check(table.concat(one, " "), table.concat(draw({}, 5, 1), " "))
local different = false
for seed = 2, 9 do different = different or table.concat(draw({}, 5, seed), " ") ~= table.concat(one, " ") end
assert(different, "another day, other books")
check(table.concat(one, " "), table.concat(draw(one, 5, 77), " "))      -- they stay until others are asked for
byFile(one[2]).status = "reading"
local after = draw(one, 5, 77)
for i = 1, 5 do assert((after[i] == one[i]) == (i ~= 2), "only the one that was begun gives its place") end
byFile(one[2]).status = "unread"
local others = draw(one, 5, 77, 5)
for _i, f in ipairs(others) do for _j, g in ipairs(one) do assert(f ~= g, "others are others") end end
others = draw(every, 10, 5, 10)            -- (four were not seen; the rest has to be of the ones that were)
local unseen = {} for i = 11, 14 do unseen[every[i]] = true end
for i = 1, 4 do assert(unseen[others[i]], "the ones that were not seen come first") end
check(10, #others)
check(5, #draw({ "gone" }, 5, 1))
one = draw({}, 14, 1) byFile(one[3]).status = "reading"        -- (every one of them is there: the last one goes to the empty place)
after = draw(one, 14, 5)
check(13, #after) check(one[14], after[3]) for i = 1, 13 do assert(i == 3 or after[i] == one[i], "the rest do not move") end
byFile(one[3]).status = "unread" one = draw({}, 5, 1)
books = { books[13] }      -- (all read)
every, all = draw(one, 5, 1) check(0, #every) check(0, all)
print("ok")
