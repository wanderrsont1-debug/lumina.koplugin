-- lumina/ui/spine.lua — Lumina
-- The spine of a book, as it is seen in the box of a group (group_card.lua) and in the case of a series (case_art.lua): in
-- the grey its cover has along the left edge, with the title written from top to bottom.
--
--   Spine.draw(o, w, h)       the picture of it, with a thin band at each end, a Blitbuffer of w x h. o: { file, title, under };
--                             under: the grey behind its corners
--   Spine.tone(file)          that grey (0 to 255)
--   Spine.write(bb, title, from, to, ink, back)
--                             the title on `bb`, a spine lying on its side, from `from` to `to`, in the middle of its height
--   Spine.volume(n)           "2" or "1.5", or nil

local Blitbuffer      = require("ffi/blitbuffer")
local Device          = require("device")
local TextWidget      = require("ui/widget/textwidget")
local LuminaCovers    = require("lumina.data.covers")
local LuminaWidgets   = require("lumina.ui.widgets")
local Pictures        = require("lumina.ui.pictures")
local Rounded         = require("lumina.ui.rounded")

local Screen = Device.screen
local BLACK, WHITE = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE
local floor, max, min = math.floor, math.max, math.min
local function U(n) return Screen:scaleBySize(n) end
local function grey(v) return Blitbuffer.Color8(floor(v + 0.5)) end

local Spine = {}

function Spine.volume(n)
    n = tonumber(n)
    return n and n >= 0 and n < 1000 and ("%g"):format(floor(n * 10 + 0.5) / 10) or nil
end

-- ── What colour ──
-- The grey that is seen the most along the left edge of the cover: usually its background.
local tones = {}       -- [file] = { version, tone }
function Spine.tone(file)
    local version = LuminaCovers.version(file)
    local t = tones[file]
    if t and t.version == version then return t.tone end
    local bb = LuminaCovers.get(file, 60, 90)
    local tone = 0xE4
    if bb then
        local w, h, seen, most = bb:getWidth(), bb:getHeight(), {}, 0
        for j = 0, 39 do
            for i = 0, 5 do
                local v = bb:getPixel(floor(w * (0.02 + i * 0.03)), floor(h * (j + 0.5) / 40)):getColor8().a
                local k = floor(v / 12)
                local s = seen[k] or { n = 0, sum = 0 }
                seen[k] = s
                s.n, s.sum = s.n + 1, s.sum + v
                if s.n > most then most, tone = s.n, s.sum / s.n end
            end
        end
    end
    tone = min(tone, 0xF0)                 -- (a white one would melt into the page)
    tones[file] = { version = version, tone = tone }
    return tone
end

-- ── The words ──
local SIZES = { { 15, 1 }, { 14, 1 }, { 13, 1 }, { 13, 2 }, { 12, 1 }, { 12, 2 }, { 11, 1 }, { 11, 2 }, { 10, 1 }, { 10, 2 } }
local SMALL = { { 10, 3 }, { 9, 1 }, { 9, 2 }, { 9, 3 }, { 8, 2 }, { 8, 3 } }    -- when none of those does
local LINE = 0.8                                   -- from a line to the next, of its height

local function measured(text, face, bold)
    local t = TextWidget:new{ text = text, face = face, bold = bold }
    local size = t:getSize()
    t:free()
    return size.w, size.h
end

-- The lines a title takes in `long` x `across` and the size of its letters, the biggest that fits without cutting a word;
-- nil when none does. The words are measured once, and the other sizes worked out from that.
local function titleLines(title, sizes, long, across, m)
    if not m.words then
        local face = LuminaWidgets.titleFace(15)
        m.words, m.size = {}, face.size
        for word in title:gmatch("%S+") do
            local w, h = measured(word, face, true)
            m.words[#m.words + 1] = { text = word, w = w }
            m.h = h
        end
        m.space = max(1, (measured("n n", face, true)) - (measured("nn", face, true)))
    end
    if #m.words == 0 then return nil end
    for _i, try in ipairs(sizes) do
        local k = LuminaWidgets.titleFace(try[1]).size / m.size
        local room = long / k * 0.97                       -- (letters do not shrink exactly as much as their size)
        local lines, line, used, fits = {}, nil, 0, true
        for _j, word in ipairs(m.words) do
            if word.w > room then fits = false break end
            if line and used + m.space + word.w <= room then
                line, used = line .. " " .. word.text, used + m.space + word.w
            else
                if line then lines[#lines + 1] = line end
                line, used = word.text, word.w
            end
        end
        lines[#lines + 1] = line
        local tall = m.h * k
        if fits and #lines <= try[2] and tall + (#lines - 1) * tall * LINE <= across then return lines, try[1] end
    end
    return nil
end

function Spine.write(c, title, from, to, ink, tone)
    local across = c:getHeight()
    local room, m = to - from, {}
    if room < U(20) or across < U(12) then return end
    local lines, size = titleLines(title, SIZES, room, across - U(1), m)
    if not lines then lines, size = titleLines(title, SMALL, room, across - U(1), m) end
    if not lines then                      -- cut with "...", unless that would leave only a letter or two
        if room < U(60) then return end
        lines, size = { title }, across < U(18) and 8 or 10
    end
    local made, tall = {}, 0
    for i, line in ipairs(lines) do
        made[i] = TextWidget:new{ text = line, face = LuminaWidgets.titleFace(size), bold = true, fgcolor = ink, bgcolor = tone, max_width = room }
        tall = made[i]:getSize().h
    end
    local step = floor(tall * LINE)
    local y = floor((across - tall - (#made - 1) * step) / 2)
    for i, t in ipairs(made) do
        t:paintTo(c, from, y + (i - 1) * step)
        t:free()
    end
end

-- ── The picture ──
function Spine.draw(o, w, h)
    local tone = Spine.tone(o.file)
    local light = tone < 0x84                  -- letters of the other colour
    local ink, back = light and WHITE or BLACK, grey(tone)
    -- Drawn lying on its left side, and then stood up: it is read from top to bottom.
    local c = Pictures.canvas(h, w, tone)
    local line, band = max(1, U(1.2)), grey(tone + ((light and 255 or 0) - tone) * 0.55)
    local edge = U(5)
    c:paintRect(edge, 0, line, w, band)
    c:paintRect(h - edge - line, 0, line, w, band)
    local from, to = edge + line + U(4), h - edge - line - U(3)
    Spine.write(c, o.title, from, to, ink, back)
    local round = U(3)                         -- a little darker towards both sides, as something round is
    for i = 0, round - 1 do
        local by = 0.16 * (1 - i / round)
        c:darkenRect(0, i, h, 1, by)
        c:darkenRect(0, w - 1 - i, h, 1, by)
    end
    local bb = c:rotatedCopy(270)
    c:free()
    local thin, dark = max(1, U(1)), Blitbuffer.COLOR_DARK_GRAY
    bb:paintRect(0, 0, w, thin, dark)
    bb:paintRect(0, h - thin, w, thin, dark)
    bb:paintRect(0, 0, thin, h, dark)
    bb:paintRect(w - thin, 0, thin, h, dark)
    if Rounded.enabled() then Rounded.finish(bb, 0, 0, w, h, U(3), thin, nil, o.under and grey(o.under) or WHITE) end
    return bb
end

return Spine
