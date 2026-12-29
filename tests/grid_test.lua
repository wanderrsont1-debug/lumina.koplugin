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
    "ui/widget/textboxwidget", "ui/widget/widget", "lumina.i18n", "lumina.ui.widgets", "lumina.ui.option_sheet" }) do
    package.preload[m] = function()
        return setmetatable({ Color8 = function() end, extend = function() return {} end }, { __call = function(_, x) return x end })
    end
end
package.preload["lumina.ui.metrics"] = function()
    return { minCoverW = function() return 90 end, maxGridCols = function() return 8 end }
end
local Picker = require("lumina.ui.grid_picker")
local function measure(id)
    local cols, rows, size = P.gridParts(id or "4x2@100")
    while rows > 1 and 1000 / rows / 1.5 < 90 do rows = rows - 1 end
    return { cols = cols, rows = rows, w = math.min(1000 / cols, 1000 / rows / 1.5) * size / 100 }
end
local function steps(m, c, r)
    local to, least = Picker.steps(m, c, r)
    return table.concat({ to.more_cols or "-", to.less_cols or "-", to.more_rows or "-", to.less_rows or "-", least }, " ")
end
local function check(want, got) assert(got == want, got .. "   and not   " .. want) end
check("5x2@100 3x2@100 4x3@100 4x1@100 50", steps(measure, 4, 2))
check("- 7x7@100 - 8x6@100 95", steps(measure, 8, 7))
check("3x1@100 - 2x2@100 - 50", steps(measure, 2, 1))
assert(Picker.start(measure) == "4x2@100")
-- With something written under the covers a row with wide gaps takes one more: here, with two rows there are never fewer than five.
-- The arrows go only to the ones that come out, and to other rows with the columns those have.
local function closed(id)
    local m = measure(id)
    local least = m.rows == 2 and 5 or m.rows == 3 and 6 or 2
    if m.cols < least then m.cols, m.w = least, 1000 / least end
    if select(3, P.gridParts(id)) < 80 then m.cols = m.cols + 1 end        -- (and with smaller covers, one more fits)
    return m
end
check("6x2@100 - 6x3@100 5x1@100 80", steps(closed, 5, 2))
check("4x1@100 2x1@100 5x2@100 - 80", steps(closed, 3, 1))
-- What the page says is what comes out, not what was saved; and each number that is told has no gaps.
do
    local texts = {}
    local TextWidget = { new = function(_, o) texts[#texts + 1] = o.text return { getSize = function() return { w = 10, h = 10 } end, free = function() end } end }
    package.loaded["lumina.ui.grid_picker"], package.loaded["ui/widget/textwidget"], package.loaded["ui/widget/textboxwidget"] = nil, TextWidget, TextWidget
    package.loaded["device"] = { screen = { scaleBySize = function(_, n) return n end } }
    package.loaded["lumina.i18n"] = function(s) return s end
    package.loaded["ui/geometry"] = { new = function(_, o) return o end }
    package.loaded["lumina.ui.widgets"] = { face = function() end, faded = function(w) return w end }
    package.loaded["lumina.ui.option_sheet"] = { iconWidget = function() return TextWidget:new{} end }
    package.loaded["ui/widget/overlapgroup"] = { new = function(_, o) return o end }
    package.loaded["ui/widget/widget"] = { extend = function(_, class) class.__index = class
        class.new = function(_, o) setmetatable(o, class) if o.init then o:init() end return o end return class end }
    local went = {}
    local _w, zones = require("lumina.ui.grid_picker").build{ w = 600, h = 800, grid = "3x2@100", measure = closed, on_change = function(id) went[#went + 1] = id end }
    local said = "|" .. table.concat(texts, "|") .. "|"
    assert(said:find("|Columns|5|", 1, true) and said:find("|Rows|2|", 1, true) and said:find("|10 covers per page|", 1, true), said)
    assert(said:find("|With 2 rows, the least that leaves no gaps is 5 columns.|", 1, true), said)
    for _i, z in ipairs(zones) do z.run() end
    check("6x2@100 6x3@100 5x1@100 5x2@95", table.concat(went, " "))
end
-- Settings measures a grid of Home on a table that is not a whole shelf (LibraryShelf.measureGrid): what it calls has no methods
-- there. (Up to 1.1.25 the page of Home did not open with a chosen grid and nothing written under the covers.)
local f = assert(io.open("lumina/ui/library_shelf.lua")) local shelf = f:read("*a") f:close()
for _i, name in ipairs({ "fixedMetrics", "cardSize" }) do
    local body = assert(shelf:match("\nfunction LibraryShelf[:.]" .. name .. "%b()(.-)\nend\n"), name)
    assert(not body:find("self:"), name .. " calls a method of the shelf")
end

print("ok")
