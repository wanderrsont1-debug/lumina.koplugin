-- lumina/ui/case_art.lua — Lumina
-- The drawings of a group of books in a case (Settings > Covers and groups > Picture of the group); the widget is in case_card.lua.
--
--   box      a box seen from its corner: the cover on its front, with a paper label, and the spines at its side
--   band     the volumes in a pile, held together by a paper band
--   frame    a dark case with the cover framed on it and the heads of the volumes at its mouth
--   spines   the volumes standing in an open case, each with its title and, in a series, its number
--
-- The cover on the first three is the one of the book the reader is at. The name of the group is on all of them, with a
-- bar that has a piece for each book: black when it was read, dark grey when it is being read.
--
--   CaseArt.draw(look, o, w, h)   a Blitbuffer of w x h. o: { name, members, entries }, the members with file and, the first
--                                 SPINES of them, title and volume (nil: no number), the entries with status and percent
--   CaseArt.current(entries)      which of them the reader is at: the one being read, else the first one still to be read, else 1
--   CaseArt.loose(look)           whether it has a shape of its own: its picture has what is behind it showing round it (and is
--                                 ready for the night); else it is a card, for the caller to give it corners and a shadow
--   CaseArt.example()             an `o` with no books, for the drawings of Settings: its members have a `tone` and no file
--
-- They are in grey on every screen, as the spines are.

local ffi           = require("ffi")
local Blitbuffer    = require("ffi/blitbuffer")
local Device        = require("device")
local TextBoxWidget = require("ui/widget/textboxwidget")
local LuminaCovers  = require("lumina.data.covers")
local LuminaPrefs   = require("lumina.data.prefs")
local Names         = require("lumina.data.names")
local LuminaWidgets = require("lumina.ui.widgets")
local Rounded       = require("lumina.ui.rounded")
local Spine         = require("lumina.ui.spine")

local Screen = Device.screen
local BLACK, WHITE = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
local function U(n) return Screen:scaleBySize(n) end
local function grey(v) return Blitbuffer.Color8(max(0, min(255, floor(v + 0.5)))) end

local CaseArt = { SPINES = 7 }      -- (the most of them that are seen in any of the drawings)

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
-- `tex` on a side that goes away: between the columns x0 and x1, from top0/bot0 to top1/bot1.
function Art:side(tex, x0, x1, top0, bot0, top1, bot1, light)
    local data, stride = bytes(tex)
    local tw, th = tex:getWidth(), tex:getHeight()
    local h0, h1 = bot0 - top0, bot1 - top1
    local wide = x1 - x0
    light = light or 1
    -- (one that comes out much narrower than it is takes two columns for each one, or a thin line would be lost)
    local looks = tw > 1.5 * wide and 2 or 1
    for x = max(0, floor(x0)), min(self.w, ceil(x1)) - 1 do
        local t = (x + 0.5 - x0) / wide
        local top, bot = top0 + (top1 - top0) * t, bot0 + (bot1 - bot0) * t
        local ix, jx, fx, ix2, jx2, fx2
        for i = 1, looks do
            local s = (x + (i - 0.5) / looks - x0) / wide
            local u = max(0, min(tw - 1, s * h1 / (h0 + (h1 - h0) * s) * tw - 0.5))
            if i == 1 then ix2, jx2, fx2 = floor(u), min(tw - 1, floor(u) + 1), u % 1 end
            ix, jx, fx = floor(u), min(tw - 1, floor(u) + 1), u % 1
        end
        for y = max(0, floor(top)), min(self.h, ceil(bot)) - 1 do
            local v = max(0, min(th - 1, (y + 0.5 - top) / (bot - top) * th - 0.5))
            local iy = floor(v)
            local fy = v - iy
            local p, q = data + iy * stride, data + min(th - 1, iy + 1) * stride
            local g = (p[ix] * (1 - fx) + p[jx] * fx) * (1 - fy) + (q[ix] * (1 - fx) + q[jx] * fx) * fy
            if looks == 2 then g = (g + (p[ix2] * (1 - fx2) + p[jx2] * fx2) * (1 - fy) + (q[ix2] * (1 - fx2) + q[jx2] * fx2) * fy) / 2 end
            local i, part = y * self.w + x, min(1, y + 1 - top) * min(1, bot - y)
            if part == 1 then self.v[i], self.a[i] = floor(g * light + 0.5), 255 else self:put(x, y, g * light, part) end
        end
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

local function toneOf(m) return m.tone or Spine.tone(m.file) end

-- ── The box ──
local function drawBox(o, w, h)
    local a = art(w, h)
    local named, barred = room(h)
    local shade = U(4)
    local n = min(#o.members, 6)
    local inner = w - shade
    local left = floor(inner * (0.20 + 0.022 * n))
    local fw, fh = inner - left, h
    -- the front: the cover, and at its foot a paper label
    local tex_w, tex_h = floor(fw * 1.12), h
    local front = sheet(tex_w, tex_h, 255)
    local pad, foot, label, label_h = U(6), 0, nil, nil
    if named then
        label, label_h = name(o.name, tex_w - 2 * pad, BLACK, WHITE, { 13, 12, 11, 10 }, 2)
        foot = U(5) + label_h + (barred and U(4) + U(4) or 0) + U(8)
    end
    local pic = cover(o.members[CaseArt.current(o.entries)], tex_w, tex_h - foot)
    front:blitFrom(pic, 0, 0, 0, 0, tex_w, tex_h - foot)
    pic:free()
    if named then
        front:paintRect(0, tex_h - foot, tex_w, max(1, U(1)), grey(0x30))
        put(front, label, 0, tex_h - foot + U(5), tex_w)
        if barred then bar(front, o, pad + U(2), tex_h - U(8) - U(4), tex_w - 2 * (pad + U(2)), U(4)) end
    end
    -- the open side: the spines, inside the walls of the box
    local wall = U(3)
    local side_w = left * 2
    local side = sheet(side_w, h, 0x22)
    local x, step = wall * 2, (side_w - wall * 2) / n
    for i = 1, n do
        local tone = toneOf(o.members[i])
        local sx, sw = floor(x + (i - 1) * step), max(1, floor(step) - U(1))
        local top = wall * 2 + U(2)
        side:paintRect(sx, top, sw, h - top - wall * 2, grey(tone))
        local round = max(1, floor(sw * 0.16))
        side:darkenRect(sx, top, round, h - top - wall * 2, 0.28)
        side:darkenRect(sx + sw - round, top, round, h - top - wall * 2, 0.28)
        local dark = tone < 0x84
        for _i, at in ipairs({ 0.08, 0.91 }) do
            side:paintRect(sx, floor(h * at), sw, max(1, U(1.5)), grey(tone + ((dark and 255 or 0) - tone) * 0.6))
        end
    end
    local up0, up1 = floor(h * 0.055), floor(h * 0.045)
    local dn0, dn1 = floor(h * 0.030), floor(h * 0.024)
    -- its shadow, past the front
    for i = 0, shade - 1 do
        local v = i < shade * 0.45 and 0.62 or 0.27
        for y = up1 + U(3) + i, h - dn1 - 1 - (i < shade * 0.45 and 0 or 1) do a:put(w - shade + i, y, 0, v) end
    end
    a:side(side, 0, left, up0, h - dn0, 0, h, 0.92)
    a:side(front, left, inner, 0, h, up1, h - dn1, 1)
    side:free() front:free()
    local r, ink = max(0.8, U(1) / 2), 0x20
    a:line(r, up0 + r, left, r, r, ink) a:line(r, h - dn0 - r, left, h - r, r, ink) a:line(r, up0 + r, r, h - dn0 - r, r, ink)
    a:line(left, r, inner - r, up1 + r, r, ink) a:line(left, h - r, inner - r, h - dn1 - r, r, ink)
    a:line(inner - r, up1 + r, inner - r, h - dn1 - r, r, ink) a:line(left, r, left, h - r, r, ink)
    return a:done()
end

-- ── The band ──
local function drawBand(o, w, h)
    local a = art(w, h)
    local named, barred = room(h)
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
        local turn = sheet(4, 4, 0xC8)
        a:side(turn, cw - line, cw + deep, by, by + band_h, by - layers * rise, by + band_h - layers * rise, 1)
        turn:free()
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

-- ── The frame ──
local function drawFrame(o, w, h)
    local bb = sheet(w, h, 0x24)
    local named, barred = room(h)
    local line = max(1, U(1))
    -- the heads of the volumes, at its mouth
    local lip = U(8)
    bb:paintRect(0, 0, w, lip, grey(0x10))
    local n = min(#o.members, 12)
    local mouth = w - 2 * U(5)
    for i = 1, n do
        local x0, x1 = U(5) + floor((i - 1) * mouth / n), U(5) + floor(i * mouth / n) - line
        bb:paintRect(x0, U(2.5), x1 - x0, lip - U(2.5), grey(0x70))
        bb:paintRect(x0 + line, U(3.5), max(1, x1 - x0 - 2 * line), lip - U(3.5), grey(0xF0))
    end
    bb:paintRect(0, lip, w, line, grey(0x68))
    -- a thin line round the face of the case
    local e = U(4)
    local fx, fy, fw, fh = e, lip + e, w - 2 * e, h - lip - 2 * e
    bb:paintBorder(fx, fy, fw, fh, line, grey(0x78), U(3))
    local text_h, label, label_h = U(8), nil, nil
    if named then
        label, label_h = name(o.name, w - 2 * U(10), WHITE, grey(0x24), { 14, 13, 12, 11, 10 }, 2)
        text_h = U(7) + label_h + (barred and U(5) + U(3) or 0) + U(9)
    end
    -- the cover, whole, with a white edge
    local top = lip + e + U(8)
    local ph = h - e - text_h - top
    local pw = min(floor(ph / 1.5), w - 2 * U(named and 16 or 9))
    ph = min(ph, floor(pw * 1.5))
    local px, py = floor((w - pw) / 2), top + floor((h - e - text_h - top - ph) / 2)
    bb:paintRect(px - U(2.5), py - U(2.5), pw + 2 * U(2.5), ph + 2 * U(2.5), WHITE)
    bb:paintRect(px - line, py - line, pw + 2 * line, ph + 2 * line, grey(0x24))
    local pic = cover(o.members[CaseArt.current(o.entries)], pw, ph)
    bb:blitFrom(pic, px, py, 0, 0, pw, ph)
    pic:free()
    if named then put(bb, label, 0, h - e - text_h + U(7), w) end
    if barred then
        local bw = min(w - 2 * U(20), max(pw, floor(w * 0.6)))
        bar(bb, o, floor((w - bw) / 2), h - e - U(9) - U(3), bw, U(3.5), true)
    end
    return bb
end

-- ── The spines ──
-- What a title says besides the name of its series and its number.
local function own(title, series, volume)
    local low, head = Names.lower(title), Names.lower(series)
    if low:sub(1, #head) == head and title:sub(#series + 1):find("^%s*[%d,:;#%-%(]") then
        local rest = title:sub(#series + 1):gsub("^[%s,:;%-%.#]+", ""):gsub("^[Vv]ol%a*%.?%s*", ""):gsub("^0*" .. (volume or "x"):gsub("%p", "%%%0") .. "[%s,:;%-%.]*", "")
        if rest:find("%a") then return rest end
    end
    return title
end

local function drawSpines(o, w, h)
    local wall, line = U(5), max(1, U(1))
    local bb = sheet(w, h, 0x26)
    local paper = 0xF6
    local named, barred = room(h)
    local foot, label, label_h = U(8), nil, nil
    if named then
        label, label_h = name(o.name, w - 2 * U(6), BLACK, grey(paper), { 15, 14, 13, 12, 11, 10 }, 2)
        foot = U(5) + (barred and U(4) + U(4) or 0) + label_h + U(6)
    end
    local n, most = #o.members, max(1, min(CaseArt.SPINES, floor((w - 2 * wall) / U(15))))
    local more = n > most and n - (most - 1) or 0
    local count = more > 0 and most - 1 or n
    local gap = max(1, U(1.5))
    local inner = w - 2 * wall
    local slots = more > 0 and most or n
    -- (with few volumes they are not wider than a book is: the case shows its back at both sides)
    local each = min(U(44), floor((inner - (slots - 1) * gap) / slots))
    local x = wall + floor((inner - slots * each - (slots - 1) * gap) / 2)
    bb:paintRect(wall, wall, inner, h - foot - wall, grey(0x0C))
    local top = wall + U(5)
    local tall = h - foot - top
    local places = {}
    for i = 1, count do
        local m = o.members[i]
        local tone = toneOf(m)
        local dark = tone < 0x84
        local ink, back = dark and WHITE or BLACK, grey(tone)
        local c = sheet(tall, each, tone)      -- (lying on its side)
        local num = m.volume and max(min(each, U(12)), min(U(22), each - 2 * U(4))) or 0
        Spine.write(c, own(m.title, o.name, m.volume), U(9), tall - num - U(m.volume and 12 or 7), ink, back)
        c:paintRect(U(4), 0, line, each, grey(tone + ((dark and 255 or 0) - tone) * 0.55))
        local round = max(1, U(3))
        for k = 0, round - 1 do
            c:darkenRect(0, k, tall, 1, 0.22 * (1 - k / round))
            c:darkenRect(0, each - 1 - k, tall, 1, 0.30 * (1 - k / round))
        end
        local pic = c:rotatedCopy(270)
        c:free()
        if m.volume then      -- its number, in a small plate at the foot
            local t = LuminaWidgets.fitText(m.volume, { 13, 12, 11, 10, 9, 8 }, num - U(3), { bold = true, fgcolor = dark and BLACK or WHITE, bgcolor = dark and WHITE or BLACK })
            pic:paintRoundedRect(floor((each - num) / 2), tall - num - U(5), num, num, dark and WHITE or BLACK, U(3))
            local size = t:getSize()
            t:paintTo(pic, floor((each - size.w) / 2), tall - num - U(5) + floor((num - size.h) / 2))
            t:free()
        end
        bb:blitFrom(pic, x, top, 0, 0, each, tall)
        pic:free()
        places[i] = { x = x, w = each }
        x = x + each + gap
    end
    if more > 0 then
        local t = LuminaWidgets.fitText("+" .. more, { 15, 14, 13, 12, 11, 10, 9, 8, 7 }, w - wall - x, { bold = true, fgcolor = WHITE, bgcolor = grey(0x0C) })
        local size = t:getSize()
        t:paintTo(bb, x + floor((w - wall - x - size.w) / 2), top + floor((tall - size.h) / 2))
        t:free()
    end
    bb:paintRect(0, h - foot, w, foot, grey(paper))
    bb:paintRect(0, h - foot, w, line, grey(0x50))
    local y = h - foot + U(5)
    if barred then
        bar(bb, o, wall, y, inner, U(4), false, more == 0 and places or nil)
        y = y + U(4) + U(4)
    end
    if named then put(bb, label, 0, y, w) end
    return bb
end

local DRAW = { box = drawBox, band = drawBand, frame = drawFrame, spines = drawSpines }

function CaseArt.loose(look) return look == "box" or look == "band" end

function CaseArt.draw(look, o, w, h) return (DRAW[look] or drawBox)(o, w, h) end

-- The cover of one of them, as it is with no case (for the drawings of Settings).
function CaseArt.cover(o, w, h, i) return cover(o.members[i], w, h) end

function CaseArt.example()
    local o = { name = "Lumina", members = {}, entries = {} }
    for i, tone in ipairs({ 0x50, 0xD0, 0x80, 0x30, 0xB0 }) do
        o.members[i] = { tone = tone, title = "", volume = tostring(i) }
        o.entries[i] = { status = i == 1 and "finished" or i == 2 and "reading" or nil, percent = 0.5 }
    end
    return o
end

return CaseArt
