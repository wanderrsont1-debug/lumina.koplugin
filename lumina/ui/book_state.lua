-- lumina/ui/book_state.lua — Lumina
-- How a book is (read, on hold, up next, how far it is) in the lists of Home and of the Library (Settings > Books and covers > Progress
-- in the lists):
--
--   tags      the usual tag or bar, which each list draws by itself
--   signs     only icons: a ring that closes as the book is read, a check, a pause, an arrow
--   words     only text: the percentage, "Read", "On hold", "Up next"
--   on_cover  on the cover, just as in grid view (see cover_progress.lua), and nothing of it beside the text. A cover of the
--             dense list is too small for that, and with the progress off in grid view there is nothing to draw: the usual, then
--
--   BookState.look(format)         the one a list of that format ("rows", "dense" or "roomy") has
--   BookState.usual(format)        whether it is the usual tag or bar
--   BookState.cover(file, w, h, format, o)
--                                  the cover of a row, with what is told on it. o: state (see CoverProgress.state), pages,
--                                  favorite
--   BookState.widget(state, w, big)
--                                  the widget of a state (see CoverProgress.state), or nil when it is nil. w: the most
--                                  its words can take; big: it is alone at the end of its row, not under other lines
--   BookState.ICONS                the icon of each status, where it is chosen: reading, unread, onhold, finished

local Blitbuffer    = require("ffi/blitbuffer")
local Device        = require("device")
local Geom          = require("ui/geometry")
local OverlapGroup  = require("ui/widget/overlapgroup")
local TextWidget    = require("ui/widget/textwidget")
local Widget        = require("ui/widget/widget")
local _             = require("lumina.i18n")
local LuminaPrefs   = require("lumina.data.prefs")
local LuminaWidgets = require("lumina.ui.widgets")
local CoverBadge    = require("lumina.ui.cover_badge")
local CoverProgress = require("lumina.ui.cover_progress")
local Marks         = require("lumina.ui.marks")
local Pictures      = require("lumina.ui.pictures")
local Rounded       = require("lumina.ui.rounded")

local Screen = Device.screen
local floor, max = math.floor, math.max
local function U(n) return Screen:scaleBySize(n) end

local ICONS = { reading = "book-open", unread = "book-dashed", onhold = "circle-pause", finished = "book-check" }
local BookState = { ICONS = ICONS }

function BookState.look(format)
    local look = LuminaPrefs.choice("state_look")
    if look == "on_cover" and (format == "dense" or not LuminaPrefs.showsProgress()) then return "tags" end
    return look
end

function BookState.usual(format) return BookState.look(format) == "tags" end

function BookState.cover(file, w, h, format, o)
    if BookState.look(format) ~= "on_cover" then return Rounded.cover(file, w, h, { fill = true }) end
    -- (the volume is in the text beside it)
    local cover, mark = CoverProgress.cover(file, w, h, o.state, { pages = o.pages, favorite = o.favorite })
    if not mark then return cover end
    return OverlapGroup:new{
        dimen = Geom:new{ w = w, h = h }, cover,
        CoverBadge.Overlay:new{ w = w, h = h, rect = { x = 0, y = 0, w = w, h = h }, more = mark, more_size = CoverProgress.markSize() },
    }
end

local TRACK = 0xC4

local Sign = Widget:extend{ state = nil, side = 0 }

function Sign:getSize() return Geom:new{ w = self.side, h = self.side } end

local function drawSign(st, side)
    local bb = Pictures.canvas(side, side)
    local mid = side / 2
    local r, line = mid - max(1, U(1)), max(2, U(2))
    if st.done then
        Marks.disc(bb, mid, mid, r, 0)
        Marks.state(bb, mid, mid, side * 0.31, line, st, 255)
    elseif st.onhold or st.next then
        Marks.disc(bb, mid, mid, r, 0, r - max(1, U(1.5)))
        Marks.state(bb, mid, mid, side * 0.31, line, st, 0)
    else
        local inner = r - max(2, side * 0.16)
        Marks.disc(bb, mid, mid, r, Pictures.tone(TRACK), inner)
        Marks.arc(bb, mid, mid, r, inner, st.pct, 0)
    end
    return bb
end

function Sign:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self.side, h = self.side }
    local st, side = self.state, self.side
    local what = st.done and "done" or st.onhold and "hold" or st.next and "next" or CoverProgress.text(st)
    local pic = Pictures.get("sign " .. side .. " " .. what, nil, function() return drawSign(st, side) end)
    if pic then bb:blitFrom(pic, x, y, 0, 0, side, side) end
end

function BookState.widget(state, w, big)
    if not state then return nil end
    if LuminaPrefs.choice("state_look") == "signs" then return Sign:new{ state = state, side = U(big and 26 or 21) } end
    local text = state.done and _("Read") or state.next and _("Up next") or state.onhold and _("On hold")
    local how_far = CoverProgress.text(state)
    -- (at the end of a row there is no room for both)
    if state.onhold and state.pct > 0 and not big then text = text .. "  \u{00B7}  " .. how_far end
    local strong = state.done or state.next
    return TextWidget:new{
        text = text or how_far, face = LuminaWidgets.secondaryFace(big and 14 or 13), max_width = floor(w),
        bold = strong and true or nil, fgcolor = strong and Blitbuffer.COLOR_BLACK or LuminaWidgets.subtitleColor(),
    }
end

return BookState
