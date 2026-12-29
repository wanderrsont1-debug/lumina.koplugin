-- Run from the plugin folder: luajit tests/recent_parts_test.lua
-- The parts of the Recent chip (lumina/ui/recent_parts.lua): which there are, and what goes in each one.
package.path = "./?.lua;" .. package.path
local status = { a = "reading", b = "finished", c = "onhold", d = "reading", e = "unread" }
package.preload["device"] = function() return { screen = { scaleBySize = function(_s, n) return n end } } end
package.preload["lumina.i18n"] = function() return function(t) return t end end
package.preload["lumina.data.mybooks"] = function() return { stateOf = function(f) return status[f] end } end
for _i, name in ipairs({ "book_row", "canvas", "metrics", "rounded" }) do package.preload["lumina.ui." .. name] = function() return {} end end
local Parts = require("lumina.ui.recent_parts")

local function check(want, got) assert(got == want, tostring(got) .. "   and not   " .. tostring(want)) end
for _i, text in ipairs({ "reading", "onhold", "finished", "reading,finished", "reading,onhold,finished" }) do
    check(text, Parts.write(Parts.read(text)))
end
check("reading,finished", Parts.write({ finished = true, reading = true }))      -- always in the same order
assert(Parts.read(nil) == nil and Parts.read("") == nil and Parts.read("unread") == nil and Parts.write({}) == nil, "none: the usual list")
assert(Parts.all(Parts.read("reading,onhold,finished")) and not Parts.all(Parts.read("reading,onhold")))
assert(Parts.only(Parts.read("onhold")) and not Parts.only(Parts.read("reading,onhold")) and not Parts.only({}), "one alone has no name over it")

local function split(files, set)
    local out = {}
    for i, p in ipairs(Parts.split(files, Parts.read(set))) do out[i] = p.id .. "=" .. table.concat(p.files, "") end
    return table.concat(out, " ")
end
check("reading=ade onhold=c finished=b", split({ "a", "b", "c", "d", "e" }, "reading,onhold,finished"))   -- (opened, at its first page: being read)
check("reading=da finished=b", split({ "d", "b", "c", "a" }, "reading,finished"))
check("", split({ "a", "d" }, "onhold,finished"))                                                          -- a part with no books has no name
print("ok")
