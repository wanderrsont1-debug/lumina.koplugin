-- Run from the plugin folder: luajit tests/search_window_test.lua
-- The Search window and the ones that add books to a collection or a folder (ui/collection_editor.lua): Search has the head of the
-- other windows, the title at the left and the X at the right; the books are in the rows of the lists; and a letter that is typed
-- never waits for a book to be measured.
package.path = "./?.lua;" .. package.path
local W, H = 1272, 1696
local function U(n) return n * 2 end
local screen = { scaleBySize = function(_, n) return U(n) end, getWidth = function() return W end, getHeight = function() return H end }
local G = {}
G.__index = G
function G:new(o) return setmetatable(o, self) end
function G:copy() return G:new{ x = self.x, y = self.y, w = self.w, h = self.h } end
local texts, icons, rows, lines, filled, asked, opened, closed, sheet = {}, {}, {}, 0, {}, 0, nil, false, nil
local later, field, dirty = nil, 0, {}
local function widget(size) return { new = function(_, o) o.getSize = size or function() return o.dimen or { w = 0, h = 0 } end o.free = function() end return o end } end
local function box(w, h) return { getSize = function() return { w = w, h = h } end, free = function() end } end
local kb
local fakes = {
    ["device"] = { screen = screen, hasKeys = function() return false end, isTouchDevice = function() return false end },
    ["ffi/blitbuffer"] = { Color8 = function(n) return n end, COLOR_WHITE = 255, COLOR_BLACK = 0, COLOR_LIGHT_GRAY = 0xCC },
    ["ui/geometry"] = G, ["ui/gesturerange"] = widget(),
    ["ui/widget/container/inputcontainer"] = { extend = function(_, class) class.new = function(self, o) setmetatable(o, { __index = self }) o:init() return o end return class end },
    ["ui/widget/linewidget"] = { new = function(_, o) if o.dimen.w > U(10) then lines = lines + 1 end return box(o.dimen.w, o.dimen.h) end },
    ["ui/widget/textwidget"] = { new = function(_, o) texts[#texts + 1] = o.text return box(#o.text * 16, 40) end },
    ["ui/uimanager"] = { setDirty = function(_, _w, how) dirty[#dirty + 1] = type(how) == "function" and { how() } or { how } end,
        scheduleIn = function(_, _s, fn) assert(not later, "one at a time") later = fn end, unschedule = function(_, fn) if later == fn then later = nil end end, show = function() end, close = function() closed = true end },
    ["lumina.i18n"] = function(s) return s end,
    ["lumina.data.booklang"] = { languages = function() return {} end }, ["lumina.data.booktype"] = { available = function() return {} end },
    ["lumina.data.names"] = { lower = string.lower }, ["lumina.data.covers"] = { ensure = function() end },
    ["lumina.data.mybooks"] = {
        matching = function(list) return list end,  arrange = function(list) return list end, getBooks = function() return {} end,
        resolve = function(list) for _i, b in ipairs(list) do b.status, b.md5, b.percent = "reading", "m" .. b.file, 0.4 end return list end,
    },
    ["lumina.data.stats"] = { secondsLeft = function(list) asked = asked + 1 local out = {} for _i, b in ipairs(list) do out[b.md5] = 3600 end return out end },
    ["lumina.ui.keyboard"] = { PAUSE = 0.4, drawField = function(_, _slot, _box, region) assert(region.h < U(48)) field = field + 1 end, new = function(o) kb = { on = o, reset = function() end, free = function() end, height = function() return 700 end, build = function() return box(W, 700) end } return kb end },
    ["lumina.ui.option_sheet"] = { iconWidget = function(name, size) icons[#icons + 1] = name return box(size, size) end },
    ["lumina.ui.view_sheet"] = { show = function(o) sheet = o end },
    ["lumina.ui.reader"] = { tapOpen = function(_, file) opened = file end },
    ["lumina.ui.book_state"] = { look = function() return "tags" end, cover = function(_, w, h) return box(w, h) end }, ["lumina.ui.cover_progress"] = { state = function() end },
    ["lumina.data.review"] = { isFavorite = function() return false end },
    ["lumina.ui.usual_row"] = { fill = function(list, books) filled[#filled + 1] = { n = #list, whole = books ~= nil } end,
        facts = function() return { "300 pages" } end, build = function(o) rows[#rows + 1] = o return box(o.w, o.h) end },
    ["lumina.ui.widgets"] = { face = function(n) return n end, titleFace = function(n) return n end, secondaryFace = function(n) return n end, subtitleColor = function() return 0 end,
        fixed = function(w, h) return box(w, h) end, pageBar = function(b) return box(b.w, b.h) end, registerBarDrag = function() end,
        icon = function(name, size) icons[#icons + 1] = name return box(size, size) end, customIcon = function(_, size) return box(size, size) end },
}
for _i, name in ipairs({ "centercontainer", "framecontainer", "leftcontainer", "rightcontainer" }) do fakes["ui/widget/container/" .. name] = widget() end
for _i, name in ipairs({ "horizontalgroup", "horizontalspan", "overlapgroup", "verticalgroup", "verticalspan" }) do fakes["ui/widget/" .. name] = widget() end
for name, fake in pairs(fakes) do package.preload[name] = function() return fake end end
local Editor = require("lumina.ui.collection_editor")

local shown
fakes["ui/uimanager"].show = function(_, w) shown = w end
local function open(o)
    texts, icons, rows, lines, filled, asked, closed, opened = {}, {}, {}, 0, {}, 0, false, nil
    o.books = {}
    for i = 1, 14 do o.books[i] = { file = "/home/books/Author/" .. i .. ".epub", title = "Book " .. i, authors = "Author", series = "Saga", series_index = i } end
    Editor.show(o)
    return shown
end
local function has(list, what) for _i, x in ipairs(list) do if x == what then return true end end return false end
local function tap(w, x, y) texts, icons, rows, lines, filled = {}, {}, {}, 0, {} w:onTapEditor(nil, { pos = { x = x, y = y } }) end

-- ── Search ──
local s = open{ mode = "search", title = "Search" }
assert(has(texts, "Search") and has(icons, "close"), "the title and an X")
assert(not has(texts, "Close") and not has(texts, "Cancel") and not has(texts, "Add"), "and no words around the title")
assert(#rows >= 2 and lines == #rows - 1, "a grey line between the books, and none under the last one")
assert(rows[1].title == "Book 1" and rows[1].author == "Author" and rows[1].series == "Saga" and rows[1].facts[1] == "300 pages" and rows[1].state.pct == 0.4, "what the lists tell")
assert(not has(icons, "square"), "nothing to tick")
-- the keyboard is up: nothing is measured nor asked to the statistics
assert(#filled == 1 and not filled[1].whole and asked == 0 and rows[1].left == nil, "a letter does not wait")
-- a letter: only the field is drawn, and the books when the typing pauses
filled, rows, dirty = {}, {}, {} kb.on.on_insert("b") s:redraw(true, false)
assert(field == 1 and #filled == 0 and #rows == 0 and #dirty == 0 and later, "the letter, at once, and nothing else")
kb.on.on_insert("o") s:redraw(true, false) assert(field == 2 and #rows == 0 and later)
later = (function(fn) later = nil fn() return later end)(later)
assert(filled[1].n > 0 and not filled[1].whole and asked == 0 and #rows > 0 and #dirty == 1 and dirty[1][1] == "ui" and not later)
-- the books that were waiting are looked for before anything that needs them
kb.on.on_insert("zz") s:redraw(true, false) assert(#s.books_shown > 0)
s:goToPage(1) assert(not later and #s.books_shown == 0 and s.pages == 1, "a page of what was typed, and not of what was there")
for _i = 1, 3 do kb.on.on_delete() end s:redraw(true, false) assert(later)
-- it goes down: all of it is told, once for each book
rows, filled = {}, {} s:setFocus(nil) assert(not later and #s.books_shown == 14)
assert(#filled == 1 and filled[1].whole and filled[1].n == #rows and asked == 1 and rows[1].left == 3600, "the time left, as in the Library")
filled = {} s:build() assert(#filled == 0 and asked == 1, "read once")
s:goToPage(2) assert(#filled == 1 and filled[1].whole and asked == 2, "and the books of the next page")
-- the X, and not the title
tap(s, U(60), U(56)) assert(not closed, "the title is not a button")
tap(s, W - U(31), U(56)) assert(closed, "the X closes it") closed = false
tap(s, W - 1, U(34)) assert(closed, "and so does the corner")
tap(s, U(200), s.y_list + 10) assert(opened, "a book opens")

-- ── Books for a collection ──
s = open{ mode = "add", title = "Add to Classics" }
assert(has(texts, "Cancel") and has(texts, "Add") and not has(icons, "close"), "here there is something to finish")
assert(has(icons, "square") and rows[1].series == "Saga" and asked == 1)
tap(s, U(200), s.y_list + 10) assert(s:countSelected() == 1 and has(icons, "square-dot") and has(texts, "Add (1)") and not opened)
assert(#filled == 0, "a tick does not read the books again")
tap(s, U(40), U(56)) assert(closed, "Cancel, at the left")

-- ── Books for a folder: where each one is now ──
s = open{ mode = "add", title = "Move to Classics", action_label = "Move", show_path = true, root = "/home/books" }
assert(rows[1].facts[1] == "/Author" and rows[1].series == nil, tostring(rows[1].facts[1]))
s = open{ mode = "new", title = "New collection" }
assert(has(texts, "Create") and #filled == 1 and not filled[1].whole, "the name is being typed")
local function right(o) return o.w + math.floor(o.h / 1.5) end      -- (the cover and the text: the rows are not as high in each)
local ticked = right(rows[1])
open{ mode = "search", title = "Search" }
assert(right(rows[1]) - ticked >= U(40), "with no tick there is more room: " .. right(rows[1]) .. " and " .. ticked)

-- The orders: the one of the books that were added last has its name
s:showAdjust() assert(sheet.usual == "added_newest" and sheet.alpha.selected == "az")
print("ok")
