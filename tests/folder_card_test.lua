-- Run from the plugin folder: luajit tests/folder_card_test.lua
-- The card of a folder, a series or an author (ui/folder_card.lua) shows the cover of its first book; one that has no picture shows
-- its drawn cover, over the band with the name, and only a folder with no book at all has an icon.
package.path = "./?.lua;" .. package.path
local drawn, put, icons, painted = {}, {}, {}, 0
local function words(o) return { getSize = function() return { w = 20, h = 20 } end, isTruncated = function() return false end, paintTo = function() end, free = function() end, text = o.text } end
local fakes = {
    ["device"] = { screen = { scaleBySize = function(_, n) return n * 2 end } },
    ["ffi/blitbuffer"] = { Color8 = function(n) return n end, COLOR_WHITE = 255, COLOR_BLACK = 0, COLOR_DARK_GRAY = 0x88 },
    ["ui/geometry"] = { new = function(_, o) return o end },
    ["ui/widget/widget"] = { extend = function(_, class) class.__index = class function class:new(o) setmetatable(o, self) if o.init then o:init() end return o end return class end },
    ["ui/widget/textwidget"] = { new = function(_, o) return words(o) end }, ["ui/widget/textboxwidget"] = { new = function(_, o) return words(o) end },
    ["lumina.i18n"] = function(s) return s end,
    ["lumina.ui.group_progress"] = { bar = function() return words{} end },
    ["lumina.ui.mosaic_cover"] = {
        tileBitmap = function(file) return file == "real" and { name = "real", free = function() end } or nil end,
        drawnTile = function(file, w, h, seen)
            if not file then return nil end
            drawn = { file = file, w = w, h = h, seen = seen }
            return { name = "drawn", free = function() end }
        end },
    ["lumina.ui.option_sheet"] = { iconWidget = function(name) icons[#icons + 1] = name return { paintTo = function() painted = painted + 1 end, getSize = function() return { w = 20, h = 20 } end, free = function() end } end },
    ["lumina.ui.rounded"] = { enabled = function() return false end, shade = function() end, radiusFor = function() return 0 end },
    ["lumina.ui.widgets"] = { boxLine = function() return 2 end, outlineColor = function() return 0x55 end, face = function(n) return { size = n } end },
}
for name, fake in pairs(fakes) do package.preload[name] = function() return fake end end
local FolderCard = require("lumina.ui.folder_card")
local function paint(file, opts)
    drawn, put, icons, painted = {}, {}, {}, 0
    local card = FolderCard.build("Duna", 3, file, 200, 300, opts)
    icons, painted = {}, 0
    card:paintTo({ paintRect = function() end, paintRoundedRect = function() end, blitFrom = function(_, bm, _x, _y, _sx, _sy, w, h) put[#put + 1] = bm.name .. " " .. w .. "x" .. h end }, 0, 0)
    return card
end
local card = paint("real")
assert(put[1] == "real 200x" .. card.card_h and not drawn.file and #icons == 0, "its cover")
card = paint("plain")
assert(put[1] == "drawn 200x" .. card.card_h and drawn.file == "plain" and drawn.h == card.card_h and #icons == 0, "the drawn one")
assert(card.band_h > 0 and drawn.seen == card.card_h - card.band_h, "with its title over the band with the name")
card = paint("plain", { compact = true })
assert(drawn.seen == card.card_h and #icons == 0, "all of it, in a list, where there is no band")
card = paint(nil, { icon = "heart" })
assert(#put == 0 and icons[1] == "heart", "a folder with nothing in it")
print("ok")
