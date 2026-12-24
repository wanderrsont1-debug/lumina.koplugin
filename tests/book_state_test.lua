-- Run from the plugin folder: luajit tests/book_state_test.lua
-- How a book is in the lists, as icons or as words (lumina/ui/book_state.lua).
package.path = "./?.lua;" .. package.path
local look = "tags"
local screen = { scaleBySize = function(_, n) return n end }
package.preload["device"] = function() return { screen = screen } end
package.preload["ffi/blitbuffer"] = function() return { COLOR_BLACK = "black", COLOR_WHITE = "white", Color8 = function(g) return g end } end
package.preload["ui/geometry"] = function() return { new = function(_, o) return o end } end
local Class = {}
function Class:extend(o) o = o or {} o.__index = o return setmetatable(o, { __index = self }) end
function Class:new(o) return setmetatable(o or {}, self) end
Class.__index = Class
package.preload["ui/widget/widget"] = function() return Class end
package.preload["ui/widget/textwidget"] = function() return Class:extend{} end
package.preload["lumina.i18n"] = function() return function(s) return s end end
package.preload["lumina.data.prefs"] = function() return { choice = function(name) assert(name == "state_look") return look end } end
package.preload["lumina.ui.widgets"] = function() return { secondaryFace = function(n) return n end, subtitleColor = function() return "grey" end } end
package.preload["lumina.ui.marks"] = function() return {} end
package.preload["lumina.ui.pictures"] = function() return {} end
package.preload["lumina.ui.rounded"] = function() return {} end
local State = require("lumina.ui.cover_progress").state
local BookState = require("lumina.ui.book_state")

assert(BookState.usual(), "the tags and the bar, until something else is chosen")
look = "words"
assert(not BookState.usual())
assert(BookState.widget(nil, 100) == nil, "a book that was not started says nothing")
for _i, c in ipairs({
    { State(0.62), false, "62%" }, { State(0.62), true, "62%" }, { State(0.001), true, "1%" },
    { State(1, true), true, "Read", true }, { State(0.3, true, true), true, "Read", true },
    { State(0.2, false, true), true, "On hold" }, { State(0.2, false, true), false, "On hold  \u{00B7}  20%" },
    { State(nil, false, true), false, "On hold" }, { State(nil, false, false, true), true, "Up next", true },
}) do
    local w = BookState.widget(c[1], 100, c[2])
    assert(w.text == c[3], w.text .. " and not " .. c[3])
    assert((w.bold == true) == (c[4] == true) and w.fgcolor == (c[4] and "black" or "grey") and w.max_width == 100, c[3])
end
look = "signs"
local small, large = BookState.widget(State(0.5), 100), BookState.widget(State(0.5), 100, true)
assert(small:getSize().w < large:getSize().w and small.text == nil, "an icon, larger when it is alone")
print("ok")
