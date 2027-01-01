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
local LATER = { "finish", "year", "series", "month", "streak", "actions" }
assert(#list == 6 + #LATER)
for i, id in ipairs(LATER) do assert(list[6 + i].id == id and not list[6 + i].enabled, id .. ": at the end, and off") end
assert(Prefs.setHomeTopEnabled("series", true) and table.concat(Prefs.homeTopEnabled(), ",") == "goal,series", "turned on")

-- The two switches of the Series and next book card: the volumes first, and always one of the two, never both.
local function shows() return Prefs.choice("series_card") end
assert(shows() == "volumes")
for _i, c in ipairs({ { "next", true, "next" }, { "next", true, "next" }, { "volumes", true, "volumes" }, { "volumes", false, "next" }, { "next", false, "volumes" } }) do
    Prefs.setSeriesCard(c[1], c[2])
    assert(shows() == c[3], c[1] .. " " .. tostring(c[2]) .. ": " .. shows())
end
Prefs.set("series_card", "both") assert(shows() == "volumes", "what is not known is the first one")

-- Up to 1.1.15 the next book was a card of its own: what was saved goes to the one card, in the place it had.
local Migrate = require("lumina.data.migrate")
local function moved(settings)
    data = { lumina_settings = settings }
    Migrate.top()
    local out = {}
    for _i, e in ipairs(Prefs.homeTopList()) do out[#out + 1] = (e.enabled and "+" or "-") .. e.id end
    local all = table.concat(out, " ")
    assert(select(2, all:gsub("series", "")) == 1 and not all:find("next"), "one card, once: " .. all)
    return table.concat(Prefs.homeTopEnabled(), ",") .. " " .. shows(), all
end
local function is(want, settings) local got = moved(settings) assert(got == want, got .. "   and not   " .. want) end
is("series,current next", items("+next", "+current", "-series"))                    -- only the next book: it goes on being that
is("current,series next", items("+current", "-series", "-goal", "+next"))
is("current,series next", items("+current", "+next"))                                -- (saved by a version that had no series yet)
is("current,series volumes", items("+current", "-next", "+series"))                  -- only the series
is("series,current volumes", items("+next", "+current", "+series"))                  -- both: one, where the first of them was
is("series,current,goal volumes", items("+series", "+current", "+next", "+goal"))
is("current volumes", items("+current", "-next", "-series"))                         -- none of them: off
is("current volumes", items("+current", "-next"))
is("series next", items("+next"))                                                    -- the only card that was on is still on
is("current,goal,series next", items("+current", "-series", "+goal", "+next"))        -- the place of the one that was on
local chosen = items("+current", "+next") chosen.series_card = "volumes"
is("current,series volumes", chosen)                                                 -- (what was chosen in a version with the one card stays)
local _on, order = moved(items("+current", "-goal", "-next", "-year", "-series", "-month"))
assert(order:find("^%+current %-goal %-series %-year %-month"), order)
data = { lumina_settings = items("+next", "-current") } data.lumina_settings.home_top = "next" Migrate.top()
assert(data.lumina_settings.home_top == "series")
Prefs.setSeriesCard("volumes", true) Migrate.top() assert(shows() == "volumes", "what is chosen later stays")
for _i, broken in ipairs({ { home_top_items = "broken" }, { home_top_items = {} }, { home_top_items = { 7, "next", {} } }, {} }) do
    data = { lumina_settings = broken } Migrate.top() assert(Prefs.homeTopEnabled()[1] == "current")
end
data = {} Migrate.top() assert(data.lumina_settings == nil)

-- The card of the actions is one of the views of a Format, and only the one of one line has no place for it.
data = { lumina_settings = items("+actions", "+current") } Prefs.setHomeTopLayout("lead")
assert(table.concat(Prefs.homeTopEnabled(), ",") == "actions,current,goal", table.concat(Prefs.homeTopEnabled(), ","))
data = { lumina_settings = items("+actions", "+current") } assert(Prefs.setHomeTopLayout("pair") == nil, "beside another it counts")
data = { lumina_settings = items("+actions", "+current") } assert(table.concat(Prefs.setHomeTopLayout("strip"), ",") == "goal", "and in one line it does not")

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
        -- (the actions are never in the top of one line)
        for _j, what in ipairs({ "build", id ~= "actions" and "line" or nil, "signature" }) do assert(source:find("%." .. what .. "%s*[=(]"), id .. " has no " .. what) end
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
