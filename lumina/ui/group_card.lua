-- lumina/ui/group_card.lua — Lumina
-- The picture of a series, an author, a collection, a genre or a folder, on Home and in the Library: one for all of them, chosen
-- in Settings > Covers and groups > Picture of the group:
--
--   box, band, frame, spines   its books in a case, with its name (case_card.lua)
--   sheets          the cover of the first book, two sheets behind it and a white band (folder_card.lua)
--   mosaic, four    its first covers together (mosaic_cover.lua)
--   plain           the cover of its first book
--
-- With one book only, all but "sheets" are the cover of it. They have under them how many books the group has and its name; how
-- much of it was read is told inside a picture, never under it: only "sheets" and the cases have a place for it.
--
--   GroupCard.build(name, count, files, w, h, opts)   a w x h widget. files: its books, in order. opts: the ones of
--                                                     FolderCard.build; with compact (a row of a list, or a cell that has
--                                                     its own text) there is only the picture, and with fill too the covers
--                                                     are as wide as it is.
--                                                     mark: the icon that goes with its name (see below). count: or, for
--                                                     a folder with no books, the words that say it (GroupProgress.things)
--   GroupCard.series(name, files, w, h)               the same picture for a series that stands among the books, in the place of
--                                                     a cover (data/series_case.lua): it says inside how many books it has
--   GroupCard.covers(files)                           the ones of those books whose covers the picture shows
--   GroupCard.icon(tab, name)                         what a group of that tab has when there is no cover
--   GroupCard.mark(tab, name)                         the icon of a genre, which goes with its name (the one the user
--                                                     chose, or the one of its name); nil for the others
--   GroupCard.named(mark, size, w, make, line)        the name that make(w) builds, `mark` before it, `size` dp wide; line: how
--                                                     tall a line of the name is, when it may have more than one

local Blitbuffer      = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device          = require("device")
local Geom            = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan  = require("ui/widget/horizontalspan")
local TextBoxWidget   = require("ui/widget/textboxwidget")
local Widget          = require("ui/widget/widget")
local GenreIcons      = require("lumina.data.genre_icons")
local ActionIcon      = require("lumina.ui.action_icon")
local LuminaPrefs     = require("lumina.data.prefs")
local CaseCard        = require("lumina.ui.case_card")
local CoverLabels     = require("lumina.ui.cover_labels")
local LuminaWidgets   = require("lumina.ui.widgets")
local FolderCard      = require("lumina.ui.folder_card")
local MosaicCover     = require("lumina.ui.mosaic_cover")
local GroupProgress   = require("lumina.ui.group_progress")
local OptionSheet     = require("lumina.ui.option_sheet")
local Rounded         = require("lumina.ui.rounded")

local Screen = Device.screen
local COVER_RATIO = 1.5
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
local function U(n) return Screen:scaleBySize(n) end
local function grey(v) return Blitbuffer.Color8(v) end

local GroupCard = {}

local COVERS = { sheets = 1, plain = 1, mosaic = 3, four = 4 }       -- how many each one shows; the others are cases

function GroupCard.covers(files)
    local n = COVERS[LuminaPrefs.choice("group_picture")]
    return n and { unpack(files, 1, n) } or CaseCard.covers(files)
end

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

-- ── The widget ──
local Card = Widget:extend{ w = 0, h = 0, name = "", said = 0, files = nil, look = "plain", icon = nil, mark = nil, compact = nil, fill = nil }

function Card:init()
    self.pic_h = self.h
    if not self.compact then
        -- the name on two lines, or on one when they would leave too little for the picture
        self.name_x = self.mark and U(17) or 0
        local name_w = self.w - self.name_x
        local face = LuminaWidgets.face(min(12, (FolderCard.nameSize(self.name, name_w))))
        local one = ceil(1.08 * LuminaWidgets.face(12).size)
        self.line_h = U(17)
        -- (the letters of the last line go a little out of it, and their white would be over what is under the card)
        self.name_h = (self.h - self.line_h - 2 * one >= self.h * 0.5 and 2 or 1) * one + ceil(0.3 * LuminaWidgets.face(12).size)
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
    if #self.files < 2 then self.look = "plain" end
    self.pic_w = self.fill and self.w or min(self.w, floor(self.pic_h / COVER_RATIO))
    if self.look == "mosaic" or self.look == "four" then
        self.cover = MosaicCover.build(self.look, self.files, self.pic_w, self.pic_h)
    elseif self.look ~= "plain" then
        self.cover = CaseCard.build(self.name, self.files, self.pic_w, self.pic_h, self.look)
    elseif self.files[1] then
        self.cover = Rounded.cover(self.files[1], self.pic_w, self.pic_h, { fill = true })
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

function Card:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self.w, h = self.h }
    if self.freed then return end          -- a repaint still waiting for a row that was thrown away
    local left = x + (self.compact and floor((self.w - self.pic_w) / 2) or 0)
    if self.cover then
        self.cover:paintTo(bb, left, y)
    else
        self:paintEmpty(bb, left, y, self.pic_w, self.pic_h)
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
    local look = LuminaPrefs.choice("group_picture")
    if look == "sheets" then return FolderCard.build(name, count, files[1], w, h, opts) end
    return Card:new{
        name = name, said = count, files = files, w = w, h = h, look = look,
        icon = opts.icon, mark = opts.mark, compact = opts.compact, fill = opts.fill,
    }
end

function GroupCard.series(name, files, w, h)
    local look = LuminaPrefs.choice("group_picture")
    if look == "sheets" then
        return FolderCard.build(name, #files, files[1], w, h, { above = true, progress = GroupProgress.of(files, true) })
    end
    local card = Card:new{ name = name, files = files, w = w, h = h, look = look, compact = true, fill = true }
    -- (a case has its name on it, and looks like many books; covers alone could be the ones of one book)
    return COVERS[look] and CoverLabels.count(card, #files) or card
end

return GroupCard
