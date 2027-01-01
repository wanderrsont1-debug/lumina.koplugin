-- Run from the plugin folder: luajit tests/center_page_test.lua
-- The Action center: in which card each thing goes, and where the level is written in a slider: on the fill or beside it, never
-- half on each.
package.path = "./?.lua;" .. package.path
local function stub(extra)
    return setmetatable(extra or {}, { __index = function(t, k) local f = function() return t end rawset(t, k, f) return f end })
end
local LETTER = 9
local Widget = {}
function Widget:extend(c) c.__index = c c.extend = Widget.extend function c:new(o) o = setmetatable(o or {}, self) if o.init then o:init() end return o end return c end
local made = {
    ["device"] = { screen = { scaleBySize = function(_, n) return n * 2 end } },
    ["ui/geometry"] = { new = function(_, o) return o end },
    ["ui/widget/widget"] = Widget,
    ["ui/widget/textwidget"] = { new = function(_, o) o.getSize = function() return { w = #o.text * LETTER * 2, h = 30 } end o.free = function() end return o end },
    ["ffi/blitbuffer"] = { COLOR_BLACK = "black", COLOR_WHITE = "white", Color8 = function(v) return v end },
    ["lumina.i18n"] = setmetatable({}, { __call = function(_, s) return s end }),
    ["lumina.ui.smooth"] = { picture = function(w, h) return { getSize = function() return { w = w, h = h } end, free = function() end } end },
    ["lumina.ui.action_icon"] = { widget = function() return { free = function() end } end },
}
for _i, name in ipairs({ "ui/event", "ui/uimanager", "ui/widget/overlapgroup", "ui/network/manager", "lumina.data.center_items",
    "lumina.data.custom_actions", "lumina.ui.widgets", "lumina.ui.canvas", "lumina.ui.battery", "lumina.data.clock" }) do made[name] = stub() end
for name, m in pairs(made) do package.preload[name] = function() return m end end
G_reader_settings = { isTrue = function() return false end, readSetting = function() end, saveSetting = function() end }

local built
package.preload["lumina.ui.center_page"] = function() return { build = function(o) built = o return {}, { hit = function() end } end } end
local Controls = require("lumina.ui.controls")

-- ── The card of each thing ──
local function tile(t) t.label = function() return t.id end t.icon = function() return t.id end t.on = t.on or function() return false end return t end
local yes = function() return true end
local tiles = {
    tile{ id = "library", action = "library" }, tile{ id = "wifi", toggle = function() end, on = yes, say = function() return "Home" end },
    tile{ id = "settings", action = "settings" },
    tile{ id = "light", action = "custom", c = { id = "light" }, state = false },                -- it turns something on and off
    tile{ id = "search", action = "custom", c = { id = "search" } },                             -- it does not
    tile{ id = "night", toggle = function() end }, tile{ id = "sleep", action = "run", run = "suspend" },
}
local switches, runs, device = Controls.sort(tiles, { { c = { id = "stats" } } })
local function names(list) local out = {} for i, e in ipairs(list) do out[i] = e.name or e.c.id end return table.concat(out, " ") end
assert(names(switches) == "wifi light night", names(switches))
assert(names(runs) == "search stats", "one brought to the top goes before the others: " .. names(runs))
assert(names(device) == "library settings sleep", names(device))
assert(switches[1].on and switches[1].say == "Home" and not switches[3].on and switches[3].say == nil)
assert(switches[1].hit.kind == "tile" and switches[2].hit.kind == "custom" and device[3].hit.kind == "run" and device[1].hit.kind == "library")
tiles[2].on = function() return false end
assert(Controls.sort(tiles, {})[1].say == nil, "no name of a network when Wi-Fi is off")

-- ── The level in the slider ──
made["lumina.data.center_items"].enabledIds = function(group) return group == "light" and { "warmth" } or {} end
local level = 0
made["device"].getPowerDevice = function()
    return { fl_warmth_min = 0, fl_warmth_max = 100, toNativeWarmth = function() return level end, frontlightWarmth = function() return level end }
end
made["device"].hasNaturalLight = yes
made["device"].hasFrontlight = function() return false end
made["device"].canSuspend = function() return false end
made["device"].canRestart = function() return false end
Controls.build(nil, 1000, { max_h = 1000 })
assert(#built.sliders == 1)
for _i, width in ipairs({ 380, 500, 1100 }) do
    for v = 0, 100 do
        level = v
        local s = built.sliders[1](width)
        local track, left = s.picture:getSize().w, s.label_x
        local right = left + s.label:getSize().w
        local where = width .. " " .. v .. "%"
        assert(left >= 0 and right <= track, "out of the track at " .. where)
        if s.label.fgcolor == "white" then
            assert(right <= s.fill, "white on grey at " .. where)
        else
            assert(left >= s.fill, "black on black at " .. where)
        end
        assert((v == 0) == (s.fill == 0), "nothing is filled only at zero: " .. where)
    end
end
print("ok")
