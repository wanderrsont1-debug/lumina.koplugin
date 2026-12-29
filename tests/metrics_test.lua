-- Run from the plugin folder: luajit tests/metrics_test.lua
-- The covers of a row: with something written under them there is never a wide gap between two (ui/metrics.lua).
package.path = "./?.lua;" .. package.path
package.preload["device"] = function()
    return { screen = { scaleBySize = function(_, n) return n end, getWidth = function() return 1200 end, getHeight = function() return 1600 end } }
end
local Metrics = require("lumina.ui.metrics")

local n, more = 0, 0
for width = 300, 1700, 7 do for item = 60, 420, 5 do for _i, base in ipairs({ 12, 20, 34 }) do for least = 1, 4 do
    local cols, w, gap = Metrics.closeRow(width, base, item, least)
    local before = Metrics.fitRow(width, base, item, least)
    local what = width .. " wide, covers of " .. item .. ", " .. base .. " apart, " .. least .. " at least: "
    if least * item + (least - 1) * base <= width then
        assert(cols * w + (cols - 1) * gap <= width, what .. "they go past the end")
        assert(cols == 1 or gap <= math.max(2 * base + 0.05 * item, 0.25 * item), what .. "a gap of " .. gap)
        assert(w <= item and w >= 0.68 * item - 1, what .. "a cover of " .. w)
        assert(gap >= base and cols >= least and (cols == before or cols == before + 1), what .. cols .. " columns")
        if cols == before then assert(w == item) else more = more + 1 end
        n = n + 1
    end
end end end end
assert(more > 0)

-- As in the Library of a 1272 x 1696 screen: one gap for all that is left, between two covers, was as wide as a cover.
local cols, w, gap = Metrics.closeRow(690, 30, 227, 1)
assert(cols == 3 and w == 210 and gap == 30, cols .. " of " .. w .. ", " .. gap .. " apart")
print("metrics: " .. n .. " rows ok")
