-- Run from the plugin folder: luajit tests/home_top_test.lua
-- The row of recent books left the top of Home and became the Recent chip of the shelf:
-- settings saved before that must still give a good Home.
package.path = "./?.lua;" .. package.path
package.preload["lumina.i18n"] = function() return setmetatable({}, { __call = function(_, s) return s end }) end
local data
G_reader_settings = {
    readSetting = function(_, k) return data[k] end,
    saveSetting = function(_, k, v) data[k] = v end,
    delSetting = function(_, k) data[k] = nil end,
}
local Prefs = require("lumina.data.prefs")
local Chips = require("lumina.data.chips")

local function top(settings)
    data = { lumina_settings = settings }
    return table.concat(Prefs.homeTopEnabled(), ",")
end
local function items(...)
    local out = {}
    for _i, s in ipairs({ ... }) do out[#out + 1] = { id = s:sub(2), enabled = s:sub(1, 1) == "+" } end
    return { home_top_items = out }
end
assert(top(nil) == "current", "a new install shows the current book")
assert(top({ home_top = "recent" }) == "current", "the old default becomes the current book")
assert(top({ home_top = "clock" }) == "clock", "the clock stays")
assert(top(items("+current", "+recent", "+goal", "-clock")) == "current,goal", "recent goes, the others stay in order")
assert(top(items("+goal", "+recent", "-current")) == "goal", "what was off stays off")
assert(top(items("+recent", "-clock", "-goal", "-current")) == "current", "only recent was on: the current book")
assert(Prefs.setHomeTopEnabled("current", false) == false, "the last one cannot be turned off")

local function chips(saved)
    data = { lumina_shelf_chips = saved }
    local out = {}
    for _i, c in ipairs(Chips.enabledList()) do out[#out + 1] = c.id end
    return table.concat(out, ",")
end
assert(chips(nil) == "folders,recents,home,series,authors,collections", "Recent is the second chip")
assert(chips({ { id = "series" }, { id = "folders" }, { id = "home" }, { id = "authors", enabled = false }, { id = "collections" } })
    == "series,folders,recents,home,collections", "in a saved order it goes right after Home")
assert(chips({ { id = "folders" }, { id = "home" }, { id = "recents", enabled = false }, { id = "series" } })
    == "folders,home,series,authors,collections", "turned off, it stays off")
assert(chips({ { id = "home" }, { id = "recents" }, { id = "folders" } }):sub(1, 20) == "home,recents,folders", "moved, it stays there")
print("ok")
