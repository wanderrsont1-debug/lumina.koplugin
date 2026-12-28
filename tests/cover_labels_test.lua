-- Run from the plugin folder: luajit tests/cover_labels_test.lua
-- The labels inside a cover: each one with its switch, in its place, never over another or out of the cover, whatever its size.
package.path = "./?.lua;" .. package.path
local off, nothing = {}, function() end
local Widget = {}
function Widget:extend(o) o = o or {} self.__index = self return setmetatable(o, self) end
function Widget:new(o) return self.extend(self, o) end
package.preload["ui/widget/widget"] = function() return Widget end
package.preload["ui/widget/textwidget"] = function() return { new = function(_, o)
    o.getSize = function() return { w = math.ceil(#o.text * o.face.size * 0.6), h = math.ceil(o.face.size * 1.36) } end
    o.getBaseline = function() return o.face.size end
    o.paintTo, o.free = nothing, nothing
    return o
end } end
package.preload["ui/geometry"] = function() return { new = function(_, o) return o end } end
local function picture(w, h)
    return { getWidth = function() return w end, getHeight = function() return h end, paintRect = nothing, setPixel = nothing, free = nothing,
        getPixel = function() return { getColor8 = function() return { a = 0 } end } end }
end
package.preload["ffi/blitbuffer"] = function() return { COLOR_BLACK = 0, COLOR_WHITE = 255, Color8 = function(n) return n end, Color8A = nothing, new = picture } end
local scale = 2
package.preload["device"] = function() return { screen = { scaleBySize = function(_, n) return math.ceil(n * scale) end } } end
package.preload["lumina.i18n"] = function() return function(s) return s end end
package.preload["lumina.data.prefs"] = function() return { get = function(name) return not off[name] end } end
package.preload["lumina.ui.widgets"] = function() return { face = function(n) return { size = n * scale } end, outlineWidth = function() return 2 end } end
-- (a picture says what it is by the start of its key)
package.preload["lumina.ui.pictures"] = function() return { get = function(key, _files, draw)
    local pic = draw()
    pic.key = key
    return pic
end } end
local round = 20
package.preload["lumina.ui.rounded"] = function() return { enabled = function() return round > 0 end, radiusFor = function() return round end } end
local CoverLabels = require("lumina.ui.cover_labels")

local function drawn(w, h, o)
    local out = { bars = {} }
    local child = { getSize = function() return { w = w, h = h } end, paintTo = nothing }
    local cover = CoverLabels.wrap(child, o)
    if cover == child then return nil end
    cover:paintTo({
        paintRoundedRect = function(_, x, y, bw, bh, color) out.bars[#out.bars + 1] = { x = x, y = y, w = bw, h = bh, color = color } end,
        alphablitFrom = function(_, pic, x, y, _sx, _sy, pw, ph)
            local what = pic.key:match("^%a+")
            if what == "rod" then out.bars[#out.bars + 1] = { x = x, y = y, w = pw, h = ph } return end
            if what == "tab" then what = pic.key:find("tab dark", 1, true) and "percent" or "volume" end
            assert(not out[what], "each one once")
            out[what] = { x = x, y = y, w = pw, h = ph, key = pic.key }
        end,
    }, 0, 0)
    return out
end

local ALL = { volume = 2, favorite = true, percent = "62%", bar = 0.62, pages = 336 }
local function with(change)
    local o = {}
    for k, v in pairs(ALL) do o[k] = v end
    for k, v in pairs(change) do o[k] = v or nil end
    return o
end
assert(drawn(261, 391, {}) == nil and drawn(261, 391, nil) == nil, "nothing to say: the cover as it is")

-- The cover of the drawing that was approved: all of them, with the whole word.
local d = drawn(261, 391, ALL)
assert(d.volume and d.ribbon and d.percent and d.capsule and #d.bars == 2 and d.volume.key:find("Vol. 2", 1, true))
assert(d.volume.x == 2 and d.volume.y == 2 and d.percent.x + d.percent.w == 259, "in the two corners, inside the outline")
assert(d.ribbon.x > d.volume.x + d.volume.w and d.ribbon.y == 2, "the ribbon goes after the volume")
assert(drawn(261, 391, with{ volume = false }).ribbon.x < 20, "alone it goes to the left")
assert(drawn(261, 391, with{ volume = 2.5 }).volume.key:find("Vol. 2.5", 1, true) and drawn(261, 391, with{ volume = 0 }).volume, "any number")

local usual = d.volume.w
round = 48
d = drawn(261, 391, ALL)
assert(d.volume.w > usual and drawn(261, 391, with{ volume = false }).ribbon.x > 14, "a very round corner does not cut the letters")
round = 0
assert(drawn(261, 391, ALL).volume.w == usual, "straight corners")
round = 20

-- One at a time.
for name in pairs(ALL) do
    local one = drawn(261, 391, { [name] = ALL[name] })
    local at = ({ favorite = "ribbon", pages = "capsule" })[name] or name
    for _i, other in ipairs({ "volume", "ribbon", "percent", "capsule" }) do assert((one[other] ~= nil) == (other == at), name .. " alone: " .. other) end
    assert(#one.bars == (name == "bar" and 4 or 0), name .. " alone: the bar")
end
assert(drawn(261, 391, { pages = 336 }).capsule.x < 30, "the pages alone are at the left: the round mark goes at the right")

-- Every size of cover, on a large and on a small screen: inside it, one beside the other, and what gives way is what was agreed.
local seen = { short = 0, bare = 0, full = 0 }
for _i, dpi in ipairs({ 1, 2, 3 }) do
    scale = dpi
    for w = 30 * dpi, 200 * dpi, 3 do
        local h = math.floor(w * 1.5)
        for _j, o in ipairs({ ALL, with{ pages = 1450, volume = 12.5, percent = "100%", bar = 1 }, with{ volume = false }, with{ favorite = false }, with{ bar = false }, with{ bar = 0.001, percent = "1%" } }) do
            local c = drawn(w, h, o)
            local list = { c.volume, c.ribbon, c.percent, c.capsule }
            for k = 1, 4 do
                local b = list[k]
                if b then assert(b.x >= 0 and b.y >= 0 and b.x + b.w <= w and b.y + b.h <= h, "inside a cover " .. w .. " wide") end
            end
            for _k, b in ipairs(c.bars) do assert(b.x > 0 and b.x + b.w < w and b.w >= b.h, "the bar too") end
            local left = 0
            for _k, name in ipairs({ "volume", "ribbon", "percent" }) do
                if c[name] then
                    assert(c[name].x >= left, name .. " over another, " .. w .. " wide")
                    left = c[name].x + c[name].w
                end
            end
            if c.capsule and #c.bars > 0 then
                assert(c.bars[1].x > c.capsule.x and c.bars[1].x + c.bars[1].w < c.capsule.x + c.capsule.w and c.bars[2].w <= c.bars[1].w, "the bar is in the capsule")
            end
            if o.bar then assert(#c.bars > 0, "the pages go before the bar") end
            if o.percent and w >= 50 * dpi then assert(c.percent, "the percentage stays") end
            if o == ALL then
                if not c.capsule then seen.bare = seen.bare + 1 elseif c.ribbon and c.volume.key:find("Vol", 1, true) then seen.full = seen.full + 1 end
                if c.volume and not c.volume.key:find("Vol", 1, true) then seen.short = seen.short + 1 end
            end
        end
    end
end
assert(seen.full > 0 and seen.short > 0 and seen.bare > 0, "the three cases were seen")

off.cover_pages = true
assert(not CoverLabels.shown("pages") and CoverLabels.shown("bar"))
print("ok")
