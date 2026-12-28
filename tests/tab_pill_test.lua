-- Run from the plugin folder: luajit tests/tab_pill_test.lua
-- The tabs of Home and of the Library: in one row, at one size, whichever of them is open, and never out of their place.
package.path = "./?.lua;" .. package.path
local freed = 0
local Widget = {}
function Widget:extend(o) o = o or {} self.__index = self return setmetatable(o, self) end
function Widget:new(o) o = self.extend(self, o) if o.init then o:init() end return o end
package.preload["ui/widget/widget"] = function() return Widget end
package.preload["ui/geometry"] = function() return { new = function(_, o) return o end } end
package.preload["ffi/blitbuffer"] = function() return { COLOR_BLACK = 0, COLOR_WHITE = 255, Color8 = function(n) return n end } end
package.preload["device"] = function() return { screen = { scaleBySize = function(_, n) return math.ceil(n * 2) end } } end
package.preload["lumina.data.fonts"] = function() return { signature = function() return "f" end } end
package.preload["lumina.ui.widgets"] = function() return { face = function(size) return { size = size } end } end
package.preload["lumina.ui.smooth"] = function() return { picture = function(w, h) return { w = w, h = h, free = function() freed = freed + 1 end, paintTo = function() end } end } end
package.preload["ui/widget/textwidget"] = function()
    return { new = function(_, o)
        o.getSize = function() return { w = math.ceil(#o.text * o.face.size * (o.bold and 1.2 or 1.05)), h = 2 * o.face.size } end
        o.free, o.paintTo = function() end, function() end
        return o
    end }
end
local TabPill = require("lumina.ui.tab_pill")

local NAMES = { "Home", "Recent", "Library", "Series", "Authors", "Collections", "Genres", "To be read", "Favorites", "Actions" }
local fitted, refused = 0, 0
for n = 1, #NAMES do
    local labels = {}
    for i = 1, n do labels[i] = NAMES[i] end
    for room = 200, 2000, 50 do
        local size, space = TabPill.fit(labels, room, 44, 12)
        if not size then
            refused = refused + 1
        else
            fitted = fitted + 1
            assert(space <= 44 and (n == 1 or space >= 12) and size >= 13 and size <= 16, "the size and the space")
            for open = 1, n do
                local half, total = math.floor(space / 2), 0
                for i = 1, n do
                    local tab = TabPill:new{ text = labels[i], selected = i == open, size = size, height = 82, pad_l = i > 1 and half or 0, pad_r = i < n and half or 0 }
                    assert(tab.label.fgcolor == (i == open and 255 or 0x55) and (tab.pill ~= nil) == (i == open), "only the open one is a pill")
                    assert(tab.label.face.size == size, "the open one has letters as large as the others")
                    if tab.pill then assert(tab.pill.w == tab.width - tab.pad_l - tab.pad_r and tab.pill.h < 82 and tab.pill.h > 2 * size, "the pill, around its name and lower than the row") end
                    total = total + tab.width
                    tab:free()
                end
                assert(total <= room, n .. " tabs in " .. room .. ": " .. total .. " with number " .. open .. " open")
            end
        end
    end
end
assert(fitted > 50 and refused > 50 and freed > 0, "both cases were seen")
print("ok")
