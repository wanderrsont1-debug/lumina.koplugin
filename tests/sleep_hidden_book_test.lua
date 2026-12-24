-- tests/sleep_hidden_book_test.lua — the sleep screen leaves out the books KOReader is told not to show the
-- cover of: on hold, finished, or any while no book is open (SleepScreen.hidesBook).
-- Run from the plugin folder: luajit tests/sleep_hidden_book_test.lua
package.path = "./?.lua;" .. package.path
-- Whatever is not faked here answers with something that does nothing.
local Any = {}
Any.__index = function() return setmetatable({}, Any) end
Any.__call = function() return setmetatable({}, Any) end
table.insert(package.loaders, 2, function(name)
    if name ~= "lumina.ui.sleep_screen" then return function() return setmetatable({}, Any) end end
end)
local settings, on, opened = nil, {}, true
local function book(status)
    return { readSetting = function() return status and { status = status } end, isTrue = function() return false end }
end
package.preload["lumina.data.current_book"] = function() return { file = function() return "/b/Emma.epub" end } end
package.preload["ui/widget/booklist"] = function()
    return { hasBookBeenOpened = function() return opened end, getDocSettings = function() return settings end }
end
G_reader_settings = { isTrue = function(_, key) return on[key] or false end, readSetting = function() end }
local hides = require("lumina.ui.sleep_screen").hidesBook
local FM_ONLY, FINISHED, ON_HOLD = "screensaver_hide_cover_in_filemanager", "screensaver_exclude_finished_books",
    "screensaver_exclude_on_hold_books"

local browser = {}
local function reading(status) return { document = {}, doc_settings = book(status) } end
settings = book("complete")
assert(not hides(browser) and not hides(reading("complete")), "nothing is left out until it is asked for")

on = { [FINISHED] = true }
assert(hides(browser) and hides(reading("complete")), "a finished book is left out")
assert(not hides(reading("reading")) and not hides(reading("abandoned")) and not hides(reading(nil)), "the others are not")
opened = false
assert(not hides(browser), "a book that was never opened has no status")
opened = true

on = { [ON_HOLD] = true }
assert(hides(reading("abandoned")) and not hides(reading("complete")), "a book on hold is left out")

on = { [FM_ONLY] = true }
assert(hides(browser) and not hides(reading("reading")), "no book open: left out")
local parked = true
package.loaded["lumina.ui.park"] = { isParked = function() return parked end }
assert(hides(reading("reading")), "the book parked under Lumina was left already")
parked = false
assert(not hides(reading("reading")), "back in the book")
print("ok")
