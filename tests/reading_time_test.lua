-- Run from the plugin folder: luajit tests/reading_time_test.lua
-- How long a book takes (data/reading_time.lua): with no library to work out the pace from, only a pace that is known already is
-- used, and nothing wrong is kept for later.
package.path = "./?.lua;" .. package.path
local fp, asked, rooms = "1", 0, {}
package.preload["lumina.data.booklen"] = function() return { fill = function(list, room) rooms[#rooms + 1] = room or "all" for _i, e in ipairs(list) do e.length = e.long end end } end
package.preload["lumina.data.booktype"] = function() return { of = function(file) return file:match("cbz$") and "comic" or "book" end } end
package.preload["lumina.data.dates"] = function() return { duration = function(s) return s .. " s" end } end
package.preload["lumina.data.stats"] = function() return { fingerprint = function() return fp end, secondsPerPage = function(md5s) asked = asked + 1 local r = {} for _i, m in ipairs(md5s) do r[m] = 40 end return r end } end
local Time = require("lumina.data.reading_time")
local function new() return { { file = "a.epub", long = 100 }, { file = "b.cbz", long = 100 }, { file = "c.epub" } } end
local library = { { file = "read.epub", md5 = "x", pages = 200, percent = 1, long = 100 } }

local list = Time.fill(new(), nil, -1)
assert(list[1].seconds == nil and asked == 0 and rooms[1] == -1, "the pace is not known: nothing is told, and nobody is asked")
list = Time.fill(new(), function() return library end)
assert(list[1].seconds == 8000 and list[2].seconds == nil and list[3].seconds == nil and asked == 1, tostring(list[1].seconds))
list = Time.fill(new(), nil, -1)
assert(list[1].seconds == 8000 and asked == 1, "known by now")
fp = "2"      -- (something was read since)
assert(Time.fill(new(), nil, -1)[1].seconds == nil and asked == 1)
library = {}
assert(Time.fill(new(), library)[1].seconds == 7500 and asked == 2, "with nothing read, the usual pace")
print("ok")
