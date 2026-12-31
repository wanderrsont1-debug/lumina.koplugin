-- Run from the plugin folder: luajit tests/folder_card_test.lua
-- The card of a folder, a series or an author (ui/folder_card.lua) shows the cover of its first book; one that has no picture shows
-- its drawn cover, and only a folder with no book at all has an icon. Its sheets are inside its place, or over it.
package.path = "./?.lua;" .. package.path
local drawn, put, icons, painted = {}, {}, {}, 0
local fakes = {
    ["device"] = { screen = { scaleBySize = function(_, n) return n * 2 end } },
    ["ffi/blitbuffer"] = { Color8 = function(n) return n end, COLOR_WHITE = 255, COLOR_BLACK = 0, COLOR_DARK_GRAY = 0x88 },
    ["ui/geometry"] = { new = function(_, o) return o end },
    ["ui/widget/widget"] = { extend = function(_, class) class.__index = class function class:new(o) setmetatable(o, self) if o.init then o:init() end return o end return class end },
    ["lumina.ui.mosaic_cover"] = {
        tileBitmap = function(file) return file == "real" and { name = "real", free = function() end } or nil end,
        drawnTile = function(file, w, h, seen)
            if not file then return nil end
            drawn = { file = file, w = w, h = h, seen = seen }
            return { name = "drawn", free = function() end }
        end },
    ["lumina.ui.option_sheet"] = { iconWidget = function(name) icons[#icons + 1] = name return { paintTo = function() painted = painted + 1 end, getSize = function() return { w = 20, h = 20 } end, free = function() end } end },
    ["lumina.ui.rounded"] = { enabled = function() return false end, shade = function() end, radiusFor = function() return 0 end },
    ["lumina.ui.widgets"] = { boxLine = function() return 2 end, outlineColor = function() return 0x55 end },
}
for name, fake in pairs(fakes) do package.preload[name] = function() return fake end end
local FolderCard = require("lumina.ui.folder_card")
local top
local function paint(file, opts)
    drawn, put, icons, painted, top = {}, {}, {}, 0, 0
    local card = FolderCard.build(file, 200, 300, opts)
    card:paintTo({ paintRect = function(_, _x, y) top = math.min(top, y) end, paintRoundedRect = function() end,
        blitFrom = function(_, bm, _x, _y, _sx, _sy, w, h) put[#put + 1] = bm.name .. " " .. w .. "x" .. h end }, 0, 0)
    return card
end
local card = paint("real")
assert(card.card_h == 300 - 12 and top == 0, "with room for the sheets")
assert(put[1] == "real 200x288" and not drawn.file and #icons == 0, "its cover")
card = paint("plain", { above = true })
assert(card.card_h == 300 and top == -12 and FolderCard.ABOVE_DP == 6, "the sheets over it")
assert(put[1] == "drawn 200x300" and drawn.file == "plain" and drawn.seen == 300 and #icons == 0, "the drawn one, all of it")
card = paint(nil, { icon = "heart" })
assert(#put == 0 and icons[1] == "heart" and painted == 1, "a folder with nothing in it")
card = paint("real")
card:free()
put = {}
card:paintTo({ paintRect = function() end, paintRoundedRect = function() end, blitFrom = function() put[1] = true end }, 0, 0)
assert(#put == 0, "let go: no cover is read")
print("ok")
