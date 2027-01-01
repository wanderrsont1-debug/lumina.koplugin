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
package.preload["ui/widget/overlapgroup"] = function() return Class:extend{} end
package.preload["ui/widget/textwidget"] = function() return Class:extend{} end
package.preload["lumina.i18n"] = function() return function(s) return s end end
local progress = true
package.preload["lumina.data.prefs"] = function() return { choice = function(name) assert(name == "state_look") return look end, showsProgress = function() return progress end } end
package.preload["lumina.ui.widgets"] = function() return { secondaryFace = function(n) return n end, subtitleColor = function() return "grey" end } end
package.preload["lumina.data.covers"] = function() return {} end
package.preload["lumina.ui.cover_labels"] = function() return {} end
package.preload["lumina.ui.cover_title"] = function() return {} end
package.preload["lumina.ui.marks"] = function() return {} end
package.preload["lumina.ui.pictures"] = function() return {} end
package.preload["lumina.ui.rounded"] = function() return { cover = function(file, w, h, o) assert(o.fill) return { file = file, w = w, h = h } end } end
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
-- on the cover, as in the grids: not in the dense list, and not while the progress on the covers is off
assert(BookState.cover("a", 60, 90, "rows", { state = State(0.5) }).file == "a", "the other ways leave the cover alone")
look = "on_cover"
assert(BookState.look("rows") == "on_cover" and BookState.look("roomy") == "on_cover" and not BookState.usual("rows"))
assert(BookState.look("dense") == "tags" and BookState.usual("dense"), "a cover of the dense list is too small")
local CoverProgress, asked = require("lumina.ui.cover_progress"), nil
CoverProgress.cover = function(file, w, h, state, o) asked = { state = state, o = o } return { file = file }, state and state.done and { mark = true } or nil end
CoverProgress.markSize = function() return 20 end
local half = BookState.cover("a", 60, 90, "rows", { state = State(0.5), pages = 300, favorite = true })
assert(half.file == "a" and asked.o.title == nil and asked.state.pct == 0.5 and asked.o.pages == 300 and asked.o.favorite and asked.o.volume == nil, "the row tells the volume already")
local done = BookState.cover("a", 60, 90, "roomy", { state = State(1, true) })
assert(done[1].file == "a" and done[2].more.mark and done[2].more_size == 20 and done.dimen.w == 60 and done.dimen.h == 90, "with its mark in the corner")
asked = nil
assert(BookState.cover("a", 30, 44, "dense", { state = State(0.5) }).file == "a" and asked == nil)
progress = false
assert(BookState.look("rows") == "tags" and BookState.cover("a", 60, 90, "rows", { state = State(0.5) }).w == 60 and asked == nil, "nothing on the covers: the usual bar")
print("ok")
