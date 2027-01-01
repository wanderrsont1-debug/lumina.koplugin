-- Run from the plugin folder: luajit tests/cover_title_test.lua
-- The title on the foot of a cover: white on black by day and at night, as tall on every cover of a page, and with no word cut in two.
package.path = "./?.lua;" .. package.path
local scale, screen = 2, nil
screen = { night_mode = false, scaleBySize = function(_, n) return math.ceil(n * scale) end }
package.preload["device"] = function() return { screen = screen } end
package.preload["ffi/blitbuffer"] = function() return { COLOR_BLACK = 0, COLOR_WHITE = 255 } end
package.preload["ui/widget/textwidget"] = function() return { new = function(_, o)
    local _, letters = o.text:gsub("[^\128-\191]", "")
    return { getSize = function() return { w = math.ceil(letters * o.face.size * 0.6) } end, free = function() end }
end } end
local boxes, drawn = {}, nil
-- (a text box that puts whole words on its lines, and cuts a word that is longer than one)
package.preload["ui/widget/textboxwidget"] = function() return { new = function(_, o)
    local most, lines, line = math.floor(o.width / (o.face.size * 0.6)), {}, ""
    for word in o.text:gmatch("[^ ]+") do
        local _, n = (line .. " " .. word):gsub("[^\128-\191]", "")
        if line ~= "" and n - (line == "" and 1 or 0) > most then lines[#lines + 1] = line line = word else line = line == "" and word or line .. " " .. word end
        while select(2, line:gsub("[^\128-\191]", "")) > most do
            o.broken = true
            lines[#lines + 1] = line:sub(1, most) line = line:sub(most + 1)
        end
    end
    lines[#lines + 1] = line
    while o.height and #lines > math.floor(o.height / math.ceil(1.04 * o.face.size)) do lines[#lines] = nil end
    o.vertical_string_list = lines
    o.getTextHeight = function() return #lines * math.ceil(1.04 * o.face.size) end
    o.paintTo = function(self, _bb, x, y) drawn = { text = self.text, lines = lines, x = x, y = y, size = self.face.size / scale, broken = self.broken } end
    o.free = function(self) boxes[self] = nil end
    boxes[o] = true
    return o
end } end
package.preload["lumina.data.names"] = function() return { lower = string.lower } end
package.preload["lumina.ui.widgets"] = function() return { titleFace = function(n) return { size = n * scale } end } end
local canvas
package.preload["lumina.ui.pictures"] = function() return {
    get = function(_key, _files, draw) return draw() end, paper = function() return 255 end,
    canvas = function(w, h, grey)
        canvas = { w = w, h = h, grey = grey, paintRect = function(self, _x, y, _w, lh, color) self.line = { y = y, h = lh, color = color } end,
            invertRect = function(self) self.inverted = true end }
        return canvas
    end,
} end
local CoverTitle = require("lumina.ui.cover_title")

local function strip(title, w, h)
    drawn, canvas = nil, nil
    local pic = CoverTitle.picture(title, w, h)
    assert(next(boxes) == nil, "what is made only to measure is freed")
    return pic
end

-- Black and white, whatever the time of the day is.
for _i, night in ipairs({ false, true }) do
    screen.night_mode = night
    local pic = strip("Dune", 262, 393)
    assert(pic.grey == 0 and pic.line.color == 255 and pic.line.y == 0 and (pic.inverted == true) == night, "black at night too")
end
screen.night_mode = false
assert(drawn.text == "Dune" and drawn.size == 13 and #drawn.lines == 1)

-- The same height for all, and everything inside it.
local TITLES = { "1984", "O Hobbit", "Sapiens: Uma breve história da humanidade", "O Estranho Caso do Cachorro Morto", "Extraordinariamente Inconstitucional",
    "As Crônicas de Nárnia: O Leão, a Feiticeira e o Guarda-Roupa, Vol. 2", "Mulheres que Correm com os Lobos: mitos e histórias do arquétipo da mulher selvagem" }
for _i, dpi in ipairs({ 1, 2, 3 }) do
    scale = dpi
    for w = 60 * dpi, 220 * dpi, 7 do
        local h = math.floor(w * 1.5)
        local tall = CoverTitle.height(w, h)
        assert(tall > 0 and tall <= h * 0.34, "it does not take the cover: " .. tall .. " of " .. h)
        for _j, title in ipairs(TITLES) do
            local pic = strip(title, w, h)
            assert(pic.h == tall and pic.w == w, "all of them as tall")
            assert(drawn.y >= pic.line.h and drawn.y + #drawn.lines * math.ceil(1.04 * drawn.size * scale) <= tall, title .. " is inside it, " .. w .. " wide")
            if w >= 120 * dpi then assert(not drawn.broken, "no word is cut in two: " .. table.concat(drawn.lines, "|")) end
        end
    end
end

-- A long one: two lines, the number of the volume at its end, and no small word alone before the "…".
scale = 2
strip(TITLES[6], 262, 393)
assert(#drawn.lines == 2 and drawn.text:find("^As Crônicas de") and drawn.text:find("\u{2026} Vol.\u{00A0}2$"), drawn.text)
strip(TITLES[7], 262, 393)
assert(drawn.text:sub(-3) == "\u{2026}" and #drawn.lines == 2, drawn.text)
for _i, title in ipairs(TITLES) do
    strip(title, 262, 393)
    local last = drawn.text:match("(%S+)\u{2026}")
    assert(not last or #last > 2, "a small word before the cut: " .. drawn.text)
end

-- Nothing to say, or no room for it.
assert(strip(nil, 262, 393) == nil and strip("  ", 262, 393) == nil)
assert(CoverTitle.height(60, 90) == 0 and strip("Dune", 60, 90) == nil, "a cover too small to read it")
print("ok")
