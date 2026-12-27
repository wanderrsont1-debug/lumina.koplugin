-- lumina/ui/book_row.lua — Lumina
-- The rows of the lists, on Home and in the Library, when they are not the usual ones (the adjust button of each
-- screen, or Settings > Lists and groups > List format):
--
--   dense   twice as many on a page: a small cover, the title and the author, and at the right how it is
--   roomy   a few on a page: a big cover, the title, the author, the start of the synopsis and how it is
--
-- An author, a series, a genre, a collection or a folder has the titles of its books in the place of the synopsis.
-- ("rows", the usual ones, have their text in usual_row.lua.) Here are only their measures and the text
-- beside the cover; the cover, the button at the right and the taps are the same for all of them.
--
--   BookRow.look(where)              the one that was chosen for a list (see LuminaPrefs.listLook)
--   BookRow.pad(look)                what is left free over and under the cover
--   BookRow.count(look, room, line)  how many fit in `room` px, with a line of `line` px between them
--   BookRow.share(look, room, n, line)  the height of each of `n` rows that fill `room` px, no taller than looks well; nil when
--                                    they are too many for one page
--   BookRow.least(look)              the least a row can be, for its text (the usual ones: 0, they have a size of their own)
--   BookRow.STATE_W                  dp for the bar and the percentage of a dense row
--   BookRow.text(look, o)            the text, o.w x o.h. o: title; author, a function that gives its line, no wider
--                                    than what it is asked; state, a widget (or nil); note, a widget that goes under
--                                    the state in a dense row; file, the book the synopsis is of
--   BookRow.group(look, o)           the text of a group of books, o.w x o.h. o: name; files, its books in order, or the
--                                    first of them, with total, how many there are; progress, the one of GroupProgress
--                                    (or nil); author, a function as above, for a series; mark, the icon of a genre

local Blitbuffer      = require("ffi/blitbuffer")
local Device          = require("device")
local Geom            = require("ui/geometry")
local LeftContainer   = require("ui/widget/container/leftcontainer")
local OverlapGroup    = require("ui/widget/overlapgroup")
local RightContainer  = require("ui/widget/container/rightcontainer")
local TextBoxWidget   = require("ui/widget/textboxwidget")
local TextWidget      = require("ui/widget/textwidget")
local VerticalGroup   = require("ui/widget/verticalgroup")
local VerticalSpan    = require("ui/widget/verticalspan")
local GroupCard       = require("lumina.ui.group_card")
local GroupProgress   = require("lumina.ui.group_progress")
local LuminaPrefs     = require("lumina.data.prefs")
local LuminaWidgets   = require("lumina.ui.widgets")
local Pictures        = require("lumina.ui.pictures")
local Synopsis        = require("lumina.data.synopsis")
local VolumeTitle     = require("lumina.ui.volume_title")

local Screen = Device.screen
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
local function U(n) return Screen:scaleBySize(n) end

local BookRow = { STATE_W = 94 }

-- dp of a row, with room for its text; and the least a roomy one shrinks to, to fit one more
local ROW = { dense = 54, roomy = 172 }
local PAD = { dense = 4, roomy = 9 }
-- dp, the least and the most a row can be when a few of them share the page
local SHARE = { dense = { 54, 104 }, rows = { 100, 150 }, roomy = { 140, 210 } }

function BookRow.look(where) return LuminaPrefs.listLook(where) end

function BookRow.pad(look) return U(PAD[look] or 6) end

local function lineHeight(face, bold)
    local t = TextWidget:new{ text = "Ag", face = face, bold = bold }
    local h = t:getSize().h
    t:free()
    return h
end

-- The least a row can be without its lines running into each other, whatever the fonts are.
local function leastHeight(look)
    local author = lineHeight(LuminaWidgets.secondaryFace(14))
    if look == "dense" then
        -- (the name of a folder, in the same list, is a little taller than a title. The lines have air of their own:
        -- they may go beside the edges of the cover, up to the ones of the row)
        return max(lineHeight(LuminaWidgets.titleFace(16), true), lineHeight(LuminaWidgets.face(17))) + U(1) + author
            + 2 * U(1)
    end
    return lineHeight(LuminaWidgets.titleFace(19), true) + U(2) + author + U(9) + lineHeight(LuminaWidgets.face(13)) + U(6)
        + 2 * BookRow.pad(look)
end

function BookRow.least(look) return look == "rows" and 0 or leastHeight(look) end

function BookRow.count(look, room, line)
    local least = leastHeight(look)
    if look == "dense" then return max(1, floor((room + line) / (max(U(ROW.dense), least) + line))) end
    local n = floor((room + line) / (U(ROW.roomy) + line) + 0.5)
    return max(1, min(n, floor((room + line) / (least + line))))
end

function BookRow.share(look, room, n, line)
    if n < 1 then return nil end
    local h, size = floor((room + line) / n) - line, SHARE[look] or SHARE.rows
    if h < max(U(size[1]), BookRow.least(look)) then return nil end
    return min(h, U(size[2]))
end

local function dense(o)
    local right
    if o.state and o.note then
        right = VerticalGroup:new{ align = "right", o.state, VerticalSpan:new{ width = U(1) }, o.note }
    else
        right = o.state or o.note
    end
    local room = o.w - (right and right:getSize().w + U(14) or 0)
    local text = VerticalGroup:new{
        align = "left",
        GroupCard.named(o.mark, 17, room, function(w)
            local face = LuminaWidgets.titleFace(16)
            return TextWidget:new{ text = VolumeTitle.line(o.title, face, w, true), face = face, bold = true, max_width = w }
        end),
    }
    local author = o.author(room)
    if author then
        text[2] = VerticalSpan:new{ width = U(1) }
        text[3] = author
    end
    local row = OverlapGroup:new{
        dimen = Geom:new{ w = o.w, h = o.h },
        LeftContainer:new{ dimen = Geom:new{ w = o.w, h = o.h }, text },
    }
    if right then row[2] = RightContainer:new{ dimen = Geom:new{ w = o.w, h = o.h }, right } end
    return row
end

-- `lines` is the most it can take; it is as tall as the ones it has.
local function box(text, face, w, lines)
    local spread = 0.25
    return TextBoxWidget:new{
        text = text, face = face, width = w, alignment = "left", line_height = spread,
        bgcolor = Blitbuffer.Color8(Pictures.paper()),
        height = lines * ceil((1 + spread) * face.size) + 1, height_adjust = true, height_overflow_show_ellipsis = true,
    }
end

local function roomy(o)
    local face = LuminaWidgets.secondaryFace(14)
    local one = ceil(1.25 * face.size)
    local author = o.author(o.w)
    local gap, over_state = U(8), U(9)
    local rest = (author and author:getSize().h + U(2) or 0) + (o.state and o.state:getSize().h + over_state or 0)
    -- a title of two lines, unless they would leave no room for what is under it
    local title_face = LuminaWidgets.titleFace(19)
    local function name(lines)
        return GroupCard.named(o.mark, 20, o.w, function(w) return VolumeTitle.box(o.title, title_face, w, lines) end,
            1.1 * title_face.size)
    end
    local title = name(2)
    if title:getSize().h + rest > o.h then
        title:free()
        title = name(1)
    end
    local text = VerticalGroup:new{ align = "left", title }
    if author then
        text[#text + 1] = VerticalSpan:new{ width = U(2) }
        text[#text + 1] = author
    end
    local room = o.h - title:getSize().h - rest - gap
    local lines = floor(room / one)
    local synopsis = lines > 0 and (o.words or Synopsis.of(o.file))
    if synopsis then
        local words = box(synopsis, face, o.w, lines)
        if words:getSize().h > room then      -- (the last line of a box takes a little more, for the tails of its letters)
            words:free()
            words = lines > 1 and box(synopsis, face, o.w, lines - 1)
        end
        if words then
            text[#text + 1] = VerticalSpan:new{ width = gap }
            text[#text + 1] = words
        end
    end
    if o.state then
        text[#text + 1] = VerticalSpan:new{ width = over_state }
        text[#text + 1] = o.state
    end
    return LeftContainer:new{ dimen = Geom:new{ w = o.w, h = o.h }, text }
end

function BookRow.text(look, o)
    return look == "dense" and dense(o) or roomy(o)
end

local TITLES = 12        -- of the books of a group, more than the widest row shows
local GROUP_W = 118      -- dp for the bar and the "1 of 3" of a dense row

-- The titles of the first books, one after the other.
local function titlesOf(files)
    local meta = require("lumina.ui.library_shelf").bookMeta
    local titles = {}
    for i = 1, min(#files, TITLES) do titles[i] = meta(files[i]).title end
    return table.concat(titles, "  \u{00B7}  ")
end

function BookRow.group(look, o)
    local total, p = o.total or #o.files, o.progress
    if look == "dense" then
        local several = p and total > 1
        local function count(w) return GroupProgress.line(not several and p or nil, total, w) end
        local state = several and GroupProgress.line(p, total, U(GROUP_W), true) or nil
        -- (a series has its author under the name: how many books it has goes to the right)
        if o.author and not state then state = count(U(GROUP_W)) end
        return dense{ w = o.w, h = o.h, title = o.name, mark = o.mark, author = o.author or count, state = state }
    end
    return roomy{
        w = o.w, h = o.h, title = o.name, mark = o.mark, author = o.author or function() end, words = titlesOf(o.files),
        state = GroupProgress.line(p, total, o.w),
    }
end

return BookRow
