-- Run from the plugin folder: luajit tests/bar_items_test.lua
-- What the status bar can have besides the usual icons (ui/bar_items.lua, data/device_info.lua): what each one says and does, and
-- that asking the system for the free space is not repeated at every redraw.
package.path = "./?.lua;" .. package.path
local MIB = 1024 * 1024
local books = 47
local screen = { scaleBySize = function(_, n) return n end }
local prefs, actions, events, ran, opened, toasts, box, asked, freed = {}, {}, {}, {}, {}, {}, nil, 0, 0
local profile, usage = { available = 412.7 * MIB, total = 1005 * MIB }, { available = 9.6 * 1024 * MIB, total = 13 * 1024 * MIB }
local function group(o) function o:getSize() return { w = 0, h = 0 } end return o end
local fakes = {
    ["device"] = { screen = screen }, ["ui/event"] = { new = function(_, name) return name end },
    ["ui/widget/horizontalgroup"] = { new = function(_, o) return group(o) end }, ["ui/widget/horizontalspan"] = { new = function(_, o) return o end },
    ["ui/widget/textwidget"] = { new = function(_, o) o.getSize = function() return { w = #o.text * 8, h = 16 } end o.free = function() end return o end },
    ["ui/uimanager"] = { broadcastEvent = function(_, e) events[#events + 1] = e end },
    ["util"] = { diskUsage = function() asked = asked + 1 return usage end }, ["datastorage"] = { getDataDir = function() return "/d" end },
    ["lumina.i18n"] = function(t) return t end,
    ["lumina.data.memory"] = { profile = function() return profile end, releaseForReader = function() freed = freed + 1 profile = { available = 500 * MIB, total = 1005 * MIB } end, afterReader = function() end },
    ["lumina.data.library"] = { homeDir = function() return "/books" end, count = function() return books end },
    ["lumina.data.fonts"] = { face = function(_, n) return n end },
    ["lumina.data.prefs"] = { get = function(k) return prefs[k] end },
    ["lumina.data.stats"] = { secondsSince = function(days) assert(days == 1) return 25 * 60 end },
    ["lumina.data.dates"] = { duration = function(s) return s / 60 .. " min" end },
    ["lumina.data.custom_actions"] = { list = function() return actions end, run = function(id) ran[#ran + 1] = id end,
        get = function(id) for _i, a in ipairs(actions) do if a.id == id then return a end end end },
    ["lumina.ui.action_icon"] = { widget = function(icon, size) return { icon = icon, size = size } end },
    ["lumina.ui.widgets"] = { customIcon = function(name, size) return { icon = name, size = size } end },
    ["lumina.ui.toast"] = { show = function(t) toasts[#toasts + 1] = t end },
    ["lumina.ui.quick_popup"] = { show = function(rows) box = rows end },
    ["lumina.ui.general_stats"] = { show = function() opened[#opened + 1] = "stats" end },
}
for name, fake in pairs(fakes) do package.preload[name] = function() return fake end end
G_reader_settings = { isTrue = function(_, k) return k == "night_mode" end }
local Bar, Info = require("lumina.ui.bar_items"), require("lumina.data.device_info")
local function said(id) local w, make = Bar.make(id, 26) local g = make() return g[3].text, w, g[1].icon end

assert(said("memory") == "412 MB" and said("storage") == "9 GB" and said("today") == "25 min")
local text, w, icon = said("memory")
assert(w == 26 + 4 + #text * 8 and icon == "memory-stick", "as wide as what it shows")
for _i = 1, 5 do Bar.make("storage", 26) end
assert(asked == 1, "the system is asked once in five minutes, and not " .. asked .. " times")
assert(Info.text(2047 * MIB) == "2047 MB" and Info.text(2048 * MIB) == "2 GB")

-- a tap
Bar.open("today") assert(opened[1] == "stats")
Bar.open("night") assert(events[1] == "ToggleNightMode")
Bar.open("memory")
assert(#box == 3 and box[1].now() == "412 MB" and box[2].now() == "9 GB" and not box[1].open and not box[2].open, "it only tells")
box[3].open()
assert(freed == 1 and toasts[1] == "Free memory: 500 MB" and events[2] == "LuminaSettingsChanged", "and the bar tells the new number")

-- the action: none, the first one, the one that was chosen, and one that was deleted
assert(Bar.make("action", 26) == nil and Bar.row("action") == nil) Bar.open("action") assert(#ran == 0)
actions = { { id = "act:1", name = "Lamp", icon = "a" }, { id = "act:2", name = "Rotate", icon = "b" } }
local size, make = Bar.make("action", 26) assert(size == 26 and make().icon == "a")
prefs.bar_action = "act:2" Bar.open("action") assert(ran[1] == "act:2" and Bar.row("action").text == "Rotate")
prefs.bar_action = "act:9" Bar.open("action") assert(ran[2] == "act:1", "deleted: the first one")

-- as rows of the single button
for _i, id in ipairs(Bar.IDS) do local row = Bar.row(id) assert(row.text and (row.icon or row.make) and (row.open ~= nil) == (id ~= "library")) end
assert(Bar.row("night").now() == "On")
-- how many books: only the number, and a tap on it does nothing; none is a number too, and no folder of books is not
local count, _w, icon_name = said("library")
assert(count == "47" and icon_name == "library-big" and Bar.row("library").now() == "47")
local before = #opened + #events + #ran + #toasts
Bar.open("library") assert(#opened + #events + #ran + #toasts == before)
books = 0 assert(said("library") == "0")
books = nil assert(Bar.make("library", 26) == nil)
-- a device that does not say
profile = {} assert(Bar.make("memory", 26) == nil)
print("ok")
