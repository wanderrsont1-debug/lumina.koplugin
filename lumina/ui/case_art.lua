-- lumina/ui/case_art.lua — Lumina
-- The drawing "Paper band" of a group of books (Settings > Covers and groups > Picture of the group): the volumes in a pile, held
-- together by a paper band. The widget is in case_card.lua.
--
-- The cover is the one of the book the reader is at. Where there is room, as in the large cards of Home, the band has the name of
-- the group, with a bar that has a piece for each book: black when it was read, dark grey when it is being read. In a grid there
-- is no paper: the foot of the card is what holds the pile together (group_foot.lua).
--
--   CaseArt.draw(o, w, h)         a Blitbuffer of w x h, with what is behind it showing round it, ready for the night. o: { name,
--                                 members, entries }, the members with file, the entries with status and percent; no name: a
--                                 band with nothing on it
--   CaseArt.current(entries)      which of them the reader is at: the one being read, else the first one still to be read, else 1
--   CaseArt.tone(file)            the grey that is seen the most along the left edge of a cover (0 to 255): what is painted
--                                 where only the edge of that book is seen
--   CaseArt.example()             an `o` with no books, for the drawings of Settings: its members have a `tone` and no file
--
-- It is in grey on every screen.

local ffi           = require("ffi")
local Blitbuffer    = require("ffi/blitbuffer")
local Device        = require("device")
local TextBoxWidget = require("ui/widget/textboxwidget")
local LuminaCovers  = require("lumina.data.covers")
local LuminaPrefs   = require("lumina.data.prefs")
local LuminaWidgets = require("lumina.ui.widgets")
local Rounded       = require("lumina.ui.rounded")

local Screen = Device.screen
local BLACK, WHITE = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
local function U(n) return Screen:scaleBySize(n) end
local function grey(v) return Blitbuffer.Color8(max(0, min(255, floor(v + 0.5)))) end

local CaseArt = {}

-- dp: a case that is not as tall as this, as in a list, has no room for its name, or for its bar
local NAMED, WITH_BAR = 80, 110

-- ── Pictures of one grey ──
local function sheet(w, h, v)
    local bb = Blitbuffer.new(max(1, w), max(1, h), Blitbuffer.TYPE_BB8)
    bb:fill(grey(v or 255))
    return bb
end
local function bytes(bb) return ffi.cast("uint8_t *", bb.data), tonumber(bb.stride) end

-- The cover of a book, filling w x h: what is left over is cut on both sides.
local function cover(m, w, h)
    if m.tone then      -- (of the example)
        local out = sheet(w, h, m.tone)
        out:paintCircle(floor(w / 2), floor(h * 0.45), floor(w * 0.26), grey(0xE8))
        out:paintRect(floor(w * 0.2), floor(h * 0.10), floor(w * 0.6), floor(h * 0.05), grey(0xE8))
        return out
    end
    local src = LuminaCovers.get(m.file, w, h)
    local out = sheet(w, h, 0xE4)
    if not src then
        local pic = LuminaWidgets.makeCover(m.file, w, h, { fill = true })
        pic:paintTo(out, 0, 0)
        if pic.free then pic:free() end
        return out
    end
    local bw, bh = src:getWidth(), src:getHeight()
    local k = max(w / bw, h / bh)
    -- (a little of it may be pulled, as in the grid, instead of cut)
    local sw, sh = floor(bw * k + 0.5), floor(bh * k + 0.5)
    if sw > w and sw <= w * 1.12 then sw = w end
    if sh > h and sh <= h * 1.12 then sh = h end
    local big = require("ui/renderimage"):scaleBlitBuffer(src, sw, sh, false)
    out:blitFrom(big, 0, 0, floor((sw - w) / 2), floor((sh - h) / 3), w, h)
    if big ~= src then big:free() end
    return out
end

function CaseArt.current(entries)
    local unread
    for i, e in ipairs(entries) do
        if e.status == "reading" then return i end
        if e.status ~= "finished" and not unread then unread = i end
    end
    return unread or 1
end

-- ── A picture with nothing around it: grey and how much of it covers what is behind ──
local Art = {}
Art.__index = Art
local function art(w, h)
    return setmetatable({ w = w, h = h, v = ffi.new("uint8_t[?]", w * h), a = ffi.new("uint8_t[?]", w * h) }, Art)
end
function Art:put(x, y, v, a)      -- a: 0 to 1
    if x < 0 or y < 0 or x >= self.w or y >= self.h or a <= 0 then return end
    local i = y * self.w + x
    local under = self.a[i] / 255
    local all = a + under * (1 - a)
    self.v[i] = floor((v * a + self.v[i] * under * (1 - a)) / all + 0.5)
    self.a[i] = floor(all * 255 + 0.5)
end
-- A piece of one grey that goes away: between the columns x0 and x1, from top0/bot0 to top1/bot1.
function Art:side(v, x0, x1, top0, bot0, top1, bot1)
    for x = max(0, floor(x0)), min(self.w, ceil(x1)) - 1 do
        local t = (x + 0.5 - x0) / (x1 - x0)
        local top, bot = top0 + (top1 - top0) * t, bot0 + (bot1 - bot0) * t
        for y = max(0, floor(top)), min(self.h, ceil(bot)) - 1 do self:put(x, y, v, min(1, y + 1 - top) * min(1, bot - y)) end
    end
end
function Art:line(x0, y0, x1, y1, r, v)
    local dx, dy = x1 - x0, y1 - y0
    local long = dx * dx + dy * dy
    for y = floor(min(y0, y1) - r - 1), ceil(max(y0, y1) + r + 1) do
        for x = floor(min(x0, x1) - r - 1), ceil(max(x0, x1) + r + 1) do
            local px, py = x + 0.5 - x0, y + 0.5 - y0
            local k = max(0, min(1, (px * dx + py * dy) / long))
            px, py = px - k * dx, py - k * dy
            self:put(x, y, v, min(1, r + 0.5 - math.sqrt(px * px + py * py)))
        end
    end
end
-- A box with round corners, of one grey or with a picture in it. `a`: how much of it covers what is behind (nil: all).
-- `from`: with nothing to the left of that column, but at its foot (for a shadow, that the box over it hides).
function Art:card(tex, x, y, w, h, r, v, a, from)
    local data, stride
    if tex then data, stride = bytes(tex) end
    local function some(j, dy, i0, i1)
        for i = i0, i1 do
            local dx = max(r - (i + 0.5), (i + 0.5) - (w - r), 0)
            local part = (dx > 0 and dy > 0) and max(0, min(1, r + 0.5 - math.sqrt(dx * dx + dy * dy))) or 1
            self:put(x + i, y + j, data and data[j * stride + i] or v, part * (a or 1))
        end
    end
    for j = max(0, -y), min(h, self.h - y) - 1 do
        local dy = max(r - (j + 0.5), (j + 0.5) - (h - r), 0)
        if a then
            some(j, dy, from and j < h - r and from or 0, w - 1)
        else      -- (all that is not a corner goes in one piece)
            local e = dy > 0 and ceil(r) or 0
            local i0, i1 = max(e, -x), min(w - e, self.w - x)
            some(j, dy, 0, e - 1)
            if i1 > i0 then
                local at = (y + j) * self.w + x + i0
                if data then ffi.copy(self.v + at, data + j * stride + i0, i1 - i0) else ffi.fill(self.v + at, i1 - i0, v) end
                ffi.fill(self.a + at, i1 - i0, 255)
            end
            some(j, dy, w - e, w - 1)
        end
    end
end
function Art:done()
    local bb = Blitbuffer.new(self.w, self.h, Blitbuffer.TYPE_BB8A)
    local data, stride = bytes(bb)
    for y = 0, self.h - 1 do
        for x = 0, self.w - 1 do
            local i = y * self.w + x
            local v, a = self.v[i], self.a[i]
            if Screen.night_mode then v = 255 - v end
            local p = data + y * stride + 2 * x
            p[0], p[1] = v, a
        end
    end
    return bb
end

-- ── Words and the bar ──
local function put(bb, widget, x, y, w)
    local size = widget:getSize()
    widget:paintTo(bb, w and x + floor((w - size.w) / 2) or x, y)
    widget:free()
    return size.h
end

local function name(text, w, ink, paper, sizes, lines)
    local one = LuminaWidgets.fitText(text, sizes, w, { title = true, bold = true, fgcolor = ink, bgcolor = paper })
    if not (one:isTruncated() and text:find("%s")) then return one, one:getSize().h end
    one:free()
    for size = sizes[1], 8, -1 do
        local face = LuminaWidgets.titleFace(size)
        local box = TextBoxWidget:new{
            text = text, face = face, bold = true, width = w, alignment = "center", line_height = 0, fgcolor = ink, bgcolor = paper,
            height = size == 8 and lines * ceil(1.12 * face.size) + U(1) or nil, height_adjust = true, height_overflow_show_ellipsis = true,
        }
        local whole = true      -- (a word cut in two is worse than smaller letters)
        for word in text:gmatch("%S+") do
            local t = LuminaWidgets.fitText(word, { size }, w, { title = true, bold = true })
            whole = whole and not t:isTruncated()
            t:free()
        end
        if size == 8 or whole and #box.vertical_string_list <= lines then return box, box:getSize().h end
        box:free()
    end
end

local function parts(o)
    local out = {}
    for i, e in ipairs(o.entries) do
        out[i] = e.status == "finished" and 1 or (e.status == "reading" or e.status == "onhold") and max(0.02, tonumber(e.percent) or 0) or 0
    end
    return out
end

local function bar(bb, o, x, y, w, h, dark, places)
    local on, half, off = dark and 255 or 0, dark and 0xA8 or 0x70, dark and 0x58 or 0xC4
    local p, r = parts(o), floor(h / 2)
    local n, gap = #p, max(2, U(2))
    if places then
        for i, at in ipairs(places) do
            local v = p[i] >= 1 and on or p[i] > 0 and half or off
            bb:paintRoundedRect(at.x, y, at.w, h, grey(v), min(r, floor(at.w / 2)))
        end
        return
    end
    if (w - (n - 1) * gap) / n < 1.6 * h then
        local sum = 0
        for _i, v in ipairs(p) do sum = sum + v end
        bb:paintRoundedRect(x, y, w, h, grey(off), r)
        if sum > 0 then bb:paintRoundedRect(x, y, max(h, floor(w * sum / n)), h, grey(on), r) end
        return
    end
    for i, v in ipairs(p) do
        local a = x + floor((i - 1) * (w + gap) / n)
        bb:paintRoundedRect(a, y, x + floor(i * (w + gap) / n) - gap - a, h, grey(v >= 1 and on or v > 0 and half or off), r)
    end
end

-- Whether there is room for the name, and for the bar (which can be turned off in Settings > Covers and groups).
local function room(h) return h >= U(NAMED), h >= U(WITH_BAR) and LuminaPrefs.get("group_show") ~= false end

local tones = {}       -- [file] = { version, tone }
function CaseArt.tone(file)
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

local function toneOf(m) return m.tone or CaseArt.tone(m.file) end

-- ── The band ──
function CaseArt.draw(o, w, h)
    local a = art(w, h)
    local named, barred = room(h)
    if not o.name then named, barred = false, false end
    local n = #o.members
    local at = CaseArt.current(o.entries)
    local layers = min(n - 1, 4)
    local shade, step, rise = U(3), U(5), U(5)
    local cw, ch = w - shade - layers * step, h - layers * rise
    local r = Rounded.enabled() and min(U(7), Rounded.radiusFor(cw, ch)) or 0
    local line = max(1, U(1))
    local order = {}
    for k = 1, layers do order[k] = o.members[(at - 1 + k) % n + 1] end
    for k = layers, 0, -1 do
        local x, y = k * step, (layers - k) * rise
        local m = k == 0 and o.members[at] or order[k]
        a:card(nil, x + shade, y + shade, cw, ch - shade, r, 0, k == layers and 0.45 or 0.5, max(0, floor(cw - r) - shade))
        a:card(nil, x, y, cw, ch, r, 0x1C)
        if k > 0 then      -- (only a thin edge of it is seen: its colour is enough, and a piece of a letter would be dirt)
            a:card(nil, x + line, y + line, cw - 2 * line, ch - 2 * line, max(0, r - line), toneOf(m))
        else
            local pic = cover(m, cw - 2 * line, ch - 2 * line)
            a:card(pic, x + line, y + line, cw - 2 * line, ch - 2 * line, max(0, r - line))
            pic:free()
        end
    end
    -- the paper round all of them
    local pad, band_h, label, label_h = U(7), U(14), nil, nil
    if named then
        label, label_h = name(o.name, cw - 2 * pad, BLACK, WHITE, { 15, 14, 13, 12, 11, 10 }, 2)
        band_h = U(7) + label_h + (barred and U(5) + U(4) or 0) + U(8)
    end
    local band = sheet(cw + line, band_h, 255)
    if named then put(band, label, 0, U(7), cw) end
    if barred then bar(band, o, pad + U(3), band_h - U(8) - U(4), cw - 2 * (pad + U(3)), U(4)) end
    local by = h - floor(ch * 0.10) - band_h
    -- (where it goes on over the edges of the volumes behind, up and to the right)
    local deep = layers * step
    if deep > 0 then
        a:side(0xC8, cw - line, cw + deep, by, by + band_h, by - layers * rise, by + band_h - layers * rise)
        a:line(cw, by, cw + deep, by - layers * rise, line / 2, 0x40)
        a:line(cw, by + band_h, cw + deep, by + band_h - layers * rise, line / 2, 0x40)
        a:line(cw + deep, by - layers * rise, cw + deep, by + band_h - layers * rise, line / 2, 0x40)
    end
    a:card(nil, 0, by + band_h, cw, U(2), 0, 0, 0.4)
    a:card(band, 0, by, cw + line, band_h, 0)
    a:card(nil, 0, by, cw + line, line, 0, 0x30) a:card(nil, 0, by + band_h - line, cw + line, line, 0, 0x30)
    a:card(nil, 0, by, line, band_h, 0, 0x30) a:card(nil, cw, by, line, band_h, 0, 0x30)
    if named then a:card(nil, 0, by + U(3), cw, line, 0, 0xA0) a:card(nil, 0, by + band_h - U(3) - line, cw, line, 0, 0xA0) end
    band:free()
    return a:done()
end

-- The cover of one of them, with no band (for the drawings of Settings).
function CaseArt.cover(o, w, h, i) return cover(o.members[i], w, h) end

function CaseArt.example()
    local o = { members = {}, entries = {} }
    for i, tone in ipairs({ 0x50, 0xD0, 0x80, 0x30, 0xB0 }) do
        o.members[i] = { tone = tone }
        o.entries[i] = { status = i == 1 and "finished" or i == 2 and "reading" or nil, percent = 0.5 }
    end
    return o
end

return CaseArt
