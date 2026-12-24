-- lumina/ui/spine.lua — Lumina
-- A book standing on the shelf with its spine to the front (Settings > Appearance > Covers > Spines), and the ones in
-- the box of a series (group_card.lua, case_card.lua). As thick as its pages say, in the grey its cover has along the
-- left edge, with the title and the author's last name written from top to bottom. Books are not all as tall: each
-- one always gets the same height.
--
-- With the "bound" finish (Settings > Appearance > Finish of the spines) it is a hardback: the pages show at the top,
-- in the hollow between its boards, with the striped band that is sewn there; the volume of its series is on a plate
-- under them, between two raised bands; and a book on hold has lost its colours, only paper and grey letters.
--
--   Spine.width(file)                      how wide its spine is (Settings > Appearance > Thickness of the spines)
--   Spine.build{ file, title, author, w, h, state, volume, onhold }
--                                          a w x h widget, the spine standing on its foot. state: see
--                                          cover_progress.lua, shown on a label at the foot
--   Spine.height(title, h)                 how tall the spine is in it
--   Spine.draw(o, w, h)                    the picture alone, for the box: a Blitbuffer of w x h (o.plain: no author
--                                          and one band at each end; o.under: the grey behind its corners; o.foot: how
--                                          much of its foot is out of sight; o.bound: the finish)
--   Spine.volume(n)                        "2" or "1.5", or nil

local Blitbuffer      = require("ffi/blitbuffer")
local Device          = require("device")
local Geom            = require("ui/geometry")
local TextWidget      = require("ui/widget/textwidget")
local Widget          = require("ui/widget/widget")
local LuminaBookInfo  = require("lumina.data.bookinfo")
local LuminaCovers    = require("lumina.data.covers")
local LuminaLibrary   = require("lumina.data.library")
local LuminaPrefs     = require("lumina.data.prefs")
local BookLen         = require("lumina.data.booklen")
local LuminaWidgets   = require("lumina.ui.widgets")
local CoverProgress   = require("lumina.ui.cover_progress")
local Marks           = require("lumina.ui.marks")
local Pictures        = require("lumina.ui.pictures")
local Rounded         = require("lumina.ui.rounded")

local Screen = Device.screen
local BLACK, WHITE = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE
local floor, max, min = math.floor, math.max, math.min
local function U(n) return Screen:scaleBySize(n) end
local function grey(v) return Blitbuffer.Color8(floor(v + 0.5)) end

local Spine = {}

-- ── How thick ──
local PAGES = 260                          -- when nobody knows how many it has
local THICKNESS = { slim = { 23, 38 }, usual = { 38, 56 }, wide = { 50, 74 } }    -- dp: up to 80 pages, and from 656 up

-- The pages of a book: the number put in Metadata, the ones KOReader counted when it was opened, or the ones the cover
-- browser read. Only a book with a sidecar can have the first two: the others cost nothing to ask. For a book that was
-- never opened, the ones its text would fill (see BookLen.guess).
local known = {}       -- [file] = { stamp, pages }
local function pagesOf(file)
    local stamp = LuminaLibrary.sidecarStamp(file)
    local pages
    if stamp then
        local k = known[file]
        if k and k.stamp == stamp then return k.pages end
        pages = require("lumina.data.stable_pages").pagesOf(file)
        if not pages then
            local info = LuminaLibrary.getDocInfoCached(file)
            pages = type(info) == "table" and tonumber(info.pages) or nil
        end
    end
    if not pages then
        local info = LuminaBookInfo.get(file)
        pages = type(info) == "table" and tonumber(info.pages) or nil
    end
    if pages and pages < 1 then pages = nil end
    if stamp and pages then known[file] = { stamp = stamp, pages = pages } end
    return pages or BookLen.guess(file)
end

function Spine.width(file)
    local ok, pages = pcall(pagesOf, file)
    local size = THICKNESS[LuminaPrefs.choice("spine_width")]
    return U(size[1] + (size[2] - size[1]) * max(0, min(1, ((ok and pages or PAGES) - 80) / 576)))
end

function Spine.volume(n)
    n = tonumber(n)
    return n and n >= 0 and n < 1000 and ("%g"):format(floor(n * 10 + 0.5) / 10) or nil
end

local function numberOf(s)
    local n = 7
    for i = 1, #s do n = (n * 31 + s:byte(i)) % 1000003 end
    return n
end

function Spine.height(title, h)
    return floor(h * (0.90 + (numberOf(title) % 6) * 0.02))
end

-- ── What colour ──
-- The grey that is seen the most along the left edge of the cover: usually its background.
local tones = {}       -- [file] = { version, tone }
local function toneOf(file)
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
local SMALL = { { 10, 3 }, { 9, 1 }, { 9, 2 }, { 9, 3 }, { 8, 2 }, { 8, 3 } }    -- only when the title has the spine for itself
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

-- Writes them on `c`, a spine lying on its side: from `from` to `to`, in the middle of its height.
local function write(c, o, from, to, ink, tone)
    local across, title = c:getHeight(), o.title
    local room, m = to - from, {}
    if room < U(20) or across < U(12) then return end
    local who, who_w = nil, 0
    if o.author and not o.plain then
        who = TextWidget:new{ text = o.author:match("(%S+)%s*$") or o.author, face = LuminaWidgets.face(10), fgcolor = ink, bgcolor = tone }
        who_w = who:getSize().w + U(8)
        if who:getSize().h > across - U(4) or who_w > room * 0.5 then
            who:free()
            who, who_w = nil, 0
        end
    end
    local lines, size = titleLines(title, SIZES, room - who_w, across - U(1), m)
    if not lines and who then              -- no room for both: the title alone
        who:free()
        who, who_w = nil, 0
        lines, size = titleLines(title, SIZES, room, across - U(1), m)
    end
    if not lines then lines, size = titleLines(title, SMALL, room, across - U(1), m) end
    if not lines then                      -- cut with "...", unless that would leave only a letter or two
        if room < U(60) then return end
        lines, size = { title }, across < U(18) and 8 or 10
    end
    local made, tall = {}, 0
    for i, line in ipairs(lines) do
        made[i] = TextWidget:new{ text = line, face = LuminaWidgets.titleFace(size), bold = true, fgcolor = ink, bgcolor = tone, max_width = room - who_w }
        tall = made[i]:getSize().h
    end
    local step = floor(tall * LINE)
    local y = floor((across - tall - (#made - 1) * step) / 2)
    for i, t in ipairs(made) do
        t:paintTo(c, from, y + (i - 1) * step)
        t:free()
    end
    if who then
        local s = who:getSize()
        who:paintTo(c, to - s.w, floor((across - s.h) / 2))
        who:free()
    end
end

-- ── The picture ──
local LABEL_DP = 21

local function paintLabel(bb, w, h, state)
    local side, tall, line = U(4), U(LABEL_DP), max(1, U(1))
    local x, y, lw = side, h - U(5) - tall, w - 2 * side
    bb:paintRoundedRect(x, y, lw, tall, BLACK, U(2))
    if not state.done then bb:paintRoundedRect(x + line, y + line, lw - 2 * line, tall - 2 * line, WHITE, U(1)) end
    if Marks.state(bb, x + lw / 2, y + tall / 2, U(9), max(2, U(2)), state, state.done and 255 or 0) then return end
    local t = LuminaWidgets.fitText(CoverProgress.text(state), { 11, 10, 9 }, lw - 2 * line, { bold = true })
    if t:isTruncated() then                -- a slim one: the number alone
        t:free()
        t = LuminaWidgets.fitText((CoverProgress.text(state):gsub("%%", "")), { 11, 10, 9, 8 }, lw - 2 * line, { bold = true })
    end
    local size = t:getSize()
    t:paintTo(bb, floor(x + (lw - size.w) / 2 + 0.5), floor(y + (tall - size.h) / 2 + 0.5))
    t:free()
end

-- ── The hardback ──
local HOLLOW, PLATE, RIDGE = 7, 17, 3      -- dp: the pages at the top, the plate of the volume and a raised band
local PAPER, ASLEEP = 0xF4, 0x74

-- The pages, in the hollow at the top of the spine: a crescent, with its sheets and the striped band along it.
local function paintPages(bb, w)
    local deep, stripe, tall = U(HOLLOW), max(2, U(2)), max(1, U(1.6))
    local function depth(x)
        local t = (x + 0.5) / w * 2 - 1
        return deep * math.sqrt(1 - t * t)
    end
    local function bottom(x) return floor(depth(x) + 0.5) end
    -- the columns that come out alike are painted together: that is many times faster
    local function columns(kind, paint)
        local from, last = 0, kind(0)
        for x = 1, w do
            local k = x < w and kind(x) or nil
            if k ~= last then
                paint(from, x - from)
                from, last = x, k
            end
        end
    end
    columns(bottom, function(x, n) bb:paintRect(x, 0, n, bottom(x), grey(PAPER)) end)
    for sheet = 1, 2 do
        local function at(x)
            local y = floor(depth(x) * sheet / 3 + 0.5)
            return y < bottom(x) and y or -1
        end
        columns(at, function(x, n) if at(x) >= 0 then bb:paintRect(x, at(x), n, 1, grey(0xB4)) end end)
    end
    columns(function(x) return bottom(x) + floor(x / stripe) * 1000 end, function(x, n)
        bb:paintRect(x, bottom(x), n, tall, floor(x / stripe) % 2 == 0 and BLACK or WHITE)
    end)
end

-- A band that stands out of the spine, from side to side: the light comes from above.
local function paintRidge(bb, y, w, tone)
    local tall = U(RIDGE)
    bb:paintRect(0, y, w, tall, grey(tone + (255 - tone) * 0.45))
    bb:paintRect(0, y + floor(tall / 2), w, tall - floor(tall / 2), grey(tone * 0.72))
end

local function paintPlate(bb, y, w, text, ink, tone, asleep)
    local side, tall, line = U(3), U(PLATE), max(1, U(1))
    local pw = w - 2 * side
    bb:paintRoundedRect(side, y, pw, tall, ink, U(2))
    if asleep then bb:paintRoundedRect(side + line, y + line, pw - 2 * line, tall - 2 * line, grey(tone), U(1)) end
    local t = LuminaWidgets.fitText(text, { 13, 12, 11, 10, 9, 8 }, pw - 2 * line,
        { bold = true, fgcolor = asleep and ink or grey(tone), bgcolor = asleep and grey(tone) or ink })
    local size = t:getSize()
    t:paintTo(bb, floor(side + (pw - size.w) / 2 + 0.5), floor(y + (tall - size.h) / 2 + 0.5))
    t:free()
end

function Spine.draw(o, w, h)
    local bound, foot = o.bound, o.foot or 0
    local asleep = bound and o.onhold
    local tone = asleep and PAPER or toneOf(o.file)
    local light = tone < 0x84                  -- letters of the other colour
    local ink, back = asleep and grey(ASLEEP) or light and WHITE or BLACK, grey(tone)
    -- Drawn lying on its left side, and then stood up: it is read from top to bottom.
    local c = Pictures.canvas(h, w, tone)
    local line, band = max(1, U(1.2)), grey(tone + ((light and 255 or 0) - tone) * 0.55)
    local from, to
    local plate, ridge, last = U(HOLLOW) + U(6), nil, nil       -- (of the hardback: where they are, from the top)
    if bound then
        ridge = o.volume and plate + U(PLATE) + U(4) or plate
        from = ridge + U(RIDGE) + U(6)
        if foot > 0 then
            to = h - foot - U(3)
        elseif o.state then
            to = h - U(5) - U(LABEL_DP) - U(6)
        else
            last = h - U(7) - U(RIDGE)
            to = last - U(6)
        end
    elseif o.plain then
        local edge = U(5)
        c:paintRect(edge, 0, line, w, band)
        c:paintRect(h - edge - line, 0, line, w, band)
        from, to = edge + line + U(4), h - max(edge + line, foot) - U(3)
    else
        local edge, next_one = U(6), U(3)
        c:paintRect(edge, 0, line, w, band)
        c:paintRect(edge + next_one, 0, line, w, band)
        from = edge + next_one + line + U(6)
        if o.state then                        -- the label takes the place of the bands of the foot
            to = h - U(5) - U(LABEL_DP) - U(6)
        else
            c:paintRect(h - edge - line, 0, line, w, band)
            c:paintRect(h - edge - next_one - line, 0, line, w, band)
            to = h - from
        end
    end
    write(c, o, from, to, ink, back)
    local round = U(3)                         -- a little darker towards both sides, as something round is
    for i = 0, round - 1 do
        local by = 0.16 * (1 - i / round)
        c:darkenRect(0, i, h, 1, by)
        c:darkenRect(0, w - 1 - i, h, 1, by)
    end
    local bb = c:rotatedCopy(270)
    c:free()
    if bound then
        paintRidge(bb, ridge, w, tone)
        if last then paintRidge(bb, last, w, tone) end
        if o.volume then paintPlate(bb, plate, w, o.volume, ink, tone, asleep) end
        paintPages(bb, w)
    end
    if o.state then paintLabel(bb, w, h, o.state) end
    -- A spine keeps its colours in night mode, as the covers do (the screen inverts it back). What the box draws is
    -- inverted with the box.
    if Screen.night_mode and not o.plain then bb:invertRect(0, 0, w, h) end
    local thin, dark = max(1, U(1)), Blitbuffer.COLOR_DARK_GRAY
    bb:paintRect(0, 0, w, thin, dark)
    bb:paintRect(0, h - thin, w, thin, dark)
    bb:paintRect(0, 0, thin, h, dark)
    bb:paintRect(w - thin, 0, thin, h, dark)
    if Rounded.enabled() then Rounded.finish(bb, 0, 0, w, h, U(3), thin, nil, o.under and grey(o.under) or WHITE) end
    return bb
end

-- ── The widget ──
local Standing = Widget:extend{ w = 0, h = 0, tall = 0, book = nil }

function Standing:getSize() return Geom:new{ w = self.w, h = self.h } end

function Standing:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self.w, h = self.h }
    local o, st = self.book, self.book.state
    local label = st and (st.done and "done" or st.onhold and "hold" or st.next and "next" or CoverProgress.text(st)) or ""
    local key = table.concat({ "spine", self.w, self.tall, label, o.title, o.author or "" }, "|")
    if o.bound then key = key .. "|bound " .. (o.volume or "") .. (o.onhold and " asleep" or "") end
    local pic = Pictures.get(key, { o.file }, function() return Spine.draw(o, self.w, self.tall) end)
    if pic then bb:blitFrom(pic, x, y + self.h - self.tall, 0, 0, self.w, self.tall) end
end

function Spine.build(o)
    o.bound = LuminaPrefs.choice("spine_finish") == "bound"
    return Standing:new{ w = o.w, h = o.h, tall = Spine.height(o.title, o.h), book = o }
end

return Spine
