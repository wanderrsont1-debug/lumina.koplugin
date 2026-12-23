-- Run from the plugin folder: luajit tests/center_items_test.lua
-- What the Action center shows (Settings > Action center items): on / off, order, and what is
-- kept when a device does not have an item.
package.path = "./?.lua;" .. package.path
package.preload["lumina.i18n"] = function() return setmetatable({}, { __call = function(_, s) return s end }) end
local data = {}
G_reader_settings = {
    readSetting = function(_, k) return data[k] end,
    saveSetting = function(_, k, v) data[k] = v end,
    delSetting = function(_, k) data[k] = nil end,
}
local Items = require("lumina.data.center_items")
local function on(group) return table.concat(Items.enabledIds(group), ",") end

assert(on("tiles") == "library,wifi,night,settings,sleep,restart" and on("light") == "light,warmth" and on("menu") == "hide",
    "everything starts on")
Items.setEnabled("wifi", false)
assert(on("tiles") == "library,night,settings,sleep,restart" and not Items.isEnabled("wifi"), "an item goes off")
assert(Items.move("settings", -1) and on("tiles") == "library,settings,night,sleep,restart", "and moves")
assert(not Items.move("library", -1), "the first one does not go up")
assert(not Items.move("restart", 1) and on("light") == "light,warmth", "nor the last one into the next group")

-- no Wi-Fi here: it is jumped over, and is not counted
data = {}
local function available(id) return id ~= "wifi" end
assert(Items.move("night", -1, available) and on("tiles") == "night,library,wifi,settings,sleep,restart", "jumps over what is not shown")
local n, total = Items.count(available)
assert(n == 8 and total == 8, "only what the device has is counted")

-- a saved list that is damaged or from another version
data = { lumina_center_items = { { id = "night", enabled = false }, { id = "gone" }, "x", { id = "night" } } }
assert(on("tiles") == "library,wifi,settings,sleep,restart" and #Items.list("tiles") == 6, "unknown and repeated entries are skipped")
data = { lumina_center_items = "x" }
assert(on("tiles") == "library,wifi,night,settings,sleep,restart", "a damaged setting is as if there were none")
-- all of them can be off
for _i, id in ipairs({ "library", "wifi", "night", "settings", "sleep", "restart", "light", "warmth", "hide" }) do Items.setEnabled(id, false) end
assert(on("tiles") == "" and on("light") == "" and on("menu") == "" and (Items.count()) == 0)

-- the reader's own actions among the buttons
data = {}
local Actions = require("lumina.data.custom_actions")
local a = Actions.save({ name = "A", kind = "action", action = "x" })
local b = Actions.save({ name = "B", kind = "action", action = "y" })
local c = Actions.save({ name = "C", kind = "action", action = "z" })
local BUILTIN = "library,wifi,night,settings,sleep,restart"
assert(on("tiles") == BUILTIN and not Items.isTile(a), "an action starts as a round button")
assert(Items.addTile(b) and Items.isTile(b) and on("tiles") == BUILTIN .. "," .. b, "it can be a button, at the end")
assert(Items.move(b, -1) and on("tiles") == "library,wifi,night,settings,sleep," .. b .. ",restart", "and moves among them")
Actions.setShown("center", b, false)
assert(not on("tiles"):find(b, 1, true) and Items.isEnabled(b), "off on Home, still on in books")
assert(table.concat(Items.enabledIds("tiles", true), ","):find(b, 1, true), "shown in books")
Items.setEnabled(b, false)
assert(not Actions.isShown("center_docs", b) and not Items.isEnabled(b), "its switch is the one of the action")
Items.setEnabled(b, true)
-- the round ones move past it
Actions.moveIn("center", c, -1, function(id) return not Items.isTile(id) end)
local order = {}
for _i, e in ipairs(Actions.surfaceList("center")) do if not Items.isTile(e.action.id) then order[#order + 1] = e.action.id end end
assert(table.concat(order, ",") == c .. "," .. a, "round buttons jump over the ones that are large")
Actions.delete(b)
assert(on("tiles") == BUILTIN and not Items.isTile(b), "a deleted action leaves no hole")
Items.addTile(a); Items.removeTile(a)
assert(on("tiles") == BUILTIN and Actions.isShown("center", a), "back to a round button, still on")
for i = 1, 7 do
    local ok, why = Items.addTile(Actions.save({ name = "N" .. i, kind = "action", action = "n" }))
    assert(ok == (i <= Items.MAX_TILES - 6) and (ok or why == "max"), "no more than fit")
end
print("ok")
