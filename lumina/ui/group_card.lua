-- lumina/ui/group_card.lua — Lumina
-- The picture of a series, an author, a collection, a genre or a folder, on Home and in the Library, the way it was
-- chosen in Settings > Lists and groups > Picture of the group:
--
--   sheets   the cover of the first book, two sheets behind it and a white band (folder_card.lua)
--   mosaic, pile, four   its first covers together (mosaic_cover.lua)
--   fan      its first three covers, open as a fan
--   plain    the cover of its first book
--   box      a box with the spines of its books; with one book only, its cover
--
-- All but the first have under them how many books the group has and its name. How much of it was read is told inside a
-- picture, never under it: only the first has a place for it.
--
--   GroupCard.build(name, count, files, w, h, opts)   a w x h widget. files: its first books, in order (MOST of them
--                                                     are enough). opts: the ones of FolderCard.build; with
--                                                     compact (a row of a list, or a cell that has its own text)
--                                                     there is only the picture, and with fill too the covers
--                                                     are as wide as it is; mosaic: see LuminaPrefs.groupLook
--                                                     mark: the icon that goes with its name (see below). count: or, for
--                                                     a folder with no books, the words that say it (GroupProgress.things)
--   GroupCard.covers(mosaic)                          how many covers the picture that was chosen shows
--   GroupCard.icon(tab, name)                         what a group of that tab has when there is no cover
--   GroupCard.mark(tab, name)                         the icon of a genre, which goes with its name (the one the user
--                                                     chose, or the one of its name); nil for the others
--   GroupCard.named(mark, size, w, make, line)        the name that make(w) builds, `mark` before it, `size` dp wide; line: how
--                                                     tall a line of the name is, when it may have more than one

local Blitbuffer      = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device          = require("device")
local ffi             = require("ffi")
local Geom            = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan  = require("ui/widget/horizontalspan")
local TextBoxWidget   = require("ui/widget/textboxwidget")
local TextWidget      = require("ui/widget/textwidget")
local Widget          = require("ui/widget/widget")
local GenreIcons      = require("lumina.data.genre_icons")
local ActionIcon      = require("lumina.ui.action_icon")
local LuminaPrefs     = require("lumina.data.prefs")
local LuminaWidgets   = require("lumina.ui.widgets")
local FolderCard      = require("lumina.ui.folder_card")
local MosaicCover     = require("lumina.ui.mosaic_cover")
local GroupProgress   = require("lumina.ui.group_progress")
local OptionSheet     = require("lumina.ui.option_sheet")
local Pictures        = require("lumina.ui.pictures")
local Rounded         = require("lumina.ui.rounded")
local Spine           = require("lumina.ui.spine")

local Screen = Device.screen
local COVER_RATIO = 1.5
local floor, ceil, max, min, abs = math.floor, math.ceil, math.max, math.min, math.abs
local function U(n) return Screen:scaleBySize(n) end
local function grey(v) return Blitbuffer.Color8(v) end

local GroupCard = { MOST = 6 }       -- the spines that fit in the box

local COVERS = { sheets = 1, plain = 1, fan = 3, mosaic = 3, pile = 3, four = 4, box = GroupCard.MOST }
function GroupCard.covers(mosaic) return COVERS[LuminaPrefs.groupLook(mosaic)] end

local ICONS = { series = "gallery-horizontal-end", authors = "users", genres = "tags", files = "folder" }
function GroupCard.mark(tab, name)
    if tab ~= "genres" or not name then return nil end
    -- (a picture that is not there any more counts as none)
    return ActionIcon.path(GenreIcons.chosen(name)) or GenreIcons.of(name)
end
function GroupCard.icon(tab, name) return GroupCard.mark(tab, name) or ICONS[tab] or "book-marked" end

function GroupCard.named(mark, size, w, make, line)
    if not mark then return make(w) end
    local side, gap = U(size), U(7)
    local icon = OptionSheet.iconWidget(mark, side, Blitbuffer.COLOR_BLACK)
    if line then      -- (the letters are a little under the middle of their line)
        icon = CenterContainer:new{ dimen = Geom:new{ w = side, h = max(side, floor(line)) + floor(side * 0.2) }, icon }
    end
    return HorizontalGroup:new{
        align = line and "top" or "center",
        icon,
        HorizontalSpan:new{ width = gap },
        make(w - side - gap),
    }
end

-- ── The fan ──
local TURN = math.rad(9)             -- how far the covers behind are turned

-- Draws the cover of `file`, fw x fh, turned around (px, py), the middle of its foot. `front` is the part of the
-- picture that the first cover hides: nothing is drawn there. The pixels are written straight in memory: it is one
-- cover and a half of them, and asking for each one is many times slower.
local function turnedCover(bb, file, fw, fh, px, py, turn, front)
    local flat = Pictures.canvas(fw, fh)
    local cover = LuminaWidgets.makeCover(file, fw, fh, { fill = true, outline = false })
    cover:paintTo(flat, 0, 0)
    if cover.free then cover:free() end
    local bytes = flat:getType() == Blitbuffer.TYPE_BB8 and 1 or 4
    local colours = bytes == 1 and 1 or 3
    local from, from_row = ffi.cast("uint8_t *", flat.data), tonumber(flat.stride)
    local to, to_row = ffi.cast("uint8_t *", bb.data), tonumber(bb.stride)
    local ca, sa = math.cos(turn), math.sin(turn)
    local r, line = Rounded.enabled() and Rounded.radiusFor(fw, fh) or 0, LuminaWidgets.boxLine()
    local shade = LuminaWidgets.outlineColor():getColor8().a
    local half_w, half_h = fw / 2, fh / 2
    local reach_x = half_w * ca + fh * abs(sa)
    for y = max(0, floor(py - fh * ca - half_w * abs(sa)) - 1), min(bb:getHeight() - 1, ceil(py + half_w * abs(sa)) + 1) do
        local hidden = y >= front.y and y < front.y + front.h
        for x = max(0, floor(px - reach_x) - 1), min(bb:getWidth() - 1, ceil(px + reach_x) + 1) do
            if not (hidden and x >= front.x and x < front.x + front.w) then
                -- where that pixel is on the cover: u across from its middle, v up from its foot (negative)
                local dx, dy = x + 0.5 - px, y + 0.5 - py
                local u, v = dx * ca + dy * sa, dy * ca - dx * sa
                -- how far outside its edge (with round corners) it is: negative inside
                local qx, qy = abs(u) - half_w + r, abs(v + half_h) - half_h + r
                local out
                if qx > 0 and qy > 0 then out = math.sqrt(qx * qx + qy * qy) - r else out = max(qx, qy) - r end
                if out < 0.5 then
                    local part = min(1, 0.5 - out)
                    local edge = max(0, min(1, out + line + 0.5))       -- the outline
                    local fx, fy = max(0, min(fw - 1.001, u + half_w - 0.5)), max(0, min(fh - 1.001, v + fh - 0.5))
                    local ix, iy = floor(fx), floor(fy)
                    local kx, ky = fx - ix, fy - iy
                    local a = iy * from_row + ix * bytes
                    local b = to_row * y + x * bytes
                    for c = 0, colours - 1 do
                        local above = from[a + c] * (1 - kx) + from[a + bytes + c] * kx
                        local below = from[a + from_row + c] * (1 - kx) + from[a + from_row + bytes + c] * kx
                        local value = (above * (1 - ky) + below * ky) * (1 - edge) + shade * edge
                        to[b + c] = floor(to[b + c] * (1 - part) + value * part + 0.5)
                    end
                end
            end
        end
    end
    flat:free()
end

local function drawFan(files, w, h)
    local n = min(3, #files)
    local sin, cos = math.sin(TURN), math.cos(TURN)
    local fh = floor(h * 0.92)
    local fw = floor(fh / COVER_RATIO)
    local side = fh * sin                      -- how far a turned cover goes to its side
    local wide = n == 3 and fw * cos + 2 * side or fw + side
    if wide > w then
        local k = w / wide
        fh, side = floor(fh * k), side * k
        fw = floor(fh / COVER_RATIO)
    end
    local bb = Pictures.canvas(w, h)
    local px, py = w / 2 - (n == 2 and side / 2 or 0), h - fw / 2 * sin
    local x, y = floor(px - fw / 2 + 0.5), floor(py - fh + 0.5)
    local r = Rounded.radiusFor(fw, fh)
    local front = { x = x + r, y = y + r, w = fw - 2 * r, h = fh - 2 * r }
    if n == 3 then turnedCover(bb, files[3], fw, fh, px, py, TURN, front) end
    turnedCover(bb, files[2], fw, fh, px, py, n == 3 and -TURN or TURN, front)
    local cover = Rounded.cover(files[1], fw, fh, { fill = true })
    cover:paintTo(bb, x, y)
    if cover.free then cover:free() end
    return bb
end

-- ── The box ──
-- How many spines are in it, how many books more there are, how wide each one is, and the box with them.
local function boxSizes(count, known, w)
    local n = count > GroupCard.MOST and GroupCard.MOST - 1 or count
    n = min(n, known)
    local more = count - n
    local pad, gap, slots = U(4), max(1, U(1)), n + (more > 0 and 1 or 0)
    local each = min(U(33), floor((w - 2 * pad - (slots - 1) * gap) / slots))
    return n, more, each, slots * each + (slots - 1) * gap + 2 * pad
end

local function drawBox(books, count, w, h)
    local n, more, each, bw = boxSizes(count, #books, w)
    local pad, line = U(4), max(1, U(1))
    local INSIDE = 0x44
    local bb = Pictures.canvas(bw, h, 0xCC)
    bb:paintRect(pad, pad, bw - 2 * pad, h - 2 * pad, grey(INSIDE))
    local top, tall = pad + U(5), h - 2 * pad - U(5)
    for i = 1, n do
        local pic = Spine.draw({ file = books[i].file, title = books[i].title, under = INSIDE }, each, tall)
        bb:blitFrom(pic, pad + (i - 1) * (each + line), top, 0, 0, each, tall)
        pic:free()
    end
    if more > 0 then
        local t = TextWidget:new{ text = "+" .. more, face = LuminaWidgets.face(10), bold = true,
            fgcolor = Blitbuffer.COLOR_WHITE, bgcolor = grey(INSIDE), max_width = each }
        local size = t:getSize()
        t:paintTo(bb, pad + n * (each + line) + floor((each - size.w) / 2), floor((h - size.h) / 2))
        t:free()
    end
    LuminaWidgets.boxOutline(bb, bw, h)
    if Screen.night_mode then bb:invertRect(0, 0, bw, h) end       -- (it keeps its colours, as the covers do)
    return bb
end

-- ── The widget ──
local Card = Widget:extend{ w = 0, h = 0, name = "", count = 0, files = nil, look = "plain", icon = nil, mark = nil, compact = nil, fill = nil }

function Card:init()
    self.pic_h = self.h
    if not self.compact then
        -- the name on two lines, or on one when they would leave too little for the picture
        self.name_x = self.mark and U(17) or 0
        local name_w = self.w - self.name_x
        local face = LuminaWidgets.face(min(12, (FolderCard.nameSize(self.name, name_w))))
        local one = ceil(1.08 * LuminaWidgets.face(12).size)
        self.line_h = U(17)
        self.name_h = (self.h - self.line_h - 2 * one >= self.h * 0.5 and 2 or 1) * one + U(2)
        self.pic_h = max(1, self.h - self.name_h - self.line_h)
        self.name_widget = TextBoxWidget:new{
            text = self.name, face = face, bold = true, width = name_w, line_height = 0.08,
            height = self.name_h, height_adjust = true, height_overflow_show_ellipsis = true,
        }
        if self.mark then
            self.mark_widget = OptionSheet.iconWidget(self.mark, U(13), Blitbuffer.COLOR_BLACK)
            self.mark_y = max(0, floor((ceil(1.08 * face.size) - U(13)) / 2)) + U(1)      -- beside the first line
        end
        self.line = GroupProgress.line(nil, self.said, self.w, true)
    end
    if #self.files < 2 or self.count < 2 then self.look = "plain" end
    if self.look ~= "box" and self.look ~= "fan" then
        self.pic_w = self.fill and self.w or min(self.w, floor(self.pic_h / COVER_RATIO))
        if self.look ~= "plain" then
            self.cover = MosaicCover.build(self.look, self.files, self.pic_w, self.pic_h)
        elseif self.files[1] then
            self.cover = Rounded.cover(self.files[1], self.pic_w, self.pic_h, { fill = true })
        end
    elseif self.look == "box" then
        local _n, _more, _each, bw = boxSizes(self.count, #self.files, self.w)
        self.pic_w = bw
    else
        self.pic_w = self.w
    end
end

function Card:getSize() return Geom:new{ w = self.w, h = self.h } end

-- With no book there is no cover: a grey tile with the icon of what it is.
function Card:paintEmpty(bb, x, y, w, h)
    local r = Rounded.enabled() and Rounded.radiusFor(w, h) or 0
    bb:paintRoundedRect(x, y, w, h, grey(0xDD), r)
    local side = floor(w * 0.36)
    self.big_icon = self.big_icon or OptionSheet.iconWidget(self.icon or "folder", side, Blitbuffer.COLOR_BLACK)
    self.big_icon:paintTo(bb, x + floor((w - side) / 2), y + floor((h - side) / 2))
end

function Card:picture()
    local w, h, files, count = self.w, self.pic_h, self.files, self.count
    if self.look == "fan" then
        local shown = { files[1], files[2], files[3] }
        return Pictures.get(table.concat({ "fan", w, h }, "|"), shown, function() return drawFan(shown, w, h) end)
    end
    local meta = require("lumina.ui.library_shelf").bookMeta
    local books, shown, key = {}, {}, { "box", w, h, count }
    for i = 1, min(#files, GroupCard.MOST) do
        books[i] = { file = files[i], title = meta(files[i]).title }
        shown[i], key[#key + 1] = files[i], books[i].title
    end
    return Pictures.get(table.concat(key, "|"), shown, function() return drawBox(books, count, w, h) end)
end

function Card:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self.w, h = self.h }
    if self.freed then return end          -- a repaint still waiting for a row that was thrown away
    local left = x + (self.compact and floor((self.w - self.pic_w) / 2) or 0)
    if self.cover then
        self.cover:paintTo(bb, left, y)
    elseif self.look == "plain" then
        self:paintEmpty(bb, left, y, self.pic_w, self.pic_h)
    else
        local pic = self:picture()
        if pic and self.look == "box" then
            Rounded.card(bb, pic, left, y, self.pic_w, self.pic_h, Rounded.enabled() and Rounded.boxRadius() or 0, LuminaWidgets.boxLine())
        elseif pic then
            bb:blitFrom(pic, left, y, 0, 0, self.pic_w, self.pic_h)
        end
    end
    if self.compact then return end
    local under = y + self.pic_h
    self.line:paintTo(bb, x, under + floor((self.line_h - self.line:getSize().h) / 2) + U(1))
    if self.mark_widget then self.mark_widget:paintTo(bb, x, under + self.line_h + self.mark_y) end
    self.name_widget:paintTo(bb, x + self.name_x, under + self.line_h)
end

function Card:free()
    self.freed = true
    for _i, key in ipairs({ "cover", "name_widget", "mark_widget", "line", "big_icon" }) do
        local widget = self[key]
        if widget and widget.free then pcall(widget.free, widget) end
    end
end

function GroupCard.build(name, count, files, w, h, opts)
    local look = LuminaPrefs.groupLook(opts.mosaic)
    if look == "sheets" then return FolderCard.build(name, count, files[1], w, h, opts) end
    return Card:new{
        name = name, count = tonumber(count) or 0, said = count, files = files, w = w, h = h, look = look,
        icon = opts.icon, mark = opts.mark, compact = opts.compact, fill = opts.fill,
    }
end

-- How wide the picture of a group is in a list that has only groups, where a cover is `cover_w` x `h`: the fan and the box
-- are as wide as they are tall. (Beside books it is as wide as their covers, for the texts to start at the same place.)
function GroupCard.thumbWidth(cover_w, h)
    local look = LuminaPrefs.groupLook()
    return (look == "fan" or look == "box") and h or cover_w
end

return GroupCard
