-- Run from the plugin folder: luajit tests/home_slots_test.lua
-- How the views of the top of Home share it in each Format: every view is in one page and in one place, no two places are over
-- each other, they fill the whole top and nothing is out of it.
package.path = "./?.lua;" .. package.path
package.preload["lumina.i18n"] = function() return setmetatable({}, { __call = function(_, s) return s end }) end
G_reader_settings = { readSetting = function() end, saveSetting = function() end, delSetting = function() end }
local Slots = require("lumina.ui.home_slots")

-- The pages, in the order of the views
local ALL = { "current", "goal", "quote", "week", "calendar", "clock", "finish" }
local function pages(layout, n)
    local views, out = {}, {}
    for i = 1, n do views[i] = ALL[i] end
    for i, page in ipairs(Slots.pages(views, layout)) do out[i] = table.concat(page, " ") end
    return table.concat(out, " | ")
end
assert(pages("one", 3) == "current | goal | quote")
assert(pages("pair", 3) == "current goal | quote")
assert(pages("lead", 3) == "current goal quote" and pages("trio", 3) == pages("lead", 3))
assert(pages("lead", 7) == "current goal quote | week calendar clock | finish")
assert(pages("quad", 4) == "current goal quote week")
assert(pages("quad", 7) == "current goal quote week | calendar clock finish")
assert(pages("strip", 5) == "current goal", "one line has no second page")
for _i, layout in ipairs({ "one", "pair", "lead", "trio", "quad", "strip" }) do assert(pages(layout, 1) == "current", layout) end

-- The card of the actions is one more of them: until 1.1.33 it had a page of its own with three or four at a time
local function with(layout, text)
    local views, out = {}, {}
    for id in text:gmatch("%S+") do views[#views + 1] = id end
    for i, page in ipairs(Slots.pages(views, layout)) do out[i] = table.concat(page, " ") end
    return table.concat(out, " | ")
end
assert(with("one", "current actions goal") == "current | actions | goal")
assert(with("pair", "current actions goal") == "current actions | goal")
for _i, layout in ipairs({ "lead", "trio" }) do
    assert(with(layout, "current goal actions quote week") == "current goal actions | quote week")
    assert(with(layout, "actions current goal quote") == "actions current goal | quote")
    assert(with(layout, "current goal quote actions") == "current goal quote | actions")
    assert(with(layout, "actions") == "actions")
end
assert(with("quad", "current actions goal quote week clock") == "current actions goal quote | week clock")

-- The places, at any size of the top
local GAP = 19
for _i, size in ipairs({ { 1152, 420 }, { 1153, 421 }, { 1576, 437 }, { 545, 200 }, { 301, 133 } }) do
    local w, h = size[1], size[2]
    for _j, layout in ipairs({ "one", "pair", "lead", "trio", "quad" }) do
        for n = 1, 4 do
            local places, what = Slots.of(n, layout, w, h, GAP), ("%s, %d in %dx%d"):format(layout, n, w, h)
            assert(#places == n, what .. ": a place for each view")
            local right, bottom, area = 0, 0, 0
            for i, a in ipairs(places) do
                assert(a.x >= 0 and a.y >= 0 and a.w > 0 and a.h > 0 and a.x + a.w <= w and a.y + a.h <= h, what .. ": out of the top")
                for _k, v in ipairs({ a.x, a.y, a.w, a.h }) do assert(v == math.floor(v), what .. ": half a dot") end
                assert(a.h == h or a.size == "small" and a.h < h, what .. ": only a small one is lower than the top")
                assert((a.size == "tall") == (layout == "trio" and n == 3), what .. ": the narrow ones are of the trio")
                right, bottom, area = math.max(right, a.x + a.w), math.max(bottom, a.y + a.h), area + a.w * a.h
                for j = i + 1, n do
                    local b = places[j]
                    local across = math.max(a.x, b.x) - math.min(a.x + a.w, b.x + b.w)
                    local down = math.max(a.y, b.y) - math.min(a.y + a.h, b.y + b.h)
                    assert(math.max(across, down) >= GAP, what .. ": two views with less than the gap between them")
                end
                -- (a finger on it finds it, from one corner to the other)
                assert(Slots.at(places, a.x, a.y) == a and Slots.at(places, a.x + a.w - 1, a.y + a.h - 1) == a, what .. ": the finger")
            end
            assert(right == w and bottom == h, what .. ": the whole top is used")
            assert(area >= w * h - 2 * GAP * (w + h) - 4, what .. ": nothing is left empty but the gaps")
            assert(n == 1 or Slots.at(places, places[1].w, 1) == nil, what .. ": between two views there is none")
        end
    end
end
local lead = Slots.of(3, "lead", 1152, 420, GAP)
assert(not lead[1].size and lead[1].h == 420 and lead[2].size == "small" and lead[3].size == "small", "the first is the large one")
assert(lead[2].x == lead[3].x and lead[2].y == 0 and lead[3].y > lead[2].h, "and the other two are at its right, one under the other")
local quad = Slots.of(4, "quad", 1152, 420, GAP)
assert(quad[2].y == quad[1].y and quad[3].x == quad[1].x, "four: from left to right, and then the second row")
-- The marks of one line have only an x: they are as tall as it is.
assert(Slots.at({ { x = 10, w = 5 }, { x = 20, w = 5 } }, 22, 999).x == 20)
print("ok")
