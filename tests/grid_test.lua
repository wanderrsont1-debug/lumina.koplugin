-- Run from the plugin folder: luajit tests/grid_test.lua
-- Covers per page: the choices saved before Custom still count, a custom one is kept when another
-- choice is made, a broken one is ignored, and the arrows of the picker stop where they should.
package.path = "./?.lua;" .. package.path
local data = {}
G_reader_settings = {
    readSetting = function(_, k) return data[k] end,
    saveSetting = function(_, k, v) data[k] = v end,
    delSetting = function(_, k) data[k] = nil end,
}
local P = require("lumina.data.prefs")
local function saved(t) data = { lumina_settings = t } end

saved({ home_grid = "5x2", library_grid_landscape = "7x2" })
assert(P.homeGrid(false) == "5x2" and P.homeGrid(true) == nil, "what was chosen before stays")
assert(P.libraryGrid(true) == "7x2" and P.libraryGrid(false) == nil)
saved({ home_grid = "6x3" })
assert(P.homeGrid(false) == nil, "not on offer and not a custom one: automatic")
saved({ library_grid_rows = 5 })
assert(P.libraryGrid(false) == "5x4", "the old number of rows")

local c, r, s, custom = P.gridParts("6x3@90")
assert(c == 6 and r == 3 and s == 90 and custom == true)
c, r, s, custom = P.gridParts("5x2")
assert(c == 5 and r == 2 and s == 100 and custom == false)
for _i, bad in ipairs({ "auto", "1x2@90", "99x2@90", "4x0@90", "4x99@90", "x@", "4x2@90%" }) do
    assert(P.gridParts(bad) == nil, bad)
    saved({ home_grid = bad, home_grid_custom = bad })
    assert(P.homeGrid(false) == nil and P.homeCustomGrid(false) == nil, bad)
end
assert(P.gridParts(nil) == nil)
assert(select(3, P.gridParts("4x2@10")) == 50 and select(3, P.gridParts("4x2@900")) == 100, "sizes stay in range")

saved({})
P.setHomeGrid(false, "6x3@90")
P.setLibraryGrid(false, "8x5@70")
assert(P.homeGrid(false) == "6x3@90" and P.libraryGrid(false) == "8x5@70")
assert(P.homeGrid(true) == nil and P.homeCustomGrid(true) == nil, "sideways has its own")
P.setHomeGrid(false, "4x2")
assert(P.homeGrid(false) == "4x2" and P.homeCustomGrid(false) == "6x3@90", "kept for later")
P.setHomeGrid(false, nil)
assert(P.homeGrid(false) == nil and P.homeCustomGrid(false) == "6x3@90")

-- The picker, on a page 1000 x 1000 where the covers (2:3) may not be narrower than 90.
for _i, m in ipairs({ "ffi/blitbuffer", "device", "ui/geometry", "ui/widget/overlapgroup", "ui/widget/textwidget",
    "ui/widget/widget", "lumina.i18n", "lumina.ui.widgets", "lumina.ui.option_sheet" }) do
    package.preload[m] = function()
        return setmetatable({ Color8 = function() end, extend = function() return {} end }, { __call = function(_, x) return x end })
    end
end
package.preload["lumina.ui.metrics"] = function()
    return { minCoverW = function() return 90 end, maxGridCols = function() return 8 end }
end
local Picker = require("lumina.ui.grid_picker")
local function measure(id)
    local cols, rows = P.gridParts(id or "4x2@100")
    while rows > 1 and 1000 / rows / 1.5 < 90 do rows = rows - 1 end
    return { cols = cols, rows = rows, w = math.min(1000 / cols, 1000 / rows / 1.5) }
end
local function limits(...) return table.concat({ Picker.limits(measure, ...) }, ",") end
assert(limits(4, 2) == "8,7,50", limits(4, 2))
assert(limits(8, 7) == "8,7,95", limits(8, 7))
assert(limits(2, 1) == "8,7,50", limits(2, 1))
assert(Picker.start(measure) == "4x2@100")
print("ok")
