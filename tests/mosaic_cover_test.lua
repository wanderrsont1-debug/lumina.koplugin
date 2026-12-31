-- Run from the plugin folder: luajit tests/mosaic_cover_test.lua
-- In the picture of a group with several covers in it (ui/mosaic_cover.lua), a book without a picture has its drawn cover, made for
-- its place, and not an empty grey square. At night it is inverted like the others, and the drawing that is kept is not touched.
package.path = "./?.lua;" .. package.path
local night, real, painted, kept, broken = false, {}, nil, {}, false
local cut                  -- where the last cover was cut from: how much of its top is out
local function bitmap(name, w, h)
    local b = { name = name, w = w, h = h, inverted = false, freed = false }
    function b:getWidth() return self.w end
    function b:getHeight() return self.h end
    function b:getType() return 1 end
    function b:copy() return bitmap(self.name, self.w, self.h) end
    function b:scale(tw, th) return bitmap(self.name, tw, th) end
    function b:blitFrom(src, _x, _y, _sx, sy) self.name, cut = src.name, sy end
    function b:invertRect() self.inverted = not self.inverted end
    function b:free() assert(not self.keep, "the drawing that is kept was let go") self.freed = true end
    return b
end
package.preload["ffi/blitbuffer"] = function() return { Color8 = function(v) return v end, COLOR_WHITE = 255, new = function(w, h) return bitmap("", w, h) end } end
package.preload["device"] = function() return { screen = setmetatable({ scaleBySize = function(_, n) return n * 2 end }, { __index = function(_, k) if k == "night_mode" then return night end end }) } end
package.preload["ui/geometry"] = function() return { new = function(_, o) return o end } end
package.preload["ui/widget/widget"] = function() return { extend = function(_, class) class.__index = class
    class.new = function(_, o) setmetatable(o, class) if o.init then o:init() end return o end return class end } end
package.preload["lumina.data.covers"] = function() return { get = function(file, w, h) return real[file] and bitmap(file, w, h) or nil end } end
package.preload["lumina.data.prefs"] = function() return { outlineLook = function() return "thin" end } end
package.preload["lumina.ui.pictures"] = function() return {} end
package.preload["lumina.ui.rounded"] = function() return { enabled = function() return false end, radiusFor = function() return 0 end, shade = function() end } end
package.preload["lumina.ui.widgets"] = function() return { outlineWidth = function() return 2 end, outlineColor = function() return 0x55 end,
    titlePicture = function(file, w, h)
        if broken then error("no memory") end
        local b = bitmap("drawn " .. file, w, h)
        b.keep = true kept[#kept + 1] = b
        return b
    end } end
local Mosaic = require("lumina.ui.mosaic_cover")
local function paint(look, files)
    painted = {}
    local grey = 0
    Mosaic.build(look, files, 200, 300):paintTo({
        paintRect = function(_, _x, _y, _w, _h, color) if color == 0xDD then grey = grey + 1 end end,
        blitFrom = function(_, b, x, y, _sx, _sy, w, h)
            assert(b.w == w and b.h == h and x >= 0 and y >= 0 and x + w <= 200 and y + h <= 300, "in its place, whole")
            painted[#painted + 1] = b.name .. (b.inverted and "*" or "")
        end }, 0, 0)
    return table.concat(painted, ", "), grey
end

real = { a = true, b = true }
local got, grey = paint("mosaic", { "a", "b", "c" })
assert(got == "a, b, drawn c" and grey == 0, got .. "; empty squares: " .. grey)
assert(paint("mosaic", { "c", "a" }) == "drawn c, a", "the big one too")
got, grey = paint("four", { "a", "c", "d", "b" })
assert(got == "a, drawn c, drawn d, b" and grey == 0, got)
night = true
assert(paint("mosaic", { "a", "b", "c" }) == "a*, b*, drawn c*", "at night all of them alike")
for _i, b in ipairs(kept) do assert(not b.inverted and not b.freed, "the one that is kept is as it was") end
-- the one cover of the card of a folder (folder_card.lua): drawn in the part that is seen, over the band with the name
local n = #kept
local tile = Mosaic.drawnTile("c", 200, 300, 240)
assert(tile.w == 200 and tile.h == 300 and tile.name == "drawn c" and tile.inverted, "all of its place, and inverted at night")
assert(#kept == n + 1 and kept[n + 1].h == 240 and not kept[n + 1].inverted, "with the title over the band")
assert(Mosaic.drawnTile("c", 200, 300).h == 300 and kept[#kept].h == 300 and Mosaic.drawnTile(nil, 200, 300) == nil, "no band; and a folder with no book")
-- only the covers, for a card that has more than them (group_foot.lua): they fill the place they are given, whatever its shape, with
-- nothing round them; one book alone, and the picture that is only the first cover, are one cover
night = false
local function covers(look, files)
    local out, lines = {}, 0
    Mosaic.paint({
        paintRect = function(_, _x, _y, _w, _h, color) if color == 0x55 then lines = lines + 1 end end,
        blitFrom = function(_, b, x, y, _sx, _sy, w, h)
            assert(x >= 7 and y >= 9 and x + w <= 207 and y + h <= 159, "in its place")
            out[#out + 1] = b.name .. " " .. w .. "x" .. h
        end }, look, files, 7, 9, 200, 150)
    assert(lines == 0, "no outline")
    return table.concat(out, ", ")
end
assert(covers("plain", { "a", "b", "c" }) == "a 200x150" and covers("mosaic", { "a" }) == "a 200x150" and covers("four", { "c" }) == "drawn c 200x150")
assert(covers("mosaic", { "a", "b" }) == "a 121x150, b 75x150" and select(2, covers("four", { "a", "b", "a", "b" }):gsub("98x73", "")) == 4,
    covers("mosaic", { "a", "b" }) .. " / " .. covers("four", { "a", "b", "a", "b" }))
-- and what is too tall for that short place is cut at the bottom, not through the title; elsewhere, from the middle
cut = nil
assert(covers("plain", { "a" }) == "a 200x150" and cut == 0, "its top is seen: " .. tostring(cut))
local wide = Mosaic.tileBitmap("a", 200, 150)
assert(wide.w == 200 and wide.h == 150 and cut == 75, "from the middle: " .. tostring(cut))
night = true
broken = true
assert(Mosaic.drawnTile("c", 200, 300, 240) == nil)
got, grey = paint("mosaic", { "a", "b", "c" })
assert(got == "a*, b*" and grey == 1, "when it cannot be drawn, the grey square, and nothing breaks")
print("ok")
