-- Run from the plugin folder: luajit tests/faded_icon_test.lua
-- An icon that is off is light grey, and what is around its lines keeps the colour it had: on a grey row (one that is being
-- dragged in Settings) there was a lighter square behind it.
package.path = "./?.lua;" .. package.path
-- The rest of widgets.lua asks for most of KOReader: anything will do for it here.
local any
any = setmetatable({}, { __index = function() return any end, __call = function() return any end })
local Widget = {}
function Widget:extend(o) return setmetatable(o or {}, { __index = self }) end
function Widget:new(o) return setmetatable(o or {}, { __index = self }) end
-- A picture of w x h greys, 0 to 255.
local BB = {}
BB.__index = BB
local function new(w, h, value)
    local bb = setmetatable({ w = w, h = h }, BB)
    for i = 0, w * h - 1 do bb[i] = value or 0 end
    return bb
end
function BB:getType() return 1 end
function BB:free() end
local function blend(self, src, x, y, sx, sy, w, h, by)
    for j = 0, h - 1 do for i = 0, w - 1 do
        local to = (y + j) * self.w + x + i
        self[to] = self[to] * (1 - by) + src[(sy + j) * src.w + sx + i] * by
    end end
end
function BB:blitFrom(src, x, y, sx, sy, w, h) blend(self, src, x, y, sx, sy, w, h, 1) end
function BB:addblitFrom(src, x, y, sx, sy, w, h, by) blend(self, src, x, y, sx, sy, w, h, by) end
function BB:lightenRect(x, y, w, h, by) blend(self, new(w, h, 255), x, y, 0, 0, w, h, by) end
local fakes = { ["ffi/blitbuffer"] = setmetatable({ new = new }, { __index = any }), ["ui/widget/widget"] = Widget,
    ["ui/geometry"] = { new = function(_, o) return o end } }
table.insert(package.loaders, 2, function(name)
    if name == "lumina.ui.widgets" then return nil end
    return function() return fakes[name] or any end
end)
local Widgets = require("lumina.ui.widgets")

-- an icon of 4 x 4 with one black line
local icon = { getSize = function() return { w = 4, h = 4 } end, paintTo = function(_, bb, x, y)
    for i = 0, 3 do bb[(y + 1) * bb.w + x + i] = 0 end
end }
for _i, ground in ipairs({ 255, 228, 0 }) do
    local bb = new(8, 8, ground)
    Widgets.faded(icon):paintTo(bb, 2, 2)
    for i = 0, 63 do
        local line = math.floor(i / 8) == 3 and i % 8 >= 2 and i % 8 < 6
        assert(math.abs(bb[i] - (line and ground * 0.67 or ground)) < 0.01, "ground " .. ground .. ", dot " .. i .. ": " .. bb[i])
    end
end
print("ok")
