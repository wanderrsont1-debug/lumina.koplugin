-- Run from the plugin folder: luajit tests/cover_progress_test.lua
-- What a cover says of its book: how far it is, in its labels while it is being read and in a round mark once there is something else
-- to say; and its volume and the ribbon of the favorites, whatever is said of the rest.
package.path = "./?.lua;" .. package.path
local shows, off, told, picture = true, {}, nil, true
local Widget = {}
function Widget:extend(o) o = o or {} self.__index = self return setmetatable(o, self) end
function Widget:new(o) return self.extend(self, o) end
package.preload["ui/widget/widget"] = function() return Widget end
package.preload["ui/widget/textwidget"] = function() return {} end
package.preload["ui/geometry"] = function() return { new = function(_, o) return o end } end
package.preload["ffi/blitbuffer"] = function() return { COLOR_BLACK = 0, COLOR_WHITE = 255, Color8 = function(n) return n end } end
package.preload["device"] = function() return { screen = { scaleBySize = function(_, n) return math.ceil(n * 2) end } } end
package.preload["lumina.data.prefs"] = function() return { showsProgress = function() return shows end } end
package.preload["lumina.ui.widgets"] = function() return { makeCover = function() return {} end, outlineWidth = function() return 2 end } end
package.preload["lumina.data.covers"] = function() return { get = function() return picture or nil end } end
package.preload["lumina.ui.cover_title"] = function() return { height = function(w, h) assert(w == 257 and h == 387, "inside the outline") return 60 end } end
package.preload["lumina.ui.marks"] = function() return {} end
package.preload["lumina.ui.pictures"] = function() return {} end
package.preload["lumina.ui.rounded"] = function() return { wrap = function(child) return child end } end
package.preload["lumina.ui.cover_labels"] = function() return {
    shown = function(name) return not off[name] end, wrap = function(cover, o) told = o return cover end,
} end
local CoverProgress = require("lumina.ui.cover_progress")

local BOOK = { volume = 2, favorite = true, pages = 336 }
-- The labels of the cover, as a text, and its mark.
local function says(state, book)
    local _cover, mark = CoverProgress.cover("a", 261, 391, state, book)
    local out = {}
    for _i, name in ipairs({ "volume", "favorite", "percent", "pages" }) do
        if told[name] then out[#out + 1] = name end
    end
    return table.concat(out, " "), mark
end
local function check(state, book, want, marked, why)
    local got, mark = says(state, book)
    assert(got == want and (mark ~= nil) == marked, why .. ": " .. got)
end
local reading, read = CoverProgress.state(0.5), CoverProgress.state(1, true)
local hold, following = CoverProgress.state(0.3, false, true), CoverProgress.state(nil, false, false, true)
assert(CoverProgress.state(0, false, false, false) == nil, "nothing to tell of a book that was not started")

check(reading, BOOK, "volume favorite percent pages", false, "being read: all of them, and no mark")
assert(told.percent == "50%" and told.pages == 336 and told.volume == 2)
check(hold, BOOK, "volume favorite percent", true, "on hold: the percentage and the mark")
check(CoverProgress.state(nil, false, true), BOOK, "volume favorite", true, "on hold, nobody knows how far")
check(read, BOOK, "volume favorite", true, "read: the mark")
check(following, BOOK, "volume favorite", true, "the next of its series: the mark")
check(nil, BOOK, "volume favorite", false, "not started, or in selection mode")
check(reading, nil, "percent", false, "nothing else is known of the book")
check(reading, { pages = 0 }, "percent", false, "no pages")

-- Each one has its switch.
for _i, name in ipairs({ "volume", "favorite", "percent", "pages" }) do
    off = { [name] = true }
    check(reading, BOOK, (("volume favorite percent pages"):gsub(name, ""):gsub("  ", " "):gsub("^ ", ""):gsub(" $", "")), false, "without " .. name)
end
off = { volume = true, favorite = true, percent = true, pages = true }
check(reading, BOOK, "", false, "none of them")
check(read, BOOK, "", true, "and the marks stay")
off = {}

-- With the progress turned off, only the volume and the favorite.
shows = false
for _i, state in ipairs({ reading, read, hold, following }) do check(state, BOOK, "volume favorite", false, "off") end

-- The title, whatever the progress says: how much of the foot it takes. Not on a cover that is drawn, which is the title already.
local function strip(book) local _c, _m, h = CoverProgress.cover("a", 261, 391, read, book) return h, told.title end
for _i, on in ipairs({ true, false }) do
    shows = on
    local h, title = strip({ title = "Dune" })
    assert(h == 60 and title == "Dune")
end
assert(strip({}) == 0 and strip({ title = " " }) == 0 and told.title == nil and strip(nil) == 0, "nothing to say")
picture = false
assert(strip({ title = "Dune" }) == 0 and told.title == nil, "no picture: the drawn cover has it")
print("ok")
