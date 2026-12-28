-- tests/cover_shade_test.lua — Lumina
-- Run: luajit tests/cover_shade_test.lua   (from the plugin folder)
-- The shadow of the covers (lumina/ui/rounded.lua): two flat greys, at the right and under the cover, that never fill the
-- board of the shelf, touch the name under the cover or darken the same place twice.
package.path = "./?.lua;" .. package.path

local scale, shadow = 1, true
local night = false
local Screen = { scaleBySize = function(_, n) return math.ceil(n * scale) end }
setmetatable(Screen, { __index = function(_, k) if k == "night_mode" then return night end end })

-- A picture that keeps how dark each of its pixels is (0 = not touched), and how many times it was darkened.
local Bb = {}
Bb.__index = Bb
function Bb:getWidth() return self.w end
function Bb:getHeight() return self.h end
function Bb:setPixel(x, y, c) self[y * self.w + x] = c.alpha end
function Bb:dark(x, y, by)
    assert(x >= 0 and y >= 0 and x < self.w and y < self.h, "it darkens outside the page")
    if by <= 0 then return end
    local i = y * self.w + x
    assert(not self[i], "the same place is darkened twice: " .. x .. ", " .. y)
    self[i] = by
end
function Bb:darkenRect(x, y, w, h, by)
    for j = y, y + h - 1 do for i = x, x + w - 1 do self:dark(i, j, by) end end
end
function Bb:alphablitFrom(from, x, y, _sx, _sy, w, h)
    for j = 0, h - 1 do for i = 0, w - 1 do self:dark(x + i, y + j, from[j * from.w + i] / 255) end end
end
local function new(w, h) return setmetatable({ w = w, h = h }, Bb) end

package.preload["ffi/blitbuffer"] = function()
    return { new = new, Color8A = function(_, alpha) return { alpha = alpha } end, Color8 = function(a) return { a = a } end, TYPE_BB8A = 1 }
end
package.preload["device"] = function() return { screen = Screen } end
package.preload["ui/geometry"] = function() return { new = function(_, o) return o end } end
package.preload["ui/widget/widget"] = function() return { extend = function(_, o) return o end } end
package.preload["lumina.data.prefs"] = function() return { get = function() return shadow end } end
package.preload["lumina.ui.widgets"] = function() return {} end
local Rounded = require("lumina.ui.rounded")

local function read(path)
    local f = assert(io.open(path))
    local s = f:read("*a")
    f:close()
    return s
end
-- how far down the board of the shelf its light top goes, and how far under a cover its name begins
local shelf = read("lumina/ui/library_shelf.lua")
local BOARD = tonumber(shelf:match("local BOARD_DP = (%d+)"))
local FRONT = tonumber(shelf:match("math%.floor%(h %* (0%.%d+)%)\n"))
local ABOVE = tonumber(read("lumina/ui/cover_name.lua"):match("local ABOVE = (%d+)"))
assert(BOARD and FRONT and ABOVE, "the board and the names are measured as this test knows")

local function near(a, b) return math.abs(a - b) < 0.02 end

for _i, s in ipairs({ 1, 1.05, 1.5, 2, 2.33, 3 }) do
    scale = s
    for _j, size in ipairs({ { 130, 196 }, { 108, 160 }, { 60, 90 } }) do
        local w, h = math.floor(size[1] * s), math.floor(size[2] * s)
        local n, d = Rounded.shadeSize(w, h)
        assert(n > d and d >= 2, "it goes to the right more than down")
        local board = Screen:scaleBySize(BOARD)
        assert(d <= (board - math.floor(board * FRONT)) * 0.6, "it leaves clean a good part of the board, at " .. s)
        assert(d <= Screen:scaleBySize(ABOVE), "it ends before the name under the cover, at " .. s)
        for _k, r in ipairs({ 0, 4, 9, 21 }) do
            for _l, foot in ipairs({ r, 16 }) do
                local page = new(w + n + 8, h + d + 8)
                Rounded.shade(page, 2, 2, w, h, r, foot)
                local function at(x, y) return page[(y + 2) * page.w + x + 2] or 0 end
                local mid_x, mid_y = math.floor(w / 2), math.floor(h / 2)
                -- two greys, the dark one beside the cover, and nothing in between
                local right, under = {}, {}
                for i = 0, n - 1 do right[i] = at(w + i, mid_y) end
                for i = 0, d - 1 do under[i] = at(mid_x, h + i) end
                assert(near(right[0], 0.62) and near(right[n - 1], 0.27) and near(under[0], 0.62) and near(under[d - 1], 0.27), "two greys")
                for i = 1, n - 1 do assert(right[i] == right[i - 1] or near(right[i], 0.27) and near(right[i - 1], 0.62), "flat ones") end
                assert(at(w + n, mid_y) == 0 and at(mid_x, h + d) == 0, "and nothing past them")
                assert(at(-1, mid_y) == 0 and at(mid_x, -1) == 0 and at(w + n - 1, 0) == 0 and at(0, h + d - 1) == 0,
                    "none at the left or over the cover, nor out of its first corners")
                -- the corner pictures go on as the lines between them
                -- (their tip is smoothed)
                local tip, tail = at(w + n - 1, r + d - 1), at(foot + n - 1, h + d - 1)
                assert(near(at(w, r + d - 1), right[0]) and tip > 0.05 and tip < 0.29, "no step under the top corner")
                assert(near(at(w - r - 1, h + d - 1), at(w - r, h + d - 1)) and tail > 0.05 and tail < 0.29, "nor along the foot")
            end
        end
    end
end

-- Fainter at night; none when it is off.
scale = 2
local w, h = 200, 300
local day, dark, off = new(260, 360), new(260, 360), new(260, 360)
Rounded.shade(day, 2, 2, w, h, 9)
night = true
Rounded.shade(dark, 2, 2, w, h, 9)
night, shadow = false, false
Rounded.shade(off, 2, 2, w, h, 9)
local i = 150 * 260 + 2 + w
assert(dark[i] < day[i] and dark[i] > 0, "fainter at night")
for k in pairs(off) do assert(k == "w" or k == "h", "none when it is off") end
assert(Rounded.shadeSize(w, h) == 0, "and no room is kept for it")

print("cover_shade_test: ok")
