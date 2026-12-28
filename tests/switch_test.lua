-- Run from the plugin folder: luajit tests/switch_test.lua
-- There is one drawing of an on / off switch in Lumina (LuminaWidgets.switch): nobody draws another one with the letters of an icon
-- font, and it tells on from off by its color and by the side its knob is on.
local names = io.popen("ls lumina/ui/*.lua")
for name in names:lines() do
    local f = assert(io.open(name))
    local code = f:read("*a")
    f:close()
    assert(not code:find("EC20", 1, true) and not code:find("EC21", 1, true), name .. " draws a switch of its own")
end
names:close()

local f = assert(io.open("lumina/ui/widgets.lua"))
local code = f:read("*a")
f:close()
local part = assert(code:match("\n(local Switch = .-\nfunction LuminaWidgets%.switch.-\nend\n)"))
local env = setmetatable({
    Widget = { extend = function(_, c) c.__index = c function c:new(o) return setmetatable(o, self) end return c end },
    Screen = { scaleBySize = function(_, n) return n * 2 end }, Geom = { new = function(_, o) return o end }, LuminaWidgets = {},
    Blitbuffer = { COLOR_BLACK = 0, COLOR_WHITE = 255, COLOR_DARK_GRAY = 0x88 },
}, { __index = _G })
local chunk = assert(loadstring(part))
setfenv(chunk, env)()
local function draw(on, dim)
    local switch, w = env.LuminaWidgets.switch(on, dim)
    local put = {}
    switch:paintTo({ paintRoundedRect = function(_, x, y, bw, bh, color)
        assert(x >= 100 and y >= 50 and x + bw <= 100 + w and y + bh <= 50 + switch.h, "out of its place")
        put[#put + 1] = { x = x, w = bw, color = color }
    end }, 100, 50)
    local knob = put[#put]
    return put[1].color, put[#put - 1].color, knob.color, knob.x + knob.w / 2 > 100 + w / 2 and "right" or "left"
end
local function check(want, ...) local got = table.concat({ ... }, " ") assert(got == want, got .. "   and not   " .. want) end
check("0 0 255 right", draw(true))
check("0 255 0 left", draw(false))
check("0 255 0 left", draw(nil))
check("136 136 255 right", draw(true, true))
check("136 255 136 left", draw(false, true))
print("ok")
