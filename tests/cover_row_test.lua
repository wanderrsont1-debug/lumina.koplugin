-- Run from the plugin folder: luajit tests/cover_row_test.lua
-- Where the covers of a row go when each one keeps its own width (Settings > Appearance > Covers > Same height).
package.path = "./?.lua;" .. package.path
local covers = {}
package.preload["device"] = function() return { screen = { scaleBySize = function(_, n) return n * 2 end } } end
package.preload["lumina.data.covers"] = function() return {
    get = function(file)
        local c = covers[file]
        return c and { getWidth = function() return c[1] end, getHeight = function() return c[2] end }
    end,
} end
local CoverRow = require("lumina.ui.cover_row")

-- How wide a cover is: its own shape, but never too narrow nor too wide.
covers = { usual = { 200, 300 }, square = { 300, 300 }, thin = { 100, 300 }, wide = { 240, 300 } }
assert(CoverRow.width("usual", 300) == 200 and CoverRow.width("wide", 300) == 240, "its own width")
assert(CoverRow.width("square", 300) == 270 and CoverRow.width("thin", 300) == 165, "cut when it is too wide or too narrow")
assert(CoverRow.width("none", 300) == 200 and CoverRow.width(nil, 300) == 200, "two to three with no cover")

local function check(widths, total, gap, full, what)
    local row = CoverRow.fit(widths, total, gap, full)
    assert(#row == #widths, what .. ": one place for each")
    assert(row[1].x == 0, what .. ": from the left side")
    for i = 2, #row do
        assert(row[i].x >= row[i - 1].x + row[i - 1].w + math.min(gap, 16) - 1, what .. ": they do not touch")
    end
    local last = row[#row]
    assert(last.x + last.w <= total, what .. ": inside the row")
    return row, last.x + last.w
end

local _row, to = check({ 200, 240, 165, 200 }, 1000, 28, true, "a full row")
assert(to >= 998, "a full row reaches the other side")
local row = check({ 200, 240 }, 1000, 28, false, "a short row")
assert(row[2].x == 228 and row[2].w == 240, "a short row keeps its space and its widths")
row, to = check({ 270, 270, 270, 270 }, 1000, 28, true, "wide covers")
assert(to >= 995 and row[1].w < 270 and row[2].x - row[1].w >= 15, "too wide: narrower, with the least space")
row, to = check({ 270, 270, 270, 270 }, 1000, 28, false, "wide covers in a short row")
assert(to >= 995, "a short row that is too wide fits too")
row = check({ 200 }, 1000, 28, true, "a single one")
assert(row[1].w == 200, "a single one keeps its width")
print("ok")
