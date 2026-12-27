-- tests/marked_reading_test.lua — a book at 100% is read, unless the reader said that it is being read or on hold (lumina/data/review.lua),
-- and every screen follows the same rule. Run from the plugin folder: luajit tests/marked_reading_test.lua
package.path = "./?.lua;" .. package.path

-- ── What KOReader keeps ──
local books = {}      -- [file] = the settings of its sidecar
local function sidecar(file)
    local data = books[file]
    return data and {
        readSetting = function(_, key) return data[key] end,
        saveSetting = function(_, key, value) data[key] = value end,
        flush = function() data.stamp = (data.stamp or 0) + 1 end,
    }
end
package.preload["docsettings"] = function()
    return { open = function(_, file) return sidecar(file) end, findCustomMetadataFile = function() end }
end
package.preload["ui/widget/booklist"] = function() return { setBookInfoCacheProperty = function() end } end
package.preload["libs/libkoreader-lfs"] = function() return { attributes = function(_, what) return what == "mode" and "file" or 1 end } end
package.preload["lumina.data.migrate"] = function() return { read = function() end } end
-- the real getDocInfo, without the rest of the library
local source = assert(io.open("lumina/data/library.lua")):read("*a")
local body = assert(source:match("\nfunction LuminaLibrary%.getDocInfo%(file%).-\nend\n"))
local Library = { sidecarStamp = function(file) return books[file] and tostring(books[file].stamp or 0) end, invalidate = function() end }
assert(loadstring("local LuminaLibrary = ...\n" .. body))(Library)
Library.getDocInfoCached = Library.getDocInfo
Library.scan = function() return {} end
local MyBooks
Library.forgetBook = function(file) if MyBooks then MyBooks.forget(file) end end
package.preload["lumina.data.library"] = function() return Library end
package.preload["lumina.data.bookinfo"] = function() return { get = function() end, getMap = function() return {} end } end
package.preload["lumina.data.perf"] = function() return { start = function() end, log = function() end } end
for name, m in pairs({ chips = {}, booklang = {}, booktype = {}, genres = {}, booklen = {} }) do package.preload["lumina.data." .. name] = function() return m end end
package.preload["lumina.i18n"] = function() return function(s) return s end end
local reader = {}
package.loaded["apps/reader/readerui"] = reader
G_reader_settings = { readSetting = function() end }

local Review = require("lumina.data.review")
MyBooks = require("lumina.data.mybooks")
local CurrentBook = require("lumina.data.current_book")

local function check(got, want, why) assert(got == want, why .. ": " .. tostring(got) .. " and not " .. tostring(want)) end
-- what each screen says of a book: the lists and covers, Recents, the current book, its own window
local function says(file, want, why)
    local e = MyBooks.entryOf(file)
    local list = e.read and "finished" or e.status
    check(list, want, why .. ", in the lists")
    check(MyBooks.stateOf(file), want, why .. ", in Recents")
    local _pct, done, onhold = CurrentBook.state(file)
    check(done and "finished" or onhold and "onhold" or "reading", want, why .. ", in the current book")
    check(Review.get(file).status, want, why .. ", in its window")
end
local function book(status, pct) books["a"] = { summary = { status = status }, percent_finished = pct } MyBooks.forget("a") end

-- ── Nobody marked it: KOReader itself writes "reading" on every book it opens ──
book("reading", 1) says("a", "finished", "read to the end")
book("reading", 0.4) says("a", "reading", "in the middle")
book("complete", 0.4) says("a", "finished", "marked as finished before the end")
book("abandoned", 1) says("a", "onhold", "on hold at the last page")

-- ── Marked by hand at the last page ──
for _i, from in ipairs({ "reading", "complete", "abandoned" }) do
    book(from, 1)
    assert(Review.setStatus("a", "reading")) says("a", "reading", from .. ", marked as reading")
    assert(Review.setStatus("a", "onhold")) says("a", "onhold", from .. ", then on hold")
    assert(Review.setStatus("a", "reading") and Review.setStatus("a", "finished")) says("a", "finished", from .. ", then finished")
    check(books["a"].summary.lumina_reading, nil, "the mark goes with the status")
end

-- ── Marked, then read again: the end counts once more ──
local at
local function open(file) reader.instance = { document = { file = file }, doc_settings = sidecar(file), rolling = { getLastPercent = function() return at end } } return reader.instance end
local function save(ui) Review.moved(ui) ui.doc_settings:saveSetting("percent_finished", at) ui.doc_settings:flush() MyBooks.forget("a") end
book("complete", 1) Review.setStatus("a", "reading")
at = 1 local ui = open("a") save(ui) says("a", "reading", "opened and closed at the last page")
at = 0.1 save(ui) says("a", "reading", "back at the beginning")
at = 1 save(ui) says("a", "finished", "at the end once more")
-- marked in the middle: the mark is not kept for the end
book("abandoned", 0.5) reader.instance = nil Review.setStatus("a", "reading")
at = 1 save(open("a")) says("a", "finished", "marked in the middle, read to the end")
-- the reader is at the end and has not saved it yet
book("complete", 0.97) at = 1 open("a") Review.setStatus("a", "reading") books["a"].percent_finished = 1 MyBooks.forget("a")
says("a", "reading", "marked in the page of the end")
Review.moved({ doc_settings = sidecar("a") }) says("a", "reading", "a reader that does not say where it is")
print("ok")
