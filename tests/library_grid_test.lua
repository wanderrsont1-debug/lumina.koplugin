-- Run from the plugin folder: luajit tests/library_grid_test.lua
-- The automatic grid of the Library (ui/mybooks.lua), measured as Settings does, on screens of every size. Held sideways, the
-- covers were small, with an empty band under them: the height of two lines that are not written any more was kept for each row.
package.path = "./?.lua;" .. package.path
-- Everything the screen is made of, but for its sums, answers to anything with itself
local Any = {}
setmetatable(Any, { __index = function() return Any end, __call = function() return Any end })
local real = { ["lumina.ui.metrics"] = true, ["lumina.ui.mybooks"] = true }
local W, H = 0, 0
local function U(n) return math.ceil(n * math.min(W, H) / 600) end
package.preload["device"] = function()
    return { screen = { scaleBySize = function(_, n) return U(n) end, getWidth = function() return W end, getHeight = function() return H end } }
end
package.preload["lumina.ui.nav"] = function() return { height = function() return U(58) end } end
package.preload["lumina.ui.folder_card"] = function() return { ABOVE_DP = 5 } end
package.preload["lumina.ui.book_row"] = function() return { count = function() return 5 end, pad = function() return 4 end } end
package.preload["lumina.data.library_views"] = function() return { look = function() return "dense" end } end
package.preload["lumina.data.prefs"] = function()
    return { gridParts = function(id) local c, r = id:match("(%d+)x(%d+)") return tonumber(c), tonumber(r), 100, false end }
end
package.preload["ui/widget/textwidget"] = function()
    return { new = function() return { getSize = function() return { w = U(20), h = U(19) } end, free = function() end } end }
end
table.insert(package.loaders, 2, function(name) if not real[name] then return function() return Any end end end)
local MyBooks = require("lumina.ui.mybooks")

for _i, size in ipairs({ { 600, 800 }, { 758, 1024 }, { 1072, 1448 }, { 1236, 1648 }, { 1264, 1680 }, { 1272, 1696 }, { 1404, 1872 }, { 1860, 2480 } }) do
    local function measure(w, h, grid)
        W, H = w, h
        local m = MyBooks.measureGrid(grid)
        local used = m.first + (m.rows - 1) * m.pitch + m.h
        local what = w .. "x" .. h .. ": " .. m.cols .. " x " .. m.rows .. ", covers of " .. m.w .. "x" .. m.h .. ", " .. m.gap .. " apart, " .. m.height - used .. " under them"
        assert(used <= m.height and m.cols * m.w + (m.cols - 1) * m.gap <= m.width, what .. ": out of the page")
        return m, m.height - used, what
    end
    local m, left, what = measure(size[1], size[2])
    assert(m.cols == 4 and m.rows == 3, what)
    m, left, what = measure(size[2], size[1])
    assert(m.cols == 6 and m.rows == 2, what)
    assert(left < 0.12 * m.height, what .. ": an empty band")
    assert(m.gap <= U(22), what .. ": a wide gap")
    m, left, what = measure(size[2], size[1], "7x2")
    assert(m.cols == 7 and m.rows == 2, what .. ": what was chosen stays")
end
print("ok")
