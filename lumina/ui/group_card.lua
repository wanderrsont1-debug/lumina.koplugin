-- lumina/ui/group_card.lua — Lumina
-- The picture of a series, an author, a collection, a genre or a folder, on Home and in the Library: one for all of them, chosen
-- in Settings > Covers and groups > Picture of the group:
--
--   box, band, frame, spines   its books in a case, with its name (case_card.lua)
--   sheets          the cover of the first book, two sheets behind it and a white band (folder_card.lua)
--   mosaic, four    its first covers together (mosaic_cover.lua)
--   plain           the cover of its first book
--
-- With one book only, all but "sheets" are the cover of it. Nothing is written under them: the cases and "sheets" have the name and
-- how much was read in their own drawing, and the others in a black foot (group_foot.lua).
--
--   GroupCard.build(name, count, files, w, h, opts)   a w x h widget. files: its books, in order. opts: the ones of
--                                                     FolderCard.build; with compact (a row of a list, or a card that has
--                                                     its own text) there is only the picture, in the shape of a cover.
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
local Widget          = require("ui/widget/widget")
local GenreIcons      = require("lumina.data.genre_icons")
local ActionIcon      = require("lumina.ui.action_icon")
local LuminaPrefs     = require("lumina.data.prefs")
local CaseCard        = require("lumina.ui.case_card")
local CoverLabels     = require("lumina.ui.cover_labels")
local FolderCard      = require("lumina.ui.folder_card")
local GroupFoot       = require("lumina.ui.group_foot")
local MosaicCover     = require("lumina.ui.mosaic_cover")
local GroupProgress   = require("lumina.ui.group_progress")
local OptionSheet     = require("lumina.ui.option_sheet")
local Rounded         = require("lumina.ui.rounded")

local Screen = Device.screen
local COVER_RATIO = 1.5
local floor, max, min = math.floor, math.max, math.min
local function U(n) return Screen:scaleBySize(n) end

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

-- ── The picture alone ──
local Card = Widget:extend{ w = 0, h = 0, name = "", files = nil, look = "plain", icon = nil, fill = nil }

function Card:init()
    if #self.files < 2 then self.look = "plain" end
    self.pic_w = self.fill and self.w or min(self.w, floor(self.h / COVER_RATIO))
    if self.look == "mosaic" or self.look == "four" then
        self.cover = MosaicCover.build(self.look, self.files, self.pic_w, self.h)
    elseif self.look ~= "plain" then
        self.cover = CaseCard.build(self.name, self.files, self.pic_w, self.h, self.look)
    elseif self.files[1] then
        self.cover = Rounded.cover(self.files[1], self.pic_w, self.h, { fill = true })
    end
end

function Card:getSize() return Geom:new{ w = self.w, h = self.h } end

function Card:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self.w, h = self.h }
    if self.freed then return end          -- a repaint still waiting for a row that was thrown away
    local left, w = x + floor((self.w - self.pic_w) / 2), self.pic_w
    if self.cover then return self.cover:paintTo(bb, left, y) end
    GroupFoot.empty(bb, self.icon, left, y, w, self.h, Rounded.enabled() and Rounded.radiusFor(w, self.h) or 0)
end

function Card:free()
    self.freed = true
    if self.cover and self.cover.free then pcall(self.cover.free, self.cover) end
end

function GroupCard.build(name, count, files, w, h, opts)
    local look = LuminaPrefs.choice("group_picture")
    if look == "sheets" then return FolderCard.build(name, count, files[1], w, h, opts) end
    local case = not COVERS[look] and #files > 1       -- (it has the name on it)
    if opts.compact or case then
        return Card:new{ name = name, files = files, w = w, h = h, look = look, icon = opts.icon, fill = not opts.compact }
    end
    return GroupFoot.build{
        name = name, count = count, progress = opts.progress, files = files, w = w, h = h, look = look, mark = opts.mark, icon = opts.icon,
    }
end

function GroupCard.series(name, files, w, h)
    local look = LuminaPrefs.choice("group_picture")
    if look == "sheets" then
        return FolderCard.build(name, #files, files[1], w, h, { above = true, progress = GroupProgress.of(files, true) })
    end
    local card = Card:new{ name = name, files = files, w = w, h = h, look = look, fill = true }
    -- (a case has its name on it, and looks like many books; covers alone could be the ones of one book)
    return COVERS[look] and CoverLabels.count(card, #files) or card
end

return GroupCard
