-- Run from the plugin folder: luajit tests/cover_progress_test.lua
-- What a cover says of how far its book is: a bar inside it while it is being read, a round mark once there is something else to say.
package.path = "./?.lua;" .. package.path
local look = "foot"
local Widget = {}
function Widget:extend(o) o = o or {} self.__index = self return setmetatable(o, self) end
function Widget:new(o) return self.extend(self, o) end
package.preload["ui/widget/widget"] = function() return Widget end
package.preload["ui/widget/textwidget"] = function() return {} end
package.preload["ui/geometry"] = function() return { new = function(_, o) return o end } end
package.preload["ffi/blitbuffer"] = function() return { COLOR_BLACK = 0, COLOR_WHITE = 255, Color8 = function(n) return n end } end
package.preload["device"] = function() return { screen = { scaleBySize = function(_, n) return math.ceil(n * 2) end } } end
package.preload["lumina.data.prefs"] = function() return { progressLook = function() return look end } end
package.preload["lumina.ui.widgets"] = function() return {
    makeCover = function(_, w, h) return { getSize = function() return { w = w, h = h } end, paintTo = function() end } end, outlineWidth = function() return 2 end,
} end
package.preload["lumina.ui.marks"] = function() return {} end
package.preload["lumina.ui.pictures"] = function() return {} end
package.preload["lumina.ui.rounded"] = function() return { wrap = function(child) return child end } end
local CoverProgress = require("lumina.ui.cover_progress")

local function drawn(cover)
    local boxes = {}
    cover:paintTo({ paintRoundedRect = function(_, x, y, w, h, color) boxes[#boxes + 1] = { x = x, y = y, w = w, h = h, color = color } end }, 100, 50)
    return boxes
end
local reading, read = CoverProgress.state(0.5), CoverProgress.state(1, true)
local hold, following = CoverProgress.state(0.3, false, true), CoverProgress.state(nil, false, false, true)
assert(CoverProgress.state(0, false, false, false) == nil, "nothing to tell of a book that was not started")

-- In the cover: the bar for the one that is being read, and no number anywhere.
for _i, w in ipairs({ 80, 160, 261, 400 }) do
    for _j, pct in ipairs({ 0.001, 0.18, 0.5, 0.99, 1 }) do
        local h = math.floor(w * 1.5)
        local cover, mark = CoverProgress.cover("a", w, h, CoverProgress.state(pct))
        assert(mark == nil, "no mark while it is being read")
        local boxes = drawn(cover)
        assert(#boxes == 4)
        for _k, b in ipairs(boxes) do
            assert(b.x > 100 and b.y > 50 and b.x + b.w < 100 + w and b.y + b.h < 50 + h and b.w >= b.h, "inside the cover, at " .. pct)
        end
        local inside, full = boxes[3], boxes[4]
        assert(full.x == inside.x and full.w <= inside.w and full.color == 0, "never longer than the bar")
    end
end
for _i, state in ipairs({ read, hold, following }) do
    local cover, mark = CoverProgress.cover("a", 261, 391, state)
    assert(mark and mark:getSize().w == CoverProgress.sealSize() and #drawn(cover) == 0, "the mark alone, with no bar")
end
local cover, mark = CoverProgress.cover("a", 261, 391, nil)
assert(mark == nil and #drawn(cover) == 0)
local small = CoverProgress.sealSize()

-- The seal has all of them, and is larger: the percentage goes in it.
look = "seal"
assert(CoverProgress.sealSize() > small)
for _i, state in ipairs({ reading, read, hold, following }) do
    local plain, seal = CoverProgress.cover("a", 261, 391, state)
    assert(seal and #drawn(plain) == 0)
end
for _i, other in ipairs({ "under", "off" }) do
    look = other
    local plain, none = CoverProgress.cover("a", 261, 391, reading)
    assert(none == nil and #drawn(plain) == 0, other .. ": nothing on the cover")
end
print("ok")
