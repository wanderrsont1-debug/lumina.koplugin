-- Run from the plugin folder: luajit tests/synopsis_test.lua
-- The synopsis shown in the roomy lists (data/synopsis.lua): where it comes from, how it is cleaned and what is kept.
package.path = "./?.lua;" .. package.path
local custom, original, read, asked = {}, {}, {}, 0
package.preload["util"] = function() return { htmlToPlainTextIfHtml = function(s) return (s:gsub("<br/>", "\n"):gsub("<[^>]+>", "")) end } end
package.preload["lumina.data.metadata"] = function()
    return { custom = function(f) asked = asked + 1 return { description = custom[f] } end,
        originals = function(f) return { description = original[f] } end }
end
package.preload["bookinfomanager"] = function()
    return { getBookInfo = function(_, f, cover) assert(cover == false, "never the cover") return read[f] end }
end
local Synopsis = require("lumina.data.synopsis")

read.a = { has_meta = "Y", description = "<p>One  book</p><br/>\n and\194\160more " }
assert(Synopsis.of("a") == "One book and more", "one paragraph, with no tags")
custom.b, read.b = "Mine", { has_meta = "Y", description = "The file's" }
assert(Synopsis.of("b") == "Mine", "the correction goes first")
custom.c, read.c = "", { has_meta = "Y", description = "The file's" }
assert(Synopsis.of("c") == nil, "emptied on purpose")
original.d = "From the sidecar"
assert(Synopsis.of("d") == "From the sidecar", "the cover browser has not read it")
assert(Synopsis.of(nil) == nil and Synopsis.of("nothing") == nil)

-- Remembered, also when there is none; but not when the cover browser may still read it.
local function reads(n, f) local before = asked f() assert(asked - before == n, (asked - before) .. " reads, not " .. n) end
read.e = { cover_fetched = "Y" }
reads(0, function() Synopsis.of("a") Synopsis.of("c") end)
reads(1, function() Synopsis.of("e") Synopsis.of("e") end)
reads(2, function() Synopsis.of("late") Synopsis.of("late") end)
read.late = { has_meta = "Y", description = "Here it is" }
assert(Synopsis.of("late") == "Here it is")
custom.a = "Changed"
assert(Synopsis.of("a") == "One book and more")
Synopsis.forget("a")
assert(Synopsis.of("a") == "Changed", "its metadata changed")
Synopsis.forget()
reads(1, function() Synopsis.of("b") end)

-- A long one is cut at a word, never in the middle of a character.
for _i, word in ipairs({ "palavra ", "ção ", "日本語の本" }) do
    read.long = { has_meta = "Y", description = word:rep(1000) }
    Synopsis.forget("long")
    local text = Synopsis.of("long")
    assert(#text <= 910 and #text > 400 and text:sub(-3) == "…", "cut, and it says so: " .. #text)
    assert(not text:gsub("[%z\1-\127\194-\244][\128-\191]*", function(ch)
        local b = ch:byte()
        return #ch == (b < 0x80 and 1 or b < 0xE0 and 2 or b < 0xF0 and 3 or 4) and "" or "?"
    end):find("?", 1, true), "whole characters")
end
print("ok")
