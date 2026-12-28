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
-- The views that came later are in the list, turned off, whatever was saved.
data = { lumina_settings = items("+goal", "-current") }
local list = Prefs.homeTopList()
local LATER = { "finish", "year", "next", "series", "month", "streak" }
assert(#list == 6 + #LATER)
for i, id in ipairs(LATER) do assert(list[6 + i].id == id and not list[6 + i].enabled and not Prefs.homeTopHas(id), id .. ": at the end, and off") end
assert(Prefs.setHomeTopEnabled("next", true) and Prefs.homeTopHas("next") and Prefs.homeTopHas("goal"), "turned on")
Prefs.set("home_top_show", false)
assert(not Prefs.homeTopHas("next"), "with no top there are none")
top(items("+current"))
assert(Prefs.setHomeTopEnabled("current", false) == false, "the last one cannot be turned off")

-- Every view has a name and an icon in Settings, all of them different, and the ones that are drawn from the statistics or the
-- library a file with what Home asks of it.
local function read(path) local f = assert(io.open(path)) local s = f:read("*a") f:close() return s end
local function entries(source, name) return assert(source:match("local " .. name .. " = (%b{})"), name) end
local settings, home = read("lumina/ui/settings.lua"), read("lumina/ui/home.lua")
local labels, icons, files = entries(settings, "HOME_TOP_LABELS"), entries(settings, "HOME_TOP_ICONS"), entries(home, "TOP_CARDS")
data = {}
local seen = {}
for _i, entry in ipairs(Prefs.homeTopList()) do
    local id = entry.id
    local label, icon = labels:match("[%s{]" .. id .. ' = _%("([^"]+)"%)'), icons:match("[%s{]" .. id .. ' = "([^"]+)"')
    assert(label and icon and not seen[label] and not seen[icon], id .. ": a name and an icon of its own")
    seen[label], seen[icon] = true, true
    if id ~= "current" and id ~= "clock" then
        local source = read(assert(files:match("[%s{]" .. id .. ' = "([^"]+)"'), id .. " is not drawn"):gsub("%.", "/") .. ".lua")
        for _j, what in ipairs({ "build", "line", "signature" }) do assert(source:find("%." .. what .. "%s*[=(]"), id .. " has no " .. what) end
    end
end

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
