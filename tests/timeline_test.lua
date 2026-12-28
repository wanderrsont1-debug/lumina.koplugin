-- Run from the plugin folder: luajit tests/timeline_test.lua
-- The dates of the timeline of the folders (lumina/data/timeline.lua): which one a book gets, what is left out of the months, where
-- a folder goes; and where that drawing can be chosen (lumina/data/prefs.lua, library_views.lua).
package.path = "./?.lua;" .. package.path
local function check(want, got, what) assert(got == want, (what or "") .. ": " .. tostring(got) .. "   and not   " .. tostring(want)) end
local function at(day, hour) local y, m, d = day:match("(%d+)-(%d+)-(%d+)") return os.time{ year = y, month = m, day = d, hour = hour or 12 } end

local books, history = {}, {}          -- [file] = { info, stamp, added }
package.preload["lumina.data.library"] = function()
    return { getDocInfoCached = function(file) return books[file].info end, sidecarStamp = function(file) return books[file].stamp end }
end
package.preload["lumina.data.mybooks"] = function() return { openedTimes = function() return history end } end
package.preload["lumina.data.review"] = function() return { isRead = function(info) return info.status == "complete" or (info.percent or 0) >= 1 and info.status ~= "reading" end } end
local Timeline = require("lumina.data.timeline")

local function book(name, o)
    books[name] = { info = o.info, stamp = o.stamp, added = o.added }
    history[name] = o.opened
    return name
end
local function added(file) return books[file].added end
local function about(item) if type(item) == "table" then return nil, item end return item end
local function mark(item) local _list, marks = Timeline.arrange({ item }, about, added) return marks[item] end
local function said(item)
    local m = mark(item)
    return m.part .. " " .. (m.time and os.date("%d", m.time) or "-") .. " " .. tostring(m.from)
end

-- ── Which date ──
local done, going, held = { status = "complete", modified = "2026-12-08" }, { status = "reading", percent = 0.6, modified = "2026-03-01" }, { status = "abandoned", modified = "2026-02-05" }
-- read: the day it was marked, also when it was opened again after it
check("2026-12 08 read", said(book("a", { info = done, opened = at("2026-12-25"), stamp = at("2026-12-26"), added = at("2020-01-01") })))
check("2026-12 08 read", said(book("a", { info = done, stamp = at("2026-12-26") })), "without History")
check("2026-12 25 opened", said(book("a", { info = { status = "complete" }, opened = at("2026-12-25"), stamp = at("2026-12-26") })), "no day of it")
check("2026-12 25 opened", said(book("a", { info = { status = "complete", modified = "yesterday" }, opened = at("2026-12-25") })), "a day that is not one")
-- begun or on hold: the last time it was opened; that day KOReader wrote is the one of the first time
check("2026-12 25 opened", said(book("a", { info = going, opened = at("2026-12-25"), stamp = at("2026-12-26") })))
check("2026-11 26 opened", said(book("a", { info = going, stamp = at("2026-11-26"), added = at("2020-01-01") })), "History was cleared")
check("2026-03 01 opened", said(book("a", { info = going, stamp = 0, added = at("2020-01-01") })), "nor the time of its data")
check("2026-03 01 opened", said(book("a", { info = going, stamp = "t123", added = at("2020-01-01") })), "a stamp that is not a time")
check("2026-02 05 opened", said(book("a", { info = held })))
-- read to the end and never marked: the day KOReader wrote is when it was begun, so it does not count as read on it
check("2026-12 25 opened", said(book("a", { info = { percent = 1, modified = "2026-03-01" }, opened = at("2026-12-25") })))
-- the last one: the date of the file, told apart
check("2026-09 18 file", said(book("a", { info = { percent = 0.5 }, stamp = 0, added = at("2026-09-18") })))
-- none, or only from a clock that was never set
check("none - nil", said(book("a", { info = { percent = 0.5 }, stamp = 0 })))
check("none - nil", said(book("a", { info = { status = "reading", modified = "1970-01-01" }, opened = 86400, stamp = 86400, added = 0 })))
-- opened, with no data of it: History knows
check("2026-12 25 opened", said(book("a", { opened = at("2026-12-25") })))
-- never opened: no date of reading is made up from the one of the file
check("todo - nil", said(book("a", { added = at("2026-12-27") })))
check("todo - nil", said(book("a", { info = { rating = 4 }, stamp = at("2026-12-27"), added = at("2026-12-27") })), "only rated")
-- the hour of the day it was marked, when it was opened for the last time that day
check(at("2026-12-08", 22), mark(book("a", { info = done, opened = at("2026-12-08", 22) })).time)

-- ── The order, and how many each part has ──
books, history = {}, {}
local list = {
    book("old file", { added = at("2026-01-01") }), book("new file", { added = at("2026-12-01") }), book("broken", { info = going and { percent = 0.5 } }),
    book("last year", { info = { status = "complete", modified = "2025-12-24" } }), book("november", { info = going, opened = at("2026-11-03") }),
    book("morning", { info = done, opened = at("2026-12-08", 9) }), book("night", { info = done, opened = at("2026-12-08", 23) }),
}
local function names(items) local out = {} for i, item in ipairs(items) do out[i] = type(item) == "table" and item.name or item end return table.concat(out, ", ") end
local before = names(list)
local sorted, marks, counts = Timeline.arrange(list, about, added)
check("night, morning, november, last year, new file, old file, broken", names(sorted)) check(before, names(list), "the list that is given stays as it is")
check(2, counts["2026-12"]) check(1, counts["2025-12"]) check(2, counts.todo) check(1, counts.none) check(2, marks["night"].count) check(nil, counts["2026-10"])
local sum = 0 for _part, n in pairs(counts) do sum = sum + n end check(#list, sum, "nothing is left out")
local none = Timeline.arrange({}, about, added) check(0, #none, "an empty folder")

-- ── Folders: where the last of their books is ──
local shelf = { name = "shelf", "last year", "november", "new file" }
local fresh, empty, lost = { name = "fresh", "old file", "new file" }, { name = "empty" }, { name = "lost", "broken" }
sorted, marks, counts = Timeline.arrange({ empty, fresh, "old file", shelf, "night", lost }, about, added)
check("night, shelf, fresh, old file, empty, lost", names(sorted))
check("2026-11", marks[shelf].part) check("opened", marks[shelf].from) check("todo", marks[fresh].part) check("none", marks[empty].part) check(2, counts.none)
local inside = Timeline.under({ "/b/King", "/b/King/Tower", "/b/Empty" }, { { file = "/b/King/It.epub" }, { file = "/b/King//Tower/1.epub" }, { file = "/b/Kingdom/x.epub" }, { file = "/b/y.epub" } })
check("/b/King/It.epub, /b/King//Tower/1.epub", names(inside["/b/King"])) check("/b/King//Tower/1.epub", names(inside["/b/King/Tower"])) check(0, #inside["/b/Empty"])

-- ── Where it can be chosen ──
local store = {}
_G.G_reader_settings = {
    readSetting = function(_s, k) return store[k] end, saveSetting = function(_s, k, v) store[k] = v end, delSetting = function(_s, k) store[k] = nil end,
    isTrue = function(_s, k) return store[k] == true end, nilOrTrue = function(_s, k) return store[k] ~= false end, flush = function() end,
}
local Prefs, Views = require("lumina.data.prefs"), require("lumina.data.library_views")
check(false, Views.timeline("files"), "of the factory") check(true, Views.canHaveTimeline("files")) check(false, Views.canHaveTimeline("books"))
Views.setTimeline("files", true) Prefs.setTimeline("folders", true)
package.loaded["lumina.data.prefs"], package.loaded["lumina.data.library_views"] = nil, nil      -- (as after closing KOReader)
Prefs, Views = require("lumina.data.prefs"), require("lumina.data.library_views")
check(true, Views.timeline("files"), "it is kept") check(true, Prefs.timeline("folders"))
-- no other tab can have it, not even written by hand
for _i, tab in ipairs({ "books", "authors", "series", "collections", "genres" }) do
    Views.setTimeline(tab, true) check(false, Views.timeline(tab), tab)
    store.lumina_settings.grid_looks["my_books_" .. tab] = "timeline" check(false, Views.timeline(tab), tab)
end
-- "Use in all tabs", from it and from another one, and back: the folders keep it, and nobody else gets it
Views.set("files", "grid") Views.set("books", "list")
local was = Views.putInAll("files", { "files", "books", "genres" })
check("grid", Views.of("books")) check(false, Views.timeline("books")) check(true, Views.timeline("files")) Views.putBack(was)
was = Views.putInAll("books", { "files", "books" }) check("list", Views.of("files")) check(true, Views.timeline("files"), "for when the grid comes back")
Views.putBack(was) check("grid", Views.of("files"), "Undo") check(true, Views.timeline("files"))
-- one of the two is turned off, the other stays; and what is not the timeline is the usual grid
Views.setTimeline("files", false) check(false, Views.timeline("files")) check(true, Prefs.timeline("folders")) Prefs.setTimeline("folders", false)
check(nil, store.lumina_settings.grid_looks, "nothing is left of it")
for _i, junk in ipairs({ "wall", "cards", "feature", "time line", "", 7, true, {} }) do
    store.lumina_settings.grid_looks = { my_books_files = junk, folders = junk }
    check(false, Views.timeline("files")) check(false, Prefs.timeline("folders"))
end
store.lumina_settings.grid_looks = "broken" check(false, Views.timeline("files"))
store.lumina_settings = { grid_look = "timeline" } check(false, Views.timeline("files"), "nor for every grid at once") check(false, Views.timeline("books"))
print("timeline: ok")
