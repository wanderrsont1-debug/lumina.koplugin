-- Run from the plugin folder: luajit tests/pick_row_test.lua
-- The choices inside a row of Settings: where a finger finds each one, and when they go under the name.
package.path = "./?.lua;" .. package.path
local Class = {}
function Class:extend(o) o = o or {} o.__index = o return setmetatable(o, { __index = self }) end
function Class:new(o) return setmetatable(o or {}, { __index = self }) end
for _i, name in ipairs({ "ui/widget/horizontalgroup", "ui/widget/horizontalspan", "ui/widget/container/leftcontainer", "ui/widget/overlapgroup",
    "ui/widget/verticalgroup", "ui/widget/widget" }) do package.preload[name] = function() return Class:extend{} end end
package.preload["ui/widget/textwidget"] = function() return { new = function(_, o)
    o.getSize = function() return { w = math.ceil(#o.text * o.face * 0.6), h = o.face } end
    o.free, o.paintTo = function() end, function(self, bb) bb.texts[#bb.texts + 1] = self end
    return o
end } end
package.preload["ui/geometry"] = function() return { new = function(_, o) return o end } end
package.preload["ffi/blitbuffer"] = function() return { COLOR_BLACK = "black", COLOR_WHITE = "white", COLOR_DARK_GRAY = "dark", COLOR_GRAY = "grey" } end
package.preload["device"] = function() return { screen = { scaleBySize = function(_, n) return math.ceil(n * 2) end } } end
package.preload["lumina.ui.widgets"] = function() return {
    face = function(n) return n * 2 end, secondaryFace = function(n) return n * 2 end, subtitleColor = function() return "grey" end,
    fixed = function(w, h, row) return { w = w, h = h, row = row } end,
} end
local PickRow = require("lumina.ui.pick_row")

local now = "line"
local item = { text = "Week", options = { { "bars", "Bars" }, { "line", "Line" }, { "days", "Every day" } }, get = function() return now end }
local function check(it, w, n)
    local h = PickRow.height(it, w, 112)
    local widget, zones = PickRow.build(it, w, h)
    assert(widget.w == w and widget.h == h and #zones == n, #zones .. " choices")
    local x = 0
    for _i, z in ipairs(zones) do
        assert(z.x >= x and z.x + z.w <= w and z.y >= 0 and z.y + z.h <= h, z.option[1] .. " is out of its row, " .. w .. " wide")
        assert(z.h >= 80 and z.w >= 52, "a finger")
        x = z.x + z.w
    end
    return h, zones, widget.row
end
local h, zones = check(item, 1100, 3)
assert(h == 112 and zones[3].x + zones[3].w == 1100 and zones[1].h == 112, "beside the name, up to the edge of the row")
h, zones = check(item, 560, 3)
assert(h == 184 and zones[1].x == 88 and zones[1].y > 80, "under it, from where the name starts")
h = check({ text = "Progress of the books in the lists", options = item.options, get = item.get }, 1100, 3)
assert(h == 184, "a long name needs the room too")

-- What is drawn: the chosen one in black, or every one that is on.
local function paint(it, w)
    local bb = { texts = {}, black = 0, borders = 0 }
    function bb:paintRoundedRect(_x, _y, _w, _h, color) if color == "black" then self.black = self.black + 1 end end
    function bb:paintBorder() self.borders = self.borders + 1 end
    local _h, _z, row = check(it, w, it.disabled and 0 or it.free or #it.options)
    for _i, part in ipairs(row) do if part.item then part:paintTo(bb, 0, 0) end end
    return bb
end
local bb = paint(item, 1100)
assert(bb.black == 1 and bb.borders == 1 and bb.texts[2].text == "Line" and bb.texts[2].bold and bb.texts[2].fgcolor == "white" and not bb.texts[1].bold)
local on = { percent = true, pages = false, volume = true }
local several = { text = "Show", several = true, options = { { "percent", "%" }, { "pages", "Pages" }, { "volume", "Volume" } }, get = function(id) return on[id] end }
bb = paint(several, 1100)
assert(bb.black == 2 and bb.borders == 1, "each one is a switch")
several.options[1].off, several.free = true, 2
bb = paint(several, 1100)
assert(bb.black == 1 and bb.texts[1].bgcolor == "dark", "one that has nothing to do is grey, and cannot be tapped")
item.disabled, item.why = true, "Only with the black button"
bb = paint(item, 1100)
assert(bb.black == 0, "and so is a whole row")

-- What a tap on a choice draws again, in Settings: only its row, and the page when the row got taller (a line under its name that comes or
-- goes moves everything below it, and what was there stayed on the screen up to 1.1.39).
do
    local source = assert(io.open("lumina/ui/settings.lua")):read("*a")
    local code = assert(source:match("\n(function LuminaSettings:activate%(.-\nend)\n"))
    local asked
    local LuminaSettings = {}
    assert(loadstring("local LuminaSettings, UIManager = ...\n" .. code))(LuminaSettings, { setDirty = function(_, _w, _mode, where) asked = where end })
    local chosen, grows = "tags", false
    local page = { dimen = "page", layout = "1 1 56 56", build = function(self) if grows then self.layout = "1 1 92 56" end return {} end,
        refresh = function() asked = "refresh" end }
    local row = { kind = "pick", get = function() return chosen end, set = function(id) chosen = id end }
    local function tap(zone) asked = nil LuminaSettings.activate(page, row, zone, "row") return asked end
    assert(tap("tags") == nil, "the one that is chosen: nothing to do")
    assert(tap("words") == "row" and chosen == "words", "only the row")
    grows = true
    assert(tap("on_cover") == "page", "a taller row moves the others")
    row.also = true
    assert(tap("tags") == "refresh")
end
print("ok")
