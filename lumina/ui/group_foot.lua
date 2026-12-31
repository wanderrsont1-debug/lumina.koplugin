-- lumina/ui/group_foot.lua — Lumina
-- The picture of a group of books (an author, a series, a genre, a collection, a folder) in a grid, with its name in it: its
-- covers over a black foot, which is as tall on all the cards of a page.
--
--   ┌──────────┐
--   │  covers  │   the ones of the picture that was chosen (mosaic_cover.lua), or the icon of what it is when it has no book
--   ├──────────┤
--   │ Name     │   up to two lines, in the letters of the titles; before it, the icon of a genre
--   │ 1 of 3 ▬▬│   how many books, or how many were read with their bar (group_progress.lua)
--   └──────────┘
--
-- That is the foot "black". The others (see FEET; Settings > Grid view > Foot of the groups, group_foot in data/prefs.lua) have
-- the same things in other places. Where one of them does not fit, on a very small card, its text is as in "black".
--
--   GroupFoot.build(o)   a widget of o.w x o.h. o.name; o.count and o.progress (see GroupProgress.words); o.files, the books in
--                        order; o.look, "mosaic", "four" or anything else for the first cover only; o.mark, the icon that goes
--                        with the name; o.icon, the one of a group with no books; o.foot, one of FEET (by default, the
--                        chosen one); o.sheets, with two sheets of paper that peek out over it (folder_card.lua); o.behind,
--                        the books whose edges are seen behind it, up and to the right. Its `pin_inset` is for the pin
--                        (pin_mark.lua)
--   GroupFoot.thumb(foot, w, h)   an example of that foot, for the page of Settings
--   GroupFoot.empty(bb, icon, x, y, w, h, r)   what is in the place of the covers of a group with no books
--
-- The name gets smaller before it is cut, and the icon goes when a word would be cut in two for it. On a very small card only one
-- line of the name fits, and on a smaller one the count goes.
-- The foot is kept (ui/pictures.lua): fitting the name is the slow part. The covers are not: a book may get its title later.

local Blitbuffer    = require("ffi/blitbuffer")
local Device        = require("device")
local Geom          = require("ui/geometry")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TextWidget    = require("ui/widget/textwidget")
local Widget        = require("ui/widget/widget")
local LuminaPrefs   = require("lumina.data.prefs")
local CaseArt       = require("lumina.ui.case_art")
local FolderCard    = require("lumina.ui.folder_card")
local GroupProgress = require("lumina.ui.group_progress")
local LuminaWidgets = require("lumina.ui.widgets")
local MosaicCover   = require("lumina.ui.mosaic_cover")
local OptionSheet   = require("lumina.ui.option_sheet")
local Pictures      = require("lumina.ui.pictures")
local Rounded       = require("lumina.ui.rounded")

local Screen = Device.screen
local BLACK, WHITE = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
local function U(n) return Screen:scaleBySize(n) end
local function grey(v) return Blitbuffer.Color8(v) end

-- part, least: how tall it is, of the card, and at least (dp). It is never over a fifth more than that, nor over half of the card
-- (or `half`).
local FEET = {
    black    = { part = 0.36,  least = 65 },
    seam     = { part = 0.36,  least = 66, seam = true },                        -- the progress is the line between covers and foot
    seal     = { part = 0.27,  least = 49, seal = true },                        -- how many books, on a white seal over that line
    centered = { part = 0.38,  least = 69, centered = true },                    -- all of it in the middle, the bar last
    lined    = { part = 0.42,  least = 78, centered = true, lined = true, half = 0.58 },      -- the same, in a thin line
    framed   = { part = 0.35,  least = 63, inset = 5 },                          -- a black card, and the covers set into it
    graphite = { part = 0.36,  least = 65, paper = 0x3C, track = 0x78 },         -- dark grey, and no white line
}
local TALLER, HALF = 1.2, 0.5
local LINE, PAD, OVER, UNDER = 2, 9, 6, 7    -- dp: the white line over it, its sides, over the name, under the count
local LARGEST, ONE_LINE, SMALLEST = 15, 13, 10     -- sizes of the name; ONE_LINE: down to it to keep the name on one line
local ICON, ICON_GAP, NAME_LEAST = 14, 6, 30 -- dp; with less than NAME_LEAST for the name beside it, no icon
local BAR, BAR_GAP, BAR_LEAST, BAR_GOOD = 5, 8, 24, 50      -- dp; under BAR_GOOD the count is told in fewer words
local LOW_BAR, LOW_GAP = 4, 3                -- dp: a bar with a line of its own, and what is over it
local SEAM, SEAM_LEAST, SEAM_LONG = 5, 6, 40 -- dp: how tall, the shortest piece, and from where a piece shows how far a book is
local SEAL, SEAL_UP, SEAL_SIDE, RING = 18, 11, 7, 2      -- dp: how tall, how much of it is over the covers, its sides, round it
local FRAME, FRAME_LINE = 4, 0xA0            -- the thin line: dp from the borders, and its grey
local STEP, MOST_BEHIND, PILE = 4, 3, 0.1    -- dp from a book of the pile to the one behind it, how many are seen there, and the
                                             -- most they take of the width

local GroupFoot = {}

local function footHeight(v, h) return min(max(floor(h * v.part), U(v.least)), U(ceil(v.least * TALLER)), floor(h * (v.half or HALF))) end

local function textWidth(text, face)
    local t = TextWidget:new{ text = text, face = face, bold = true }
    local w = t:getSize().w
    t:free()
    return w
end

-- How tall a line of the name is.
local function lineHeight(face) return ceil(1.04 * face.size) end

-- Whether no word of the name would be cut in two in w, with the smallest letters.
local function wholeWords(name, w)
    local face = LuminaWidgets.titleFace(SMALLEST)
    for word in name:gmatch("%S+") do
        if textWidth(word, face) > w - U(2) then return false end
    end
    return true
end

-- The name, no wider than w nor taller than `tall`, and the size of its letters.
local function nameBox(name, w, tall, paper, align)
    local from, lines = LARGEST, 2
    for size = LARGEST, ONE_LINE, -1 do
        if textWidth(name, LuminaWidgets.titleFace(size)) <= w - U(2) then      -- (a text box needs a little more)
            from, lines = size, 1
            break
        end
    end
    for size = from, SMALLEST, -1 do
        local face = LuminaWidgets.titleFace(size)
        local least, whole = size == SMALLEST, true
        for word in name:gmatch("%S+") do whole = whole and textWidth(word, face) <= w - U(2) end
        if whole or least then
            local one = lineHeight(face)
            local box = TextBoxWidget:new{
                text = name, face = face, bold = true, width = w, line_height = 0.02, fgcolor = WHITE, bgcolor = paper, alignment = align,
                height = least and max(1, min(lines, floor(tall / one))) * one + U(1) or nil,
                height_adjust = true, height_overflow_show_ellipsis = true,
            }
            -- (how tall its lines are: the box is a little taller, for the tails of the last one)
            local h = box:getTextHeight()
            if least or h <= tall and h <= lines * box:getLineHeight() then return box, face.size end
            box:free()
        end
    end
end

-- How many books, in w: in fewer words when they do not fit, or when the bar `beside` them would be short.
local function countText(o, w, paper, beside, ink)
    local function make(short)
        return TextWidget:new{ text = GroupProgress.words(o.progress, o.count, short), face = LuminaWidgets.face(11), bold = ink and true or nil,
            fgcolor = ink or grey(0xCC), bgcolor = paper, max_width = w }
    end
    local t = make()
    if not o.progress then return t end
    local room = w - t:getSize().w
    if not t:isTruncated() and (not beside or o.count == 1 or room >= U(BAR_GAP + BAR_GOOD)) then return t end
    t:free()
    return make(true)
end

-- The line between the covers and the foot, in pieces: one for each book, as in the bar of group_progress.lua.
local function drawSeam(bb, o, w)
    local h, y = U(SEAM) - U(1), U(1)
    local parts = o.progress and o.progress.parts
    if not parts then
        -- (nothing was read: all of them grey. With the progress turned off, or no book, it is only a line)
        if type(o.count) ~= "number" or LuminaPrefs.get("group_show") == false then return bb:paintRect(0, 0, w, max(2, U(LINE)), WHITE) end
        parts = {}
        for i = 1, o.count do parts[i] = 0 end
    end
    local n, gap, track = max(1, #parts), max(2, U(2)), grey(0x68)
    if (w - (n - 1) * gap) / n < U(SEAM_LEAST) then
        local sum = 0
        for _i, part in ipairs(parts) do sum = sum + part end
        bb:paintRect(0, y, w, h, track)
        return bb:paintRect(0, y, floor(w * sum / n), h, WHITE)
    end
    for i, part in ipairs(parts) do
        local x = floor((i - 1) * (w + gap) / n)
        local pw = floor(i * (w + gap) / n) - gap - x
        local reading, long = part > 0 and part < 1, pw >= U(SEAM_LONG)
        bb:paintRect(x, y, pw, h, part >= 1 and WHITE or reading and not long and grey(0xB0) or track)
        if reading and long then bb:paintRect(x, y, max(h, floor(pw * part)), h, WHITE) end
    end
end

-- Where the text goes in a foot h tall: its sides, its top and its bottom.
local function room(v, w, h)
    local line = v.seam and U(SEAM) + U(1) or (v.inset or v.paper) and 0 or max(2, U(LINE))
    local top, bottom = line + U(v.inset and OVER - 1 or OVER), h - U(UNDER)
    if v.seal then top = floor(line / 2) - U(SEAL_UP) + U(SEAL) + U(RING) + U(3) end
    if v.lined then top, bottom = top + U(3), bottom - U(5) end
    return min(U(v.lined and PAD + 1 or PAD), floor(w * 0.1)), top, bottom, line
end

-- The foot for a card: v, if its name fits in it (on two lines, with the count or the bar under it). On a very small card, without
-- its thin line, and then as "black".
local function fitting(v, w, h)
    local line = lineHeight(LuminaWidgets.titleFace(SMALLEST))
    if not (v.centered or v.seal) then
        local _pad, top = room(v, w, h)
        return v.seam and top + line > h - U(2) and FEET.black or v      -- (its line is thicker, and the name was cut)
    end
    local count_h = 0
    if v.centered then
        local t = TextWidget:new{ text = "0", face = LuminaWidgets.face(11) }
        count_h = t:getSize().h
        t:free()
    end
    for _i, try in ipairs({ v, v.lined and FEET.centered or nil }) do
        local _pad, top, bottom = room(try, w, h)
        local low = try.centered and U(LOW_BAR + LOW_GAP) or 0
        if w >= U(60) and bottom - low - count_h - top >= 2 * line then return try end
    end
    return FEET.black
end

-- (white on the foot: drawn black on white, and then inverted)
local function drawMark(bb, mark, x, y, paper)
    local side = U(ICON)
    bb:paintRect(x, y, side, side, grey(0xFF - paper))
    local icon = OptionSheet.iconWidget(mark, side, BLACK)
    icon:paintTo(bb, x, y)
    icon:free()
    bb:invertRect(x, y, side, side)
end

local function drawFoot(o, w, h, v)
    local ground = v.paper or 0
    local paper, bb = grey(ground), Pictures.canvas(w, h, ground)
    local pad, top, bottom, line = room(v, w, h)
    local iw, many = w - 2 * pad, o.progress and o.count ~= 1
    if v.seam then drawSeam(bb, o, w) elseif line > 0 then bb:paintRect(0, 0, w, line, WHITE) end
    if v.lined then
        local d = U(FRAME)
        bb:paintBorder(d, line + d, w - 2 * d, h - line - 2 * d, max(1, U(1)), grey(FRAME_LINE), max(0, (o.r or 0) - d))
    end
    local low = v.centered and U(LOW_BAR) + U(LOW_GAP) or 0      -- (a bar under the text)

    local count = not v.seal and countText(o, iw, paper, not v.centered and not v.seam) or nil
    local cs = count and count:getSize()
    local tall = bottom - low - top - (cs and cs.h + (v.centered and 0 or U(2)) or 0)
    if count and tall < lineHeight(LuminaWidgets.titleFace(SMALLEST)) then      -- (no room for it)
        count:free()
        count, tall = nil, bottom - low - top
    end
    local mark = iw - U(ICON) - U(ICON_GAP) >= U(NAME_LEAST) and top + U(ICON) + U(2) <= h and o.mark or nil
    local before = mark and U(ICON) + U(ICON_GAP) or 0
    if mark and not wholeWords(o.name, iw - before) and wholeWords(o.name, iw) then mark, before = nil, 0 end
    local name, size = nameBox(o.name, iw - before, tall, paper, v.centered and "center" or "left")
    local y, mark_x = top, pad
    if not count and not v.seal then      -- (a very small card: in the middle, if there is not even room for what is over it)
        y = min(top, line + max(0, floor((h - line - name:getTextHeight()) / 2)))
    elseif v.centered then
        y = top + max(0, floor((tall - name:getTextHeight()) / 2))
        local widest = 0      -- (the icon is beside the letters, and not at the side of the card)
        for _i, l in ipairs(name.vertical_string_list or {}) do widest = max(widest, l.width or 0) end
        if widest > 0 then mark_x = pad + max(0, floor((iw - before - widest) / 2)) end
    end
    name:paintTo(bb, pad + before, y)
    name:free()
    -- (after the name, whose box is as wide as all its place)
    if mark then drawMark(bb, mark, mark_x, max(0, y + floor((1.15 * size - U(ICON)) / 2)), ground) end
    if count then
        local cy, left = bottom - low - cs.h, cs.w + U(BAR_GAP)
        count:paintTo(bb, v.centered and floor((w - cs.w) / 2) or pad, cy)
        if many and not v.centered and not v.seam and iw - left >= U(BAR_LEAST) then
            GroupProgress.bar(o.progress, iw - left, U(BAR), v.track or true):paintTo(bb, pad + left, cy + floor((cs.h - U(BAR)) / 2) + U(1))
        end
        count:free()
    end
    if many and low > 0 then
        local side = floor(iw * 0.1)
        GroupProgress.bar(o.progress, iw - 2 * side, U(LOW_BAR), true):paintTo(bb, pad + side, bottom - U(LOW_BAR))
    end
    return bb
end

-- The seal, over the covers and the foot, which starts at y. (Only its text is kept: there are covers behind its corners.)
local function paintSeal(bb, o, x, y, w)
    local pad = room(o.v, w, o.foot_h)
    local text = Pictures.get(o.key .. "|seal", nil, function()
        local t = countText(o, w - 2 * pad - 2 * U(SEAL_SIDE), WHITE, false, BLACK)
        local size = t:getSize()
        local pic = Pictures.canvas(size.w, size.h, 0xFF)
        t:paintTo(pic, 0, 0)
        t:free()
        return pic
    end)
    if not text then return end
    local tw, th, ring = text:getWidth(), text:getHeight(), max(2, U(RING))
    local sw, sh = tw + 2 * U(SEAL_SIDE), U(SEAL)
    local sx, sy = x + pad - U(2), y + floor(max(2, U(LINE)) / 2) - U(SEAL_UP)
    bb:paintRoundedRect(sx - ring, sy - ring, sw + 2 * ring, sh + 2 * ring, BLACK, floor(sh / 2) + ring)
    bb:paintRoundedRect(sx, sy, sw, sh, WHITE, floor(sh / 2))
    local cut = max(0, ceil((th - sh) / 2))      -- (the box of the letters may be taller than the seal)
    bb:blitFrom(text, sx + U(SEAL_SIDE), sy + max(0, floor((sh - th) / 2)), 0, cut, tw, th - 2 * cut)
end

function GroupFoot.empty(bb, icon, x, y, w, h, r)
    bb:paintRoundedRect(x, y, w, h, grey(0xDD), r)
    local side = floor(min(w * 0.36, h * 0.6))
    local widget = OptionSheet.iconWidget(icon or "folder", side, BLACK)
    widget:paintTo(bb, x + floor((w - side) / 2), y + floor((h - side) / 2))
    widget:free()
end

local Card = Widget:extend{ w = 0, h = 0, name = "", count = 0, progress = nil, files = nil, look = "plain", mark = nil, icon = nil, foot = nil,
    sheets = nil, behind = nil }

function Card:init()
    local v = FEET[self.foot] or FEET.black
    self.foot_h = footHeight(v, self.h)
    -- (the card itself: with books behind it, a little less than its place)
    self.out = min(#(self.behind or {}), MOST_BEHIND, floor(self.w * PILE / U(STEP))) * U(STEP)
    self.card_w, self.card_h = self.w - self.out, self.h - self.out
    self.v = fitting(v, self.card_w, self.foot_h)
    self.pin_inset = v.inset and self.w >= U(60) and v.inset + 4 or nil      -- (on a very small one it would be over the name)
    self.r = Rounded.enabled() and Rounded.radiusFor(self.card_w, self.card_h) or 0
    local p = self.progress
    local key = { "foot", self.foot or "", self.card_w, self.foot_h, self.name, GroupProgress.words(p, self.count), self.mark or "" }
    if v.seam then key[#key + 1] = tostring(LuminaPrefs.get("group_show")) end
    for _i, part in ipairs(p and p.parts or {}) do key[#key + 1] = floor(part * 50) end
    self.key = table.concat(key, "|")
end

function Card:getSize() return Geom:new{ w = self.w, h = self.h } end

function Card:paintCovers(bb, x, y, w, h)
    if self.files[1] then return MosaicCover.paint(bb, self.look, self.files, x, y, w, h) end
    GroupFoot.empty(bb, self.icon, x, y, w, h, 0)
end

-- The covers set into the card: round corners, in its black.
local function paintInset(self, bb, x, y, w, h, inset)
    bb:paintRect(x, y, w, h, BLACK)
    x, y, w, h = x + inset, y + inset, w - 2 * inset, h - inset
    self:paintCovers(bb, x, y, w, h)
    local r = min(max(0, self.r - floor(inset / 2)), floor(h / 2))
    for row = 0, r - 1 do
        local d = r - row - 0.5
        local cut = ceil(r - math.sqrt(r * r - d * d))
        for _i, at in ipairs({ y + row, y + h - 1 - row }) do
            bb:paintRect(x, at, cut, 1, BLACK)
            bb:paintRect(x + w - cut, at, cut, 1, BLACK)
        end
    end
end

-- The books behind the card, the last one first: of each, the edge with the grey of its cover, and the foot, which goes round all
-- of them.
function Card:paintBehind(bb, x, y, line)
    local w, h, r, step = self.card_w, self.card_h, self.r, U(STEP)
    local dark = LuminaWidgets.outlineColor()
    for i = self.out / step, 1, -1 do
        local left, top = x + i * step, y + self.out - i * step
        local tone = CaseArt.tone(self.behind[i])
        Rounded.shade(bb, left, top, w, h, r)
        local snap = r > 0 and Rounded.snapCorners(bb, left, top, w, h, r) or nil
        bb:paintRect(left, top, w, h, grey(Screen.night_mode and 0xFF - tone or tone))
        bb:paintRect(left, top + h - self.foot_h, w, self.foot_h, grey(self.v.paper or 0))
        bb:paintBorder(left, top, w, h, max(line, 1), dark)
        if r > 0 then Rounded.finish(bb, left, top, w, h, r, max(line, 1), snap) end
    end
end

function Card:paintTo(bb, x, y)
    local w, h, v = self.card_w, self.card_h, self.v
    self.dimen = Geom:new{ x = x, y = y, w = self.w, h = self.h }
    if self.freed then return end          -- a repaint still waiting for a page that was thrown away
    local r, line = self.r, LuminaWidgets.outlineWidth(nil, w)
    local covers_h = h - self.foot_h
    if self.sheets then FolderCard.paintSheets(bb, x, y, w, r) end
    if self.out > 0 then self:paintBehind(bb, x, y, line) end
    y = y + self.out
    Rounded.shade(bb, x, y, w, h, r)
    local snap = r > 0 and Rounded.snapCorners(bb, x, y, w, h, r) or nil
    if v.inset then paintInset(self, bb, x, y, w, covers_h, U(v.inset)) else self:paintCovers(bb, x, y, w, covers_h) end
    local foot = Pictures.get(self.key, nil, function() return drawFoot(self, w, self.foot_h, v) end)
    if foot then
        bb:blitFrom(foot, x, y + covers_h, 0, 0, w, self.foot_h)
    else
        bb:paintRect(x, y + covers_h, w, self.foot_h, BLACK)
    end
    if v.seal then paintSeal(bb, self, x, y + covers_h, w) end
    if line > 0 then bb:paintBorder(x, y, w, h, line, LuminaWidgets.outlineColor()) end
    if r > 0 then Rounded.finish(bb, x, y, w, h, r, line, snap) end
end

function Card:free() self.freed = true end

function GroupFoot.build(o)
    o.foot = o.foot or LuminaPrefs.choice("group_foot")
    return Card:new(o)
end

-- ── The drawings of Settings ──
local TIMES = 3        -- (drawn that much larger, as it is in a grid, and then made small)
local Thumb = Widget:extend{ w = 0, h = 0, foot = nil }

function Thumb:getSize() return Geom:new{ w = self.w, h = self.h } end

function Thumb:paintTo(bb, x, y)
    local w = min(self.w, floor(self.h / 1.5))
    local pic = Pictures.get("foot thumb|" .. self.foot .. "|" .. w .. "x" .. self.h, nil, function()
        local shade = U(6)
        local large = Pictures.canvas(w * TIMES, self.h * TIMES)
        local card = GroupFoot.build{ name = "Lumina", count = 3, progress = { read = 1, total = 3, parts = { 1, 0.5, 0 } }, files = {},
            w = w * TIMES - shade, h = self.h * TIMES - shade, foot = self.foot }
        function card:paintCovers(to, cx, cy, cw, ch)
            to:blitFrom(require("lumina.ui.case_card").example("mosaic", cw, ch), cx, cy, 0, 0, cw, ch)
        end
        card:paintTo(large, 0, 0)
        return require("ui/renderimage"):scaleBlitBuffer(large, w, self.h, true)
    end)
    if pic then bb:blitFrom(pic, x + floor((self.w - w) / 2), y, 0, 0, w, self.h) end
end

function GroupFoot.thumb(foot, w, h) return Thumb:new{ foot = foot, w = w, h = h } end

return GroupFoot
