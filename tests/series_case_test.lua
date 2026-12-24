-- Run from the plugin folder: luajit tests/series_case_test.lua
-- The volumes of a series together in a case (Settings > Appearance > Series in a case), and the pages guessed for the
-- books that were never opened, which say how thick their spines are.
package.path = "./?.lua;" .. package.path
package.preload["lumina.data.prefs"] = function() return { get = function() return true end } end
local SeriesCase = require("lumina.data.series_case")

local series = { d1 = { "Dune", 1 }, d2 = { "DUNE", 2 }, d15 = { "Dune", 1.5 }, dx = { "Dune" }, f1 = { "Foundation", 1 }, f2 = { "Foundation", "2" }, t1 = { "Tower", 1 } }
local function of(b) local s = series[b] if s then return s[1], s[2] end end
local function shown(list)
    local out = {}
    for i, e in ipairs(list) do out[i] = type(e) == "table" and e.name .. "[" .. table.concat(e.members, " ") .. "]" or e end
    return table.concat(out, " ")
end
local function check(from, want)
    local list = {}
    for b in from:gmatch("%S+") do list[#list + 1] = b end
    local got = shown(SeriesCase.gather(list, of))
    assert(got == want, from .. ": " .. got .. " and not " .. want)
end
check("a d2 b d1 c", "a DUNE[d1 d2] b c")                                    -- where the first one was, by volume
check("dx d2 a d15 d1", "Dune[d1 d15 d2 dx] a")                              -- 1.5 between 1 and 2; with no number, last
check("f2 a f1 d1 t1 d2", "Foundation[f1 f2] a Dune[d1 d2] t1")              -- a volume alone is just a book
check("a b t1", "a b t1")
check("d1 d2", "d1 d2")                                                      -- nothing but the series: it is open already
check("", "")
local same = { "a", "b" }
assert(SeriesCase.gather(same, of) == same, "nothing to put together: the same list")
assert(table.concat(SeriesCase.members({ "f2", "d2", "a", "dx", "d1" }, "dune", of), " ") == "d1 d2 dx", "what is in one")
assert(#SeriesCase.members({ "a", "f1" }, "dune", of) == 0, "nothing of it is left")

-- The pages, measured a few books at a time.
local files = { ["/a.epub"] = { 1, 10 }, ["/b.epub"] = { 2, 10 }, ["/c.txt"] = { 22000, 10 }, ["/d.pdf"] = { 5, 10 } }
local clock, queue, opened, store, saves = 0, {}, 0, { sizes = { ["/b.epub"] = { 2, 10, 77 } } }, 0
package.preload["libs/libkoreader-lfs"] = function() return {
    attributes = function(f, what)
        if what == "mode" then return files[f] and "file" or "directory" end
        return files[f] and files[f][what == "size" and 1 or 2]
    end, mkdir = function() end } end
package.preload["datastorage"] = function() return { getDataDir = function() return "/data" end } end
package.preload["luasettings"] = function() return { open = function() return {
    readSetting = function() return store.sizes end, saveSetting = function(_, _k, v) store.sizes = v end, flush = function() saves = saves + 1 end } end } end
package.preload["ffi/archiver"] = function() return { Reader = { new = function() return {
    open = function() opened = opened + 1 clock = clock + 100 return true end,
    iterate = function() local done = false return function() if not done then done = true return { path = "text/1.xhtml", size = 220000 } end end end,
    close = function() end } end } } end
package.preload["ui/uimanager"] = function() return { scheduleIn = function(_, _s, f) queue[#queue + 1] = f end } end
package.preload["ui/time"] = function() return { now = function() return clock end, to_ms = function(t) return t end } end
local BookLen = require("lumina.data.booklen")
local function step() table.remove(queue, 1)() end
assert(BookLen.guess("/a.epub") == nil and BookLen.guess("/b.epub") == 77, "only what was measured before")
local drawn, all, go_on = 0, { "/a.epub", "/b.epub", "/c.txt", "/d.pdf" }, true
local function later() BookLen.measureLater(all, function() return go_on end, function() drawn = drawn + 1 end) end
later() later()
assert(#queue == 1 and opened == 0, "one at a time, and not at once")
step()
assert(opened == 1 and #queue == 1 and drawn == 0 and BookLen.guess("/a.epub") == nil, "it rests after a slow book, and nothing changes yet")
step()
assert(drawn == 1 and saves == 1 and BookLen.guess("/a.epub") == 100 and BookLen.guess("/c.txt") == 10, "all known at the end, kept once")
assert(opened == 1 and BookLen.guess("/b.epub") == 77 and BookLen.guess("/d.pdf") == nil, "the ones known are not read again")
later()
assert(#queue == 0, "nothing left to look at")
-- It stops when something else is on the screen, keeps what it has, and goes on another time.
files["/e.epub"], files["/f.epub"], all = { 1, 1 }, { 1, 1 }, { "/e.epub", "/f.epub" }
later() step() go_on = false step()
assert(BookLen.guess("/e.epub") == 100 and BookLen.guess("/f.epub") == nil and #queue == 0, "stopped half way")
go_on = true later() step()
if #queue > 0 then step() end
assert(BookLen.guess("/f.epub") == 100, "and finished later")
print("ok")
