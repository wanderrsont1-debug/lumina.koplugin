-- lumina/ui/drawn_cover.lua — Lumina
-- The cover of a book that has no picture of its own: one of five simple designs in greys, with its
-- title and its author. The author chooses the design and the book its tone, so the books of an
-- author look alike on the shelf and each book always gets the same one.
--
--   DrawnCover.picture(title, author, w, h)   -> a Blitbuffer of w x h, without outline. It belongs to
--                                                this module: draw it with image_disposable = false.
--
-- Everything is a part of the width and of the height, so a small one is the same drawing. On a small
-- cover (a list) only the title is written, and on a tiny one nothing.

local Blitbuffer    = require("ffi/blitbuffer")
local Device        = require("device")
local TextWidget    = require("ui/widget/textwidget")
local LuminaWidgets = require("lumina.ui.widgets")

local Screen = Device.screen
local BLACK, WHITE = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE
local floor, max, min = math.floor, math.max, math.min
local function grey(v) return Blitbuffer.Color8(v) end

local DrawnCover = {}

-- The ones drawn already, while something still shows them (the memory is given back after that).
local kept = setmetatable({}, { __mode = "v" })

-- ── Shapes ──

local function fill(bb, x, y, w, h, color)
    bb:paintRect(floor(x + 0.5), floor(y + 0.5), max(1, floor(w + 0.5)), max(1, floor(h + 0.5)), color)
end

local function frame(bb, x, y, w, h, line, color)
    line = max(1, floor(line + 0.5))
    w, h = floor(x + w + 0.5) - floor(x + 0.5), floor(y + h + 0.5) - floor(y + 0.5)
    x, y = floor(x + 0.5), floor(y + 0.5)
    fill(bb, x, y, w, line, color)
    fill(bb, x, y + h - line, w, line, color)
    fill(bb, x, y, line, h, color)
    fill(bb, x + w - line, y, line, h, color)
end

-- A circle of radius r around cx, cy; with `line`, only its outline, that wide. Nothing under
-- `bottom` is drawn.
local function circle(bb, cx, cy, r, color, line, bottom)
    local W, H = bb:getWidth(), min(bb:getHeight(), bottom or math.huge)
    local r_in = line and r - max(1, line) or 0
    local function span(x1, x2, y)
        x1, x2 = max(0, floor(x1 + 0.5)), min(W, floor(x2 + 0.5))
        if x2 > x1 then bb:paintRect(x1, y, x2 - x1, 1, color) end
    end
    for y = max(0, floor(cy - r)), min(H - 1, floor(cy + r)) do
        local dy = y + 0.5 - cy
        local out = r * r - dy * dy
        if out > 0 then
            local a = math.sqrt(out)
            local inside = line and r_in * r_in - dy * dy or 0
            if inside > 0 then
                local b = math.sqrt(inside)
                span(cx - a, cx - b, y)
                span(cx + b, cx + a, y)
            else
                span(cx - a, cx + a, y)
            end
        end
    end
end

local function diamond(bb, cx, cy, r, color)
    for i = -floor(r), floor(r) do
        local half = floor(r) - math.abs(i)
        bb:paintRect(floor(cx) - half, floor(cy) + i, 2 * half + 1, 1, color)
    end
end

-- ── Texts ──

-- Pixels of one point of a font size.
local function unit() return max(0.5, Screen:scaleBySize(1000) / 1000) end

-- The words of a text, and each character of the ones written without spaces between words
-- (Chinese, Japanese...): { text, glued to the one before }.
local function words(str)
    local out = {}
    for word in str:gmatch("%S+") do
        local run, first = "", true
        local function add(s)
            if s ~= "" then out[#out + 1] = { s, not first } first = false end
        end
        for ch in word:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
            local lead, second = ch:byte(1, 2)
            if lead > 0xE2 or (lead == 0xE2 and second >= 0xBA) then
                add(run)
                run = ""
                add(ch)
            else
                run = run .. ch
            end
        end
        add(run)
    end
    return out
end

local function widthOf(str, face, bold)
    local t = TextWidget:new{ text = str, face = face, bold = bold }
    local size = t:getSize()
    local w, h = size.w, size.h
    t:free()
    return w, h
end

-- `list` (words) in lines no wider than w: the lines, and whether every word fits.
local function wrap(list, face, w)
    local space = widthOf("n n", face, true) - widthOf("nn", face, true)
    local lines, line, used, fits = {}, nil, 0, true
    for _i, word in ipairs(list) do
        local ww = widthOf(word[1], face, true)
        if ww > w then fits = false end
        local gap = word[2] and 0 or space
        if line and used + gap + ww <= w then
            line, used = line .. (word[2] and "" or " ") .. word[1], used + gap + ww
        else
            if line then lines[#lines + 1] = line end
            line, used = word[1], ww
        end
    end
    lines[#lines + 1] = line
    return lines, fits
end

-- Writes the title in the box x, y, w, h: at `size` points, or smaller until it fits; cut with "..."
-- at the smallest. `align`: "left" or "center"; `at`: where in the height, "top", "middle" or "bottom".
local function writeTitle(bb, title, x, y, w, h, color, align, at)
    local wanted = floor(bb:getWidth() * 0.136 / unit())
    local least = max(6, min(8, wanted))
    local list = words(title)
    if #list == 0 then return end
    local lines, face, line_h
    local first    -- the biggest size that fits
    for size = max(least, wanted), least, -1 do
        local f = LuminaWidgets.titleFace(size)
        local ls, fits = wrap(list, f, w)
        local _w, full = widthOf("Ag", f, true)
        local lh = floor(full * 0.86)
        local good = fits and #ls * lh <= h
        -- (a little smaller is better when it takes a line less: no word is left alone)
        if not first or (good and #ls < #lines) then lines, face, line_h = ls, f, lh end
        if good then first = first or size end
        if first and (#lines == 1 or size <= first * 0.85) then break end
    end
    local most = max(1, floor(h / line_h))
    if #lines > most then
        lines[most] = lines[most] .. "…"
        for i = #lines, most + 1, -1 do lines[i] = nil end
    end
    local all = #lines * line_h
    local top = (at == "middle" and y + (h - all) / 2) or (at == "bottom" and y + h - all) or y
    for i, line in ipairs(lines) do
        local t = TextWidget:new{ text = line, face = face, bold = true, fgcolor = color, max_width = w }
        local tw = t:getSize().w
        t:paintTo(bb, floor(align == "center" and x + (w - tw) / 2 or x), floor(top + (i - 1) * line_h))
        t:free()
    end
end

-- The author, on one line that ends at `bottom`. Left out where it would be too small to read.
local function writeAuthor(bb, author, x, w, bottom, color, align, bg)
    local size = floor(bb:getWidth() * 0.07 / unit())
    if not author or size < 6 then return end
    local t = TextWidget:new{ text = author, face = LuminaWidgets.face(max(8, size)), fgcolor = color, max_width = floor(w) }
    local s = t:getSize()
    local tx, ty = align == "center" and x + (w - s.w) / 2 or x, bottom - s.h
    if bg then
        local pad = bb:getWidth() * 0.03
        fill(bb, tx - pad, ty, s.w + 2 * pad, s.h, bg)
    end
    t:paintTo(bb, floor(tx), floor(ty))
    t:free()
end

-- ── The designs. `tone` is 1 or 2; `o` has title and author, nil when they are not written. ──

local DESIGNS = {
    -- two frames, and a diamond on a line
    function(bb, w, h, tone, o)
        bb:fill(WHITE)
        frame(bb, 0.05 * w, 0.05 * w, 0.9 * w, h - 0.1 * w, 0.012 * w, grey(0x22))
        frame(bb, 0.082 * w, 0.082 * w, 0.836 * w, h - 0.164 * w, 0.005 * w, grey(0x77))
        fill(bb, 0.18 * w, 0.65 * h, 0.64 * w, 0.006 * w, grey(0x77))
        diamond(bb, 0.5 * w, 0.652 * h, 0.064 * w, tone == 1 and grey(0x22) or grey(0x88))
        if o.title then writeTitle(bb, o.title, 0.12 * w, 0.17 * h, 0.76 * w, 0.41 * h, BLACK, "center", "middle") end
        writeAuthor(bb, o.author, 0.12 * w, 0.76 * w, 0.88 * h, BLACK, "center")
    end,
    -- circles one inside the other, and the title on a white band
    function(bb, w, h, tone, o)
        local back = tone == 1 and grey(0x2B) or grey(0x77)
        bb:fill(back)
        for i = 0, 5 do
            circle(bb, 0.5 * w, 0.78 * h, (0.13 + 0.12 * i) * w, tone == 1 and grey(0x80) or grey(0xAD), 0.009 * w)
        end
        fill(bb, 0, 0.17 * h, w, 0.34 * h, WHITE)
        if o.title then writeTitle(bb, o.title, 0.08 * w, 0.18 * h, 0.84 * w, 0.32 * h, BLACK, "center", "middle") end
        writeAuthor(bb, o.author, 0.1 * w, 0.8 * w, 0.955 * h, WHITE, "center", back)
    end,
    -- a sun going down behind the water
    function(bb, w, h, tone, o)
        bb:fill(tone == 1 and grey(0xD9) or grey(0xF0))
        circle(bb, 0.5 * w, 0.44 * h + 0.26 * w, 0.26 * w, tone == 1 and WHITE or grey(0x8A), nil, floor(0.62 * h))
        fill(bb, 0, 0.62 * h, w, 0.38 * h + 1, grey(0x33))
        for i = 0, 3 do
            local side = (0.22 + 0.06 * i) * w
            fill(bb, side, (0.65 + 0.044 * i) * h, w - 2 * side, 0.016 * w, grey(0xCF))
        end
        if o.title then writeTitle(bb, o.title, 0.08 * w, 0.07 * h, 0.84 * w, 0.35 * h, BLACK, "center", "middle") end
        writeAuthor(bb, o.author, 0.08 * w, 0.84 * w, 0.945 * h, WHITE, "center")
    end,
    -- a book with its spine
    function(bb, w, h, tone, o)
        local page = tone == 1 and grey(0xEC) or WHITE
        bb:fill(page)
        fill(bb, 0, 0, 0.17 * w, h, tone == 1 and grey(0x44) or grey(0x77))
        for i = 0, 2 do fill(bb, 0, (0.70 + 0.05 * i) * h, 0.17 * w, 0.014 * w, page) end
        fill(bb, 0.25 * w, 0.58 * h, 0.18 * w, 0.018 * w, BLACK)
        if o.title then writeTitle(bb, o.title, 0.25 * w, 0.10 * h, 0.70 * w, 0.44 * h, BLACK, "left", "top") end
        writeAuthor(bb, o.author, 0.25 * w, 0.70 * w, 0.93 * h, BLACK, "left")
    end,
    -- the first letter, too big for the cover
    function(bb, w, h, tone, o)
        bb:fill(tone == 1 and grey(0x4D) or grey(0x2B))
        local first = o.initial or ""
        if first ~= "" then
            local t = TextWidget:new{ text = first, face = LuminaWidgets.titleFace(max(8, floor(1.18 * w / unit()))),
                bold = true, fgcolor = tone == 1 and grey(0x7D) or grey(0x5C) }
            t:paintTo(bb, floor(1.08 * w - t:getSize().w), floor(-0.21 * h))
            t:free()
        end
        if o.title then writeTitle(bb, o.title, 0.09 * w, 0.40 * h, 0.84 * w, 0.40 * h, WHITE, "left", "bottom") end
        writeAuthor(bb, o.author, 0.09 * w, 0.84 * w, 0.93 * h, WHITE, "left")
    end,
}
DrawnCover.COUNT = #DESIGNS

-- A number for `s` that looks random but is always the same.
local function hash(s)
    local h = 5381
    for i = 1, #s do h = (h * 33 + s:byte(i)) % 4294967291 end
    return floor((h * 48271) % 2147483647 / 65536)
end

-- The first letter or number of a title, in capitals; not a quotation mark or another sign.
local function initialOf(title)
    for ch in title:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        local lead, second = ch:byte(1, 2)
        if not second then
            if ch:match("%w") then return ch:upper() end
        elseif lead == 0xC3 then       -- the accented letters of Western Europe
            if second >= 0xA0 and second ~= 0xB7 and second ~= 0xBF then second = second - 0x20 end
            return string.char(lead, second)
        elseif lead ~= 0xC2 and lead ~= 0xE2 then
            return ch
        end
    end
end

-- Which design and which tone a book gets.
function DrawnCover.choose(title, author)
    local who = (author and author ~= "" and author or title):lower()
    return hash(who) % #DESIGNS + 1, hash(title:lower()) % 2 + 1
end

function DrawnCover.picture(title, author, w, h)
    w, h = max(2, floor(w)), max(2, floor(h))
    local key = table.concat({ title, author or "", w, h, tostring(LuminaWidgets.titleFace(20).orig_font) }, "|")
    local bb = kept[key]
    if bb then return bb end
    bb = Blitbuffer.new(w, h, Blitbuffer.TYPE_BB8)
    local design, tone = DrawnCover.choose(title, author)
    local dp = w / unit()
    DESIGNS[design](bb, w, h, tone, {
        initial = initialOf(title),
        title = dp >= 38 and title or nil, author = dp >= 95 and author or nil,
    })
    kept[key] = bb
    return bb
end

return DrawnCover
