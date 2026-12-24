-- tests/reading_only_test.lua — looking at a book writes nothing, and small things read from it are right.
-- Run from the plugin folder: luajit tests/reading_only_test.lua
package.path = "./?.lua;" .. package.path
local function fake(name, value) package.preload[name] = function() return value end end
fake("lumina.i18n", setmetatable({}, { __call = function(_, s) return s == "%B %e, %Y" and "%e de %B de %Y" or s end }))
fake("logger", { warn = function() end, dbg = function() end })
fake("ffi/blitbuffer", {})
fake("libs/libkoreader-lfs", { attributes = function() return nil end })
fake("datetime", { longMonthTranslation = { January = "Janeiro" } })
fake("lumina.data.bookinfo", { get = function() end })
fake("lumina.data.prefs", { get = function() end })
G_reader_settings = { readSetting = function(_, _key, default) return default end }

-- In KOReader DocSettings:close() writes the sidecar, like flush().
local written = 0
local settings = {
    summary = { status = "reading", rating = 4, note = "good" }, doc_props = { title = "Emma" },
    percent_finished = 0.4, doc_pages = 300, partial_md5_checksum = "abc",
    annotations = { { text = "a line", page = 1, datetime = "2026-01-05 21:15:03" } },
}
local function write() written = written + 1 end
fake("docsettings", {
    open = function()
        return { data = settings, readSetting = function(_, key) return settings[key] end, close = write, flush = write,
                 saveSetting = function() end, delSetting = function() end, has = function(_, k) return settings[k] ~= nil end }
    end,
    hasSidecarFile = function() return true end,
    findCustomMetadataFile = function() end,
})

local Library = require("lumina.data.library")
local info = Library.getDocInfo("/b/Emma.epub")
assert(info and info.percent == 0.4 and info.md5 == "abc", "the progress must be read")
assert(require("lumina.data.review").get("/b/Emma.epub"), "the review must be read")
assert(require("lumina.data.metadata").originals("/b/Emma.epub").title == "Emma", "the book's own title")
require("lumina.data.stable_pages").choice("/b/Emma.epub")
require("lumina.data.stable_pages").shown("/b/Emma.epub")
local Annotations = require("lumina.data.annotations")
assert(#Annotations.load("/b/Emma.epub") == 1, "the annotation must be read")
assert(written == 0, "only looking at a book wrote its sidecar " .. written .. " time(s)")

-- A favorite is saved: KOReader's addItem only changes the list in memory.
local coll, saved = {}, nil
fake("readcollection", {
    default_collection_name = "favorites", coll = { favorites = coll },
    isFileInCollection = function(_, file) return coll[file] ~= nil end,
    addItem = function(_, file) coll[file] = {} end,
    removeItem = function(_, file) coll[file] = nil end,
    write = function(_, names) saved = names end,
})
fake("lumina.data.chips", { collectionKey = function() return "favorites" end })
local Review = require("lumina.data.review")
assert(Review.setFavorite("/b/Emma.epub", true) and saved and saved.favorites, "a favorite must be written")
assert(Review.setFavorite("/b/Emma.epub", false) and not coll["/b/Emma.epub"], "and taken out")

-- The times KOReader writes, in its three formats.
local parse = require("lumina.data.chapter_left").parseDuration
for text, seconds in pairs({ ["12m"] = 720, ["1h 5m"] = 3900, ["1h05'"] = 3900, ["12'"] = 720, ["1:05"] = 3900 }) do
    assert(parse(text) == seconds, text .. " read as " .. tostring(parse(text)))
end

-- The statistics time the pages of the layout, not the stable ones.
local asked
fake("lumina.data.stats", { secondsLeft = function(list) asked = list[1].pages return { abc = 60 } end })
assert(require("lumina.data.current_book").secondsLeft("/b/Emma.epub", 0.4, 100) == 60 and asked == 300,
    "time left counted on " .. tostring(asked) .. " pages")

assert(Annotations.formatDate("2026-01-05 21:15:03") == "5 de janeiro de 2026 · 21:15",
    Annotations.formatDate("2026-01-05 21:15:03"))
assert(Annotations.formatDate("someday") == "someday", "a date that cannot be read stays as it is")
print("ok")
