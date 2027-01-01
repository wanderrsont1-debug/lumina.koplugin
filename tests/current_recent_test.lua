-- Run from the plugin folder: luajit tests/current_recent_test.lua
-- The two books opened before the last one, for the card of the current book (LuminaHomeData.others).
package.path = "./?.lua;" .. package.path
for _i, name in ipairs({ "libs/libkoreader-lfs", "lumina.data.finished", "lumina.data.library", "lumina.data.perf", "lumina.data.stats" }) do
    package.preload[name] = function() return {} end
end
local states = {}
package.preload["lumina.data.current_book"] = function() return { state = function(file, known)
    local s = states[file]
    if s == "done" then return 1, true end
    if s == "onhold" then return known, false, true end
    return known, false
end } end
local others = require("lumina.data.home").others

local function book(file, percent, next) return { file = file, percent = percent, next = next } end
local function names(list)
    local out = {}
    for i, b in ipairs(list or {}) do out[i] = b.file .. ":" .. b.part end
    return table.concat(out, " ")
end
local function check(want, reading) local got = names(others(reading)) assert(got == want, got .. "   and not   " .. want) end

do local list = { book("a", 0.1), book("b", 0.5) } assert(others(list)[1].book == list[2], "the whole of it, for the card that shows one at a time") end
check("b:0.5 c:0.25", { book("a", 0.1), book("b", 0.5), book("c", 0.25), book("d", 0.1) })      -- in the order they were opened, two
states = { b = "done", d = "done" }
check("c:0.25 e:0.75", { book("a", 0.1), book("b", 0.5), book("c", 0.25), book("d", 1), book("e", 0.75) })      -- not the finished ones
states = { a = "done" }
check("b:0.5", { book("a", 1), book("n", 0, true), book("b", 0.5) })      -- nor the next volume, which the card offers already
states = { b = "onhold" }
check("b:0.5 c:0", { book("a", 0.1), book("b", 0.5), book("c") })      -- on hold, and opened but not read, are there
states = {}
check("b:1", { book("a", 0.1), book("b", 1.2) })      -- a bar is never longer than its place
states = { b = "done" }
for _i, reading in ipairs({ {}, { book("a", 0.1) }, { book("a", 0.1), book("b", 1) } }) do
    assert(others(reading) == nil, "with none the card is the one it always was")
end
assert(others(nil) == nil)
print("ok")
