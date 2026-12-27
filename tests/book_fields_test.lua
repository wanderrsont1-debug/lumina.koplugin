-- Run from the plugin folder: luajit tests/book_fields_test.lua
-- What Edit says of a book after it was written into it (ui/book_fields.lua), before the cover browser reads the book again.
package.path = "./?.lua;" .. package.path
local corrected = { publisher = "A House", series = "" }      -- (the series was emptied on purpose)
local book = { title = "Dracula", series = "The old series" }
local Metadata = {
    custom = function() return corrected end, originals = function() return {} end, customCover = function() end, invalidate = function() end,
    extraOriginals = function() return {} end, isEpub = function() return true end,
    writeToBook = function() corrected = {} return true end,
}
local fakes = {
    ["logger"] = { warn = function() end }, ["lumina.i18n"] = function(s) return s end,
    ["lumina.data.book_facts"] = { props = function() return book end }, ["lumina.data.metadata"] = Metadata,
    ["lumina.data.names"] = { lower = string.lower }, ["lumina.data.covers"] = { refreshBook = function() end },
    ["lumina.data.cover_online"] = { isbnFrom = function() end }, ["lumina.ui.editor_text"] = { trim = function(s) return s end },
    ["lumina.ui.toast"] = { working = function() end, dismiss = function() end, show = function() end, error = function(s) error(s) end },
}
for name, fake in pairs(fakes) do package.preload[name] = function() return fake end end
local win = setmetatable({ file = "/books/a.epub", refresh = function() end, forgetFacts = function() end }, { __index = require("lumina.ui.book_fields") })
win:loadMeta()
assert(win:metaValue("publisher") == "A House" and win:metaValue("series") == nil and win:metaValue("title") == "Dracula")
local before = win:allValues()
win:doWriteMeta(true)
assert(win.meta_changed and next(win.meta.custom) == nil)
assert(win:metaValue("series") == nil, "what was emptied does not come back")
assert(win:allValues() == before, "the page says what it said")
print("ok")
