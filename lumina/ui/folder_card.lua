-- lumina/ui/folder_card.lua — Lumina
-- The picture of a folder in the Library's grid (Files tab), after the
-- collections of a Kindle:
--
--     two sheets peeking out behind the card
--   ┌──────────────┐
--   │ first book's │   the cover of the folder's first book, as tall as the
--   │ cover        │   card (light grey when there is none)
--   │              │
--   ├──────────────┤
--   │ Name    (b)12│   a white band over its foot: the name (up to two lines)
--   └──────────────┘   and how many books are inside
--
-- On a card too narrow for both side by side, the number goes under the name.
--
-- The card has an outline all round, always (whatever the cover outline
-- setting says), because its white band would melt into the white page
-- otherwise. Its corners, and those of the sheets, follow
-- Settings > Covers and groups > Rounded corners: round with it on, square with it off.
--
-- Only ONE cover is used (a folder can hold many books, and decoding a lot of
-- them for one page would make the Library slow). The bitmap is made when
-- painting and released right after, as mosaic_cover.lua does, so rows thrown
-- away by quick tab changes leave nothing behind.
--
-- In a LIST row (opts.compact) the text beside the picture already has the
-- name and the count, so there is only the cover and its sheets. With no cover,
-- the icon tells what it is.
--
--   FolderCard.build(name, count, file, w, h, opts)
--     name   the folder's (or collection's) name
--     count  how many books it holds
--     file   path of the first book, or nil (grey body)
--     opts   icon    "folder" (default), "book-marked" (collections)...: shown when there is no cover
--            mark    the icon beside the count, in place of the small book (the one of a genre)
--            compact true: no band
--            progress  how much of it was read (GroupProgress.of): a bar along the foot of the band
--            above   true: the card itself is w x h, as tall as the cover of a book beside it, and the
--                    sheets peek out over it (the caller leaves ABOVE_DP of air there); else they
--                    are inside w x h

local Blitbuffer      = require("ffi/blitbuffer")
local Device          = require("device")
local Geom            = require("ui/geometry")
local TextBoxWidget   = require("ui/widget/textboxwidget")
local TextWidget      = require("ui/widget/textwidget")
local Widget          = require("ui/widget/widget")
local GroupProgress   = require("lumina.ui.group_progress")
local LuminaWidgets   = require("lumina.ui.widgets")
local MosaicCover     = require("lumina.ui.mosaic_cover")
local OptionSheet     = require("lumina.ui.option_sheet")
local Rounded         = require("lumina.ui.rounded")

local Screen = Device.screen

local C_BODY = Blitbuffer.Color8(0xDD)   -- the body when there is no cover

local function U(n) return Screen:scaleBySize(n) end

-- The biggest size (13 to 10) at which every word of `name` fits in `width`, so a
-- narrow card never cuts a word in two. The second value is false when not even 10 does. (`light`: it is not bold.)
local function nameSize(name, width, light)
    for size = 13, 10, -1 do
        local fits = true
        for word in name:gmatch("%S+") do
            local t = TextWidget:new{ text = word, face = LuminaWidgets.face(size), bold = not light }
            if t:getSize().w > width - U(2) then fits = false end   -- (a text box needs a little more)
            t:free()
            if not fits then break end
        end
        if fits then return size, true end
    end
    return 10, false
end

local FolderCard = Widget:extend{ w = 0, h = 0, name = "", count = 0, file = nil }

-- The name in `width`: one line or, when it is longer than that, up to `lines` no bigger than `max_size`.
local function nameWidget(name, width, lines, max_size)
    local size = nameSize(name, width)
    local one = TextWidget:new{ text = name, face = LuminaWidgets.face(size), bold = true, max_width = width }
    one:getSize()
    if lines == 1 or not one:isTruncated() then return one end
    one:free()
    local face = LuminaWidgets.face(math.min(size, max_size or 12))
    return TextBoxWidget:new{
        text = name, face = face, bold = true, width = width, line_height = 0.1,
        height = lines * math.ceil(1.1 * face.size) + U(2), height_adjust = true, height_overflow_show_ellipsis = true,
    }
end

function FolderCard:init()
    self.lw = LuminaWidgets.boxLine()         -- the outline, always there
    self.step = (self.compact or self.above) and U(3) or U(4) -- how far each sheet peeks out
    self.stack_h = 2 * self.step              -- room of the two sheets above the card
    self.card_y = self.above and 0 or self.stack_h   -- where the card starts, and how tall it is
    self.card_h = self.h - self.card_y
    self.pad = U(7)
    self.rounded = Rounded.enabled()
    if self.compact then return end

    -- the count: a small book (or the icon of the genre) and the number
    local count = tonumber(self.count) or 0
    self.num = TextWidget:new{
        text = count > 999 and "999+" or tostring(count), face = LuminaWidgets.face(12),
        fgcolor = Blitbuffer.COLOR_BLACK,
    }
    self.icon_size = U(13)
    self.icon = OptionSheet.iconWidget(self.mark or "book-marked", self.icon_size, Blitbuffer.COLOR_BLACK)
    self.count_w = self.icon_size + U(3) + self.num:getSize().w

    local full_w = math.max(U(20), self.w - 2 * self.pad - 2 * self.lw)
    local side_w = full_w - self.count_w - U(6)
    local _size, fits = nameSize(self.name, side_w)
    self.stacked = side_w < U(46) or not fits
    local bar_h = self.progress and U(9) or 0       -- how much of it was read, along the foot
    if self.stacked then
        self.pad = U(4)              -- every bit of width goes to the name
        full_w = math.max(U(20), self.w - 2 * self.pad - 2 * self.lw)
        local count_h = math.max(self.icon_size, self.num:getSize().h)
        local function build(lines)
            self.name_widget = nameWidget(self.name, full_w, lines, 11)
            self.band_h = self.name_widget:getSize().h + count_h + 2 * U(3)
        end
        build(2)
        if self.band_h + bar_h > self.card_h * 0.68 then   -- the cover must stay in sight
            self.name_widget:free()
            build(1)
        end
    else
        self.name_widget = nameWidget(self.name, side_w, 2)
        self.band_h = self.name_widget:getSize().h + 2 * U(5)
    end
    self.band_h = self.band_h + bar_h
    if self.progress then
        self.bar = GroupProgress.bar(self.progress, self.w - 2 * self.pad - 2 * self.lw, U(4))
        self.bar_h = bar_h
    end
end

function FolderCard:getSize()
    return Geom:new{ w = self.w, h = self.h }
end

-- The two sheets behind the card: the farther one narrower. Drawn BEFORE the
-- card's corners are saved, so where the card's corner is cut they show through.
function FolderCard:paintSheets(bb, x, y, cy, rr)
    local w, lw = self.w, self.lw
    local dark, white = LuminaWidgets.outlineColor(), Blitbuffer.COLOR_WHITE
    local sheets = {
        { inset = math.floor(w * 0.10), top = y },
        { inset = math.floor(w * 0.05), top = y + self.step },
    }
    for _i, s in ipairs(sheets) do
        local sx, sw = x + s.inset, w - 2 * s.inset
        local sh = (cy - s.top) + 2 * rr + U(2)      -- tucked behind the card
        if rr > 0 then
            local radius = math.min(rr, math.floor(sw / 2))
            pcall(function() bb:paintRoundedRect(sx, s.top, sw, sh, dark, radius) end)
            pcall(function()
                bb:paintRoundedRect(sx + lw, s.top + lw, sw - 2 * lw, sh - lw, white, math.max(0, radius - lw))
            end)
        else
            bb:paintRect(sx, s.top, sw, sh, dark)
            bb:paintRect(sx + lw, s.top + lw, sw - 2 * lw, sh - lw, white)
        end
    end
end

-- The white band over the foot of the cover: the name at the left, the count at the
-- right (or under the name).
function FolderCard:paintBand(bb, x, y)
    local w, h, left = self.w, self.band_h, x + self.pad + self.lw
    bb:paintRect(x, y, w, h, Blitbuffer.COLOR_WHITE)
    if self.bar then
        h = h - self.bar_h
        self.bar:paintTo(bb, left, y + h)
    end
    bb:paintRect(x, y, w, self.lw, LuminaWidgets.outlineColor())
    local name_h, num_h = self.name_widget:getSize().h, self.num:getSize().h
    local cx, mid                 -- where the count starts, and the middle of its line
    if self.stacked then
        self.name_widget:paintTo(bb, left, y + U(3))
        cx, mid = left, y + U(3) + name_h + math.floor(math.max(self.icon_size, num_h) / 2)
    else
        self.name_widget:paintTo(bb, left, y + math.floor((h - name_h) / 2))
        cx, mid = x + w - self.pad - self.lw - self.count_w, y + math.floor(h / 2)
    end
    self.icon:paintTo(bb, cx, mid - math.floor(self.icon_size / 2))
    self.num:paintTo(bb, cx + self.icon_size + U(3), mid - math.floor(num_h / 2))
end

function FolderCard:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self.w, h = self.h }
    local w, lw = self.w, self.lw
    local dark = LuminaWidgets.outlineColor()
    local rounded = self.rounded

    local cy, ch = y + self.card_y, self.card_h      -- the card itself
    local r = rounded and Rounded.radiusFor(w, ch) or 0

    self:paintSheets(bb, x, cy - self.stack_h, cy, r)
    Rounded.shade(bb, x, cy, w, ch, r)
    local snap = rounded and Rounded.snapCorners(bb, x, cy, w, ch, r) or nil

    local bm = (not self.freed) and (MosaicCover.tileBitmap(self.file, w, ch)
        or MosaicCover.drawnTile(self.file, w, ch, ch - (self.band_h or 0))) or nil
    if bm then
        pcall(function() bb:blitFrom(bm, x, cy, 0, 0, w, ch) end)
        pcall(function() bm:free() end)
    else
        bb:paintRect(x, cy, w, ch, C_BODY)
        if not self.freed then      -- no book, or its cover is not known (yet)
            local s = math.floor(w * 0.36)
            self.big_icon = self.big_icon
                or OptionSheet.iconWidget(self.icon_name or "folder", s, Blitbuffer.COLOR_BLACK)
            self.big_icon:paintTo(bb, x + math.floor((w - s) / 2), cy + math.floor((ch - (self.band_h or 0) - s) / 2))
        end
    end
    if self.band_h and not self.freed then self:paintBand(bb, x, cy + ch - self.band_h) end

    -- the outline's straight sides, between the corners (the corners are cut
    -- and outlined along the arc by Rounded.finish)
    bb:paintRect(x + r, cy, w - 2 * r, lw, dark)                 -- top
    bb:paintRect(x + r, cy + ch - lw, w - 2 * r, lw, dark)       -- bottom
    bb:paintRect(x, cy + r, lw, ch - 2 * r, dark)                -- left
    bb:paintRect(x + w - lw, cy + r, lw, ch - 2 * r, dark)       -- right

    if rounded then
        Rounded.finish(bb, x, cy, w, ch, r, lw, snap)
    end
end

function FolderCard:free()
    self.freed = true   -- a repaint still waiting for a discarded row draws no bitmap
    for _i, key in ipairs({ "name_widget", "num", "icon", "big_icon" }) do
        if self[key] then pcall(function() self[key]:free() end) end
    end
end

local M = { ABOVE_DP = 6, nameSize = nameSize }

function M.build(name, count, file, w, h, opts)
    opts = opts or {}
    return FolderCard:new{
        w = w, h = h, name = name, count = count, file = file,
        icon_name = opts.icon, mark = opts.mark, progress = opts.progress, compact = opts.compact, above = opts.above,
    }
end

return M
