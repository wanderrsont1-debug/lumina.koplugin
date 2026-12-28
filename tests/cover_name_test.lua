-- Run from the plugin folder: luajit tests/cover_name_test.lua
-- What is written under a cover in the grids (ui/cover_name.lua): what it says in each place, its height and its room.
package.path = "./?.lua;" .. package.path
local look = "off"
local Any = { extend = function(self, o) o = o or {} o.__index = o return setmetatable(o, { __index = self }) end,
    new = function(self, o) o = setmetatable(o or {}, { __index = self }) if o.init then o:init() end return o end }
local freed = 0
local function text() return { new = function(_, o)
    o.getSize = function() return { w = math.min(#o.text * 10, o.max_width or math.huge), h = 20 } end
    o.free = function() freed = freed + 1 end
    return o end } end
package.preload["device"] = function() return { screen = { scaleBySize = function(_, n) return n * 2 end } } end
package.preload["ui/geometry"] = function() return Any end
package.preload["ui/widget/widget"] = function() return Any end
package.preload["ui/widget/textwidget"] = text
package.preload["lumina.i18n"] = function() return function(s) return s end end
package.preload["lumina.data.prefs"] = function() return { nameLook = function() return look end } end
package.preload["lumina.data.names"] = function() return { lower = function(s) return (s:lower():gsub("Ç", "ç")) end } end
package.preload["lumina.ui.widgets"] = function()
    local function face(size) return { size = size } end
    return { titleFace = face, secondaryFace = face, subtitleColor = function() return 1 end }
end
-- (the real way of finding the number in a title; how a title is cut has a test of its own)
package.preload["ffi/blitbuffer"] = function() return { Color8 = function(v) return v end } end
package.preload["ui/widget/textboxwidget"] = text
package.preload["lumina.ui.pictures"] = function() return { paper = function() return 255 end } end
local Title = require("lumina.ui.volume_title")
Title.line = function(title) return title end
Title.box = function(title, _face, w, lines) return { text = title, w = w, lines = lines, free = function() freed = freed + 1 end } end
local Name = require("lumina.ui.cover_name")

local function says(id, o)
    local first, second = Name.of(id, o)
    return tostring(first) .. (second and " / " .. second or "")
end
local function check(want, got) if got ~= want then error(tostring(got) .. "   and not   " .. tostring(want), 2) end end
local function book(o) return setmetatable(o, { __index = { title = "Messias de Duna", author = "Frank Herbert", series = "Duna", volume = 2 } }) end

-- ── What it says ──
check("Messias de Duna / Frank Herbert", says("by_place", book{}))
check("Vol. 2 / Messias de Duna", says("by_place", book{ place = "series" }))
check("Messias de Duna", says("by_place", book{ place = "author" }))
check("Messias de Duna", says("title", book{ place = "series" }))
check("Frank Herbert", says("author", book{ place = "author" }))
check("Vol. 2", says("volume", book{}))
check("nil", says("off", book{}))
-- a volume of its own, and one between two
check("Vol. 1.5 / Messias de Duna", says("by_place", book{ volume = 1.5, place = "series" }))
check("Vol. 3", says("volume", book{ volume = "3" }))
-- what is missing
local bare = { title = "Emma" }
check("Emma", says("by_place", bare))
check("nil", says("volume", bare))
check("nil", says("author", { title = "Emma", author = " " }))
check("Emma", says("by_place", { title = "Emma", place = "series" }))
check("Jane Austen", says("by_place", { title = "", author = "Jane Austen" }))
check("nil", says("by_place", {}))
-- in a series, the title does not say its name and its number again
for title, want in pairs({
    ["Naruto 3"] = "Vol. 3", ["Naruto, Vol. 3"] = "Vol. 3", ["NARUTO (Volume 3)"] = "Vol. 3", ["Naruto #03"] = "Vol. 3",
    ["Naruto, Vol. 3: Pelos Sonhos"] = "Vol. 3 / Pelos Sonhos", ["Naruto, Vol. 3 \u{2013} Pelos Sonhos"] = "Vol. 3 / Pelos Sonhos",
    ["Naruto"] = "Vol. 3 / Naruto", ["O Livro de Naruto 3"] = "Vol. 3 / O Livro de Naruto 3",
}) do check(want, says("by_place", { title = title, series = "Naruto", volume = 3, place = "series" })) end

-- ── Its height: the same under every cover, whatever the book has ──
check(0, Name.height())
assert(Name.make(100, bare) == nil, "nothing when it is off")
look = "by_place"
local two = Name.height()
look = "title" check(two, Name.height())
look = "volume" local one = Name.height()
look = "author" check(one, Name.height())
assert(one > 0 and two > one, "one line and two")

-- ── The widget ──
look = "by_place"
local w = Name.make(100, book{})
assert(#w == 2 and not w.box and w[1].bold and not w[2].bold and w:getSize().h == two and w:getSize().w == 100, "the title over the author")
w = Name.make(100, book{ place = "author" })
assert(w.box and w.box.lines == 2 and #w == 0, "a title alone has the two lines")
freed = 0 w:free() check(1, freed)
w = Name.make(100, { title = "Naruto 3", series = "Naruto", volume = 3, place = "series" })
assert(w, "the volume alone")
look = "volume"
assert(Name.make(100, bare) == nil, "no volume, nothing")
w = Name.make(100, book{})
assert(#w == 1 and not w.box, "one line")
freed = 0 w:free() check(1, freed)

-- When it tells the volume, the label on the cover does not (see cover_labels.lua).
assert(Name.tellsVolume("series") and Name.tellsVolume(nil), "volume: everywhere")
look = "by_place"
assert(Name.tellsVolume("series") and not Name.tellsVolume("author") and not Name.tellsVolume(nil), "automatic: only in a series")
look = "off"
assert(not Name.tellsVolume("series"))

-- ── Its room: up to the next cover, up to the end of the row, and no more than a column when it is alone ──
local row = { { x = 0, w = 200 }, { x = 300, w = 200 }, { x = 600, w = 200 } }
check(280, Name.room(row, 1, 850, 300))
check(250, Name.room(row, 3, 850, 300))
check(280, Name.room({ row[1] }, 1, 850, 300))
check(200, Name.room({ { x = 0, w = 200 }, { x = 205, w = 200 } }, 1, 850, 300))
print("cover_name_test: ok")
