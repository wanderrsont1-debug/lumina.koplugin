-- Run from the plugin folder: luajit tests/pictures_test.lua
-- The pictures of the shelf that are kept (fans, boxes, cases, seals): drawn once, drawn again when what they show
-- changes, and never more memory than they may take.
package.path = "./?.lua;" .. package.path
local versions, prefs, budget, night, warned = {}, {}, 12 * 1024 * 1024, false, 0
local screen = setmetatable({ isColorEnabled = function() return false end }, { __index = function(_, k) if k == "night_mode" then return night end end })
package.preload["ffi/blitbuffer"] = function() return { TYPE_BB8 = 1, Color8 = function(grey) return grey end,
    new = function() return { paintRect = function(self, _x, _y, _w, _h, grey) self.grey = grey end } end } end
package.preload["device"] = function() return { screen = screen } end
package.preload["logger"] = function() return { warn = function() warned = warned + 1 end } end
package.preload["lumina.data.covers"] = function() return {
    version = function(file) return versions[file] or 0 end, budget = function() return budget end } end
package.preload["lumina.data.prefs"] = function() return {
    coversSignature = function() return tostring(prefs.corners) .. tostring(prefs.outline) .. tostring(prefs.shadow) end } end
package.preload["lumina.data.fonts"] = function() return { signature = function() return prefs.font end } end
local Pictures = require("lumina.ui.pictures")

local drawn = 0
local function bitmap(kb) return { stride = 1024, getHeight = function() return kb end } end
local function get(key, files, kb)
    return Pictures.get(key, files, function() drawn = drawn + 1 return bitmap(kb or 10) end)
end
local function draws(what, n, f) local before = drawn f() assert(drawn - before == n, what .. ": " .. (drawn - before) .. " drawn") end

draws("the first time", 1, function() get("a", { "book" }) end)
draws("again", 0, function() get("a", { "book" }) end)
draws("another one", 1, function() get("b", { "book" }) end)
versions.book = 1
draws("its cover changed", 1, function() get("a", { "book" }) end)
draws("the cover of another book changed", 0, function() versions.other = 3 get("a", { "book" }) end)
for name, change in pairs({ corners = function() prefs.corners = "much" end, outline = function() prefs.outline = "thick" end,
    shadow = function() prefs.shadow = true end,
    font = function() prefs.font = "serif" end, night = function() night = true end }) do
    change()
    draws(name, 1, function() get("a", { "book" }) end)
    draws(name .. ", again", 0, function() get("a", { "book" }) end)
end
Pictures.clear()
draws("all let go", 1, function() get("a", { "book" }) end)

-- On a grey row the same picture is another one, with that grey around it; and the page is white again afterwards, even
-- when something went wrong.
local function grey() return Pictures.canvas(4, 4).grey end
assert(grey() == 0xFF and Pictures.tone(0xC4) == 0xC4, "white")
Pictures.on(0xD4, function()
    draws("on grey", 1, function() get("a", { "book" }) end)
    assert(grey() == 0xD4 and Pictures.paper() == 0xD4 and Pictures.tone(0xC4) < 0xC4, "grey")
    assert(Pictures.canvas(4, 4, 0x10).grey == 0x10, "its own grey")
end)
draws("on white, again", 0, function() get("a", { "book" }) end)
assert(not pcall(Pictures.on, 0xD4, function() error("no") end) and Pictures.paper() == 0xFF, "white again")

-- Memory: the ones used longest ago go first. (A quarter of 12 MB is 3 MB: three of 1 MB.)
Pictures.clear()
for i = 1, 3 do get("m" .. i, nil, 1024) end
get("m1", nil, 1024)
draws("a fourth", 1, function() get("m4", nil, 1024) end)
draws("the ones used last are there", 0, function() get("m1") get("m3") get("m4") end)
draws("the oldest one is not", 1, function() get("m2", nil, 1024) end)
budget = 0
draws("always room for a page of them", 0, function() get("m2") end)
get("m5", nil, 1024)
draws("with little memory only the last one stays", 0, function() get("m5") end)
draws("even one that takes more than its share", 1, function() get("big", nil, 9000) end)
draws("(it is kept)", 0, function() get("big") end)

-- One that cannot be drawn is not there, and it is said once.
for _ = 1, 3 do assert(Pictures.get("bad", nil, function() error("no") end) == nil, "nothing to draw") end
assert(warned == 1, "said once")
print("ok")
