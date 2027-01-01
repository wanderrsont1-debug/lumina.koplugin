-- Run from the plugin folder: luajit tests/series_case_test.lua
-- The volumes of a series together among the books (Settings > Books and covers > Gather the volumes of a series).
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
print("ok")
