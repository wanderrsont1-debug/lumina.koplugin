-- lumina/ui/case_card.lua — Lumina
-- The case of a series (see data/series_case.lua): its volumes stand in it, side by side, with their spines in sight,
-- and a paper band goes round its foot. On the band, under a notch for the finger, are the name of the series and its
-- trail: a small numbered disc for each volume, black when it was read, with a ring that closes as it is being read
-- and only an outline when it is still to be read. With too many volumes for it, "3 of 14".
--
--   CaseCard.build(case, w, h)     a w x h widget. case: { name, members }, the members with file, title and volume
--   CaseCard.trail(members, w, grey)
--                                  only the trail, from the left of a room of `w`, over that grey. members: { status,
--                                  percent, label }

local Blitbuffer    = require("ffi/blitbuffer")
local Device        = require("device")
local Geom          = require("ui/geometry")
local TextBoxWidget = require("ui/widget/textboxwidget")
local Widget        = require("ui/widget/widget")
local _             = require("lumina.i18n")
local LuminaPrefs   = require("lumina.data.prefs")
local MyBooksData   = require("lumina.data.mybooks")
local LuminaWidgets = require("lumina.ui.widgets")
local Marks         = require("lumina.ui.marks")
local Pictures      = require("lumina.ui.pictures")
local Rounded       = require("lumina.ui.rounded")
local Spine         = require("lumina.ui.spine")

local Screen = Device.screen
local BLACK, WHITE = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
local function U(n) return Screen:scaleBySize(n) end
local function grey(v) return Blitbuffer.Color8(v) end

local CaseCard = {}

local WALL, INSIDE = 5, 0x3C             -- dp, and how dark it is in there
local LEAST, MOST = 15, 12               -- dp: the thinnest a spine gets in it; and how many there may be
local REST = 24                          -- dp: the place of the "+3"
local DISC, NOTCH = 16, 8                -- dp: across, and the radius

-- ── How wide ──
-- The widths of the spines in a room of `room`, and how many volumes are left out: those are told by a last place ("+3").
local function share(widths, room)
    local line, n = max(1, U(1)), min(#widths, MOST)
    local more = #widths - n
    while true do
        local left = room - (n - 1) * line - (more > 0 and U(REST) + line or 0)
        if n == 1 or n * U(LEAST) <= left then
            local sum, out = 0, {}
            for i = 1, n do sum = sum + widths[i] end
            local k = left / sum
            for i = 1, n do out[i] = max(1, floor(widths[i] * k)) end
            return out, more
        end
        n, more = n - 1, more + 1
    end
end

local function widthsOf(files)
    local widths = {}
    for i, file in ipairs(files) do widths[i] = Spine.width(file) end
    return widths
end

-- ── The trail ──
local function paintDisc(bb, x, y, d, e, label, paper)
    local r, line = d / 2, max(1, U(1))
    local cx, cy = x + r, y + r
    local done = e.status == "finished"
    if done then
        Marks.disc(bb, cx, cy, r, 0)
    else
        Marks.disc(bb, cx, cy, r, 0x88, r - line)
        local part = (e.status == "reading" or e.status == "onhold") and tonumber(e.percent) or 0
        if part > 0 then Marks.arc(bb, cx, cy, r, r - max(2, U(2.4)), min(1, part), 0) end
    end
    local t = LuminaWidgets.fitText(label, { 10, 9, 8, 7, 6 }, d - 2 * U(2.6),
        { bold = true, fgcolor = done and WHITE or BLACK, bgcolor = done and BLACK or paper })
    local size = t:getSize()
    if not t:isTruncated() then t:paintTo(bb, floor(cx - size.w / 2 + 0.5), floor(cy - size.h / 2 + 0.5)) end
    t:free()
end

-- `left`: from the left of the whole width, and not in the middle of the case.
local function paintTrail(bb, y, w, entries, labels, paper, left)
    local n, room, d, gap = #entries, w - (left and 0 or 2 * U(WALL)), U(DISC), U(4)
    if n * d + (n - 1) * gap > room then d, gap = U(DISC - 2), U(2) end
    if n * d + (n - 1) * gap <= room then
        local x = left and 0 or floor((w - n * d - (n - 1) * gap) / 2)
        for i, e in ipairs(entries) do paintDisc(bb, x + (i - 1) * (d + gap), y + floor((U(DISC) - d) / 2), d, e, labels[i], paper) end
        return
    end
    local read = 0
    for _i, e in ipairs(entries) do if e.status == "finished" then read = read + 1 end end
    local t = LuminaWidgets.fitText(string.format(_("%d of %d"), read, n), { 12, 11, 10 }, room, { bgcolor = paper })
    local size = t:getSize()
    t:paintTo(bb, left and 0 or floor((w - size.w) / 2), y + floor((U(DISC) - size.h) / 2))
    t:free()
end

-- ── The name ──
-- On one line, or on two when it would be too small there; cut with "..." only when it does not fit in those either.
local function nameWidget(text, w, paper)
    local one = LuminaWidgets.fitText(text, { 14, 13, 12, 11 }, w, { title = true, bold = true, bgcolor = paper })
    if not (one:isTruncated() and text:find("%s")) then return one end
    one:free()
    for size = 11, 9, -1 do
        local face = LuminaWidgets.titleFace(size)
        local two = TextBoxWidget:new{
            text = text, face = face, bold = true, width = w, alignment = "center", line_height = 0, bgcolor = paper,
            height = size == 9 and 2 * ceil(1.12 * face.size) + U(1) or nil, height_adjust = true, height_overflow_show_ellipsis = true,
        }
        if size == 9 or #two.vertical_string_list <= 2 then return two end
        two:free()
    end
end

-- ── The case ──
local function draw(o, w, h)
    local wall, line = U(WALL), max(1, U(1))
    local night, paper = Screen.night_mode, grey(0xF4)
    local bb = Pictures.canvas(w, h, 0xC4)
    bb:paintRect(wall, wall, w - 2 * wall, h - 2 * wall, grey(INSIDE))
    local n = #o.members
    -- what is on the band, as much of it as there is height for
    local name = h >= U(80) and nameWidget(o.name, w - 2 * U(4), paper) or nil
    local trail = LuminaPrefs.get("group_show") ~= false and h >= U(110)
    local name_h = name and name:getSize().h or 0
    local notch = min(U(NOTCH), floor(w / 6))
    local band = notch + U(1) + name_h + (trail and U(DISC) + U(2) or 0) + U(5)
    local top = h - band
    -- the volumes
    local tall = h - wall - U(4) - wall
    local widths, more = share(widthsOf(o.files), w - 2 * wall)
    local x = wall
    for i, sw in ipairs(widths) do
        local m = o.members[i]
        local sh = Spine.height(m.title, tall)
        local pic = Spine.draw({ file = m.file, title = m.title, under = INSIDE, foot = band - wall }, sw, sh)
        bb:blitFrom(pic, x, h - wall - sh, 0, 0, sw, sh)
        pic:free()
        x = x + sw + line
    end
    if more > 0 then
        local room = w - wall - x
        local t = LuminaWidgets.fitText("+" .. more, { 13, 12, 11, 10, 9, 8 }, room, { bold = true, fgcolor = WHITE, bgcolor = grey(INSIDE) })
        local size = t:getSize()
        t:paintTo(bb, x + floor((room - size.w) / 2), wall + floor((top - wall - size.h) / 2))
        t:free()
    end
    -- the band, with the notch: what is seen through it is put back
    local cx = floor(w / 2)
    local seen = Pictures.canvas(2 * notch, notch)
    seen:blitFrom(bb, 0, 0, cx - notch, top, 2 * notch, notch)
    bb:paintRect(0, top, w, band, paper)
    bb:paintRect(0, top, w, line, grey(0x66))
    for y = 0, notch - 1 do
        local half = floor(math.sqrt(notch * notch - y * y) + 0.5)
        bb:paintRect(cx - half - line, top + y, 2 * (half + line), 1, grey(0x66))
        bb:blitFrom(seen, cx - half, top + y, notch - half, y, 2 * half, 1)
    end
    bb:paintRect(cx - floor(notch / 3), top + notch, 2 * floor(notch / 3), line, grey(0x66))
    seen:free()
    local y = top + notch + U(1)
    if name then
        name:paintTo(bb, floor((w - name:getSize().w) / 2), y)
        name:free()
    end
    if trail then
        local labels = {}
        for i, m in ipairs(o.members) do labels[i] = m.volume or tostring(i) end
        paintTrail(bb, y + name_h + U(1), w, o.entries, labels, paper)
    end
    LuminaWidgets.boxOutline(bb, w, h)
    if night then bb:invertRect(0, 0, w, h) end       -- (it keeps its colours, as the covers do)
    return bb
end

-- ── The widget ──
local Card = Widget:extend{ w = 0, h = 0, case = nil }

function Card:init()
    local files, entries = {}, {}
    for i, m in ipairs(self.case.members) do files[i], entries[i] = m.file, { file = m.file } end
    MyBooksData.resolve(entries)
    self.files = files
    self.o = {
        name = self.case.name, members = self.case.members, files = files, entries = entries,
    }
    local key = { "case", self.w, self.h, self.o.name, tostring(LuminaPrefs.get("group_show")) }
    for i, m in ipairs(self.case.members) do
        local e = entries[i]
        key[#key + 1] = table.concat({ m.title, m.volume or "", Spine.width(m.file), e.status or "",
            floor((tonumber(e.percent) or 0) * 50) }, ",")
    end
    self.key = table.concat(key, "|")
end

function Card:getSize() return Geom:new{ w = self.w, h = self.h } end

function Card:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self.w, h = self.h }
    local shown = {}
    for i = 1, min(#self.files, MOST) do shown[i] = self.files[i] end
    local pic = Pictures.get(self.key, shown, function() return draw(self.o, self.w, self.h) end)
    if pic then Rounded.card(bb, pic, x, y, self.w, self.h, Rounded.enabled() and Rounded.boxRadius() or 0, LuminaWidgets.boxLine()) end
end

function CaseCard.build(case, w, h) return Card:new{ case = case, w = w, h = h } end

-- ── The trail alone ──
local Trail = Widget:extend{ w = 0, members = nil, grey = 0xFF }

function Trail:getSize() return Geom:new{ w = self.w, h = U(DISC) } end

function Trail:paintTo(bb, x, y)
    local key, labels = { "trail", self.w, self.grey }, {}
    for i, e in ipairs(self.members) do
        labels[i] = e.label or tostring(i)
        key[#key + 1] = labels[i] .. "," .. e.status .. "," .. floor((tonumber(e.percent) or 0) * 50)
    end
    local pic = Pictures.get(table.concat(key, "|"), nil, function()
        local own = Pictures.canvas(self.w, U(DISC), self.grey)
        paintTrail(own, 0, self.w, self.members, labels, grey(self.grey), true)
        return own
    end)
    if pic then bb:blitFrom(pic, x, y, 0, 0, self.w, U(DISC)) end
end

function CaseCard.trail(members, w, on) return Trail:new{ members = members, w = floor(w), grey = on } end

return CaseCard
