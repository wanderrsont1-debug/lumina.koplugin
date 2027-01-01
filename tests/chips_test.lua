-- Run from the plugin folder: luajit tests/chips_test.lua
-- The tabs of Home (data/chips.lua): what is kept from a version that had the Actions tab, and that one tab is always on.
package.path = "./?.lua;" .. package.path
package.preload["lumina.i18n"] = function() return setmetatable({}, { __call = function(_, s) return s end }) end
local data = {}
G_reader_settings = {
    readSetting = function(_, k) return data[k] end,
    saveSetting = function(_, k, v) data[k] = v end,
}
local Chips = require("lumina.data.chips")
local KEY = "lumina_shelf_chips"
local function ids(list)
    local out = {}
    for i, c in ipairs(list) do out[i] = c.id end
    return table.concat(out, ",")
end

assert(ids(Chips.list()) == "folders,recents,home,series,authors,collections,favorites,tbr,genres", "the tabs there are")
assert(ids(Chips.enabledList()) == "folders,recents,home,series,authors,collections", "the ones that start on")

-- The Actions tab, which Home had up to 1.1.29, is gone: the others keep their order, and it can not be turned on.
data[KEY] = { { id = "home", enabled = true }, { id = "actions", enabled = true }, { id = "series", enabled = false }, { id = "genres", enabled = true } }
assert(ids(Chips.list()):find("^home,series,genres,") and not ids(Chips.list()):find("actions"), "the order of the others stays")
assert(not Chips.setEnabled("actions", true))
Chips.move("series", -1)
for _i, e in ipairs(data[KEY]) do assert(e.id ~= "actions", "and it is not saved again") end

-- It was the only one on: the first one takes its place, and Home is never without tabs.
data[KEY] = { { id = "actions", enabled = true } }
for _i, id in ipairs({ "home", "folders", "recents", "series", "authors", "collections" }) do table.insert(data[KEY], { id = id, enabled = false }) end
assert(ids(Chips.enabledList()) == "home", "one is on: " .. ids(Chips.enabledList()))
local done, why = Chips.setEnabled("home", false)
assert(done == false and why == "last", "and it stays on")
print("ok")
