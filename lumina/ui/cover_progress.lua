-- lumina/ui/cover_progress.lua — Lumina
-- How far a book is, told on its cover and never outside it (Settings > Books and covers > Progress on the covers): in the labels of the
-- cover (cover_labels.lua), or in a round mark in its bottom right corner.
--
--   being read                finished         on hold                        next of its series
--   "62%" and the pages       black, a tick    white, a pause, and its "62%"  white, an arrow
--   (each has its switch)
--
--   CoverProgress.state(pct, done, onhold, next)   what there is to tell of a book, or nil: { pct, done, onhold, next }
--   CoverProgress.cover(file, w, h, state, book)   its cover (w x h, corners and all); the round mark of its corner, or nil when
--                                                  it has none: it goes to CoverBadge.Overlay as its `more`; and how much of its
--                                                  foot the title takes (0 when it has none), for what is drawn over its corners.
--                                                  book: { volume, favorite, pages, title }, what its labels may tell besides
--   CoverProgress.markSize()                       (the `more_size` of that mark)
--   CoverProgress.number(n)                        a number in a black circle, for the same place, and its size
--   CoverProgress.text(state)                      "62%"

local Blitbuffer    = require("ffi/blitbuffer")
local Device        = require("device")
local Geom          = require("ui/geometry")
local TextWidget    = require("ui/widget/textwidget")
local Widget        = require("ui/widget/widget")
local LuminaPrefs   = require("lumina.data.prefs")
local LuminaCovers  = require("lumina.data.covers")
local LuminaWidgets = require("lumina.ui.widgets")
local CoverLabels   = require("lumina.ui.cover_labels")
local CoverTitle    = require("lumina.ui.cover_title")
local Marks         = require("lumina.ui.marks")
local Pictures      = require("lumina.ui.pictures")
local Rounded       = require("lumina.ui.rounded")

local Screen = Device.screen
local BLACK, WHITE = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE
local floor, max = math.floor, math.max
local function U(n) return Screen:scaleBySize(n) end

local CoverProgress = {}

function CoverProgress.state(pct, done, onhold, next_one)
    pct = tonumber(pct) or 0
    if not (done or onhold or next_one or pct > 0) then return nil end
    return { pct = math.min(1, pct), done = done or nil, onhold = not done and onhold or nil,
        next = not done and not onhold and pct <= 0 or nil }
end

function CoverProgress.text(state)
    return max(1, floor(state.pct * 100 + 0.5)) .. "%"
end

-- ── The round marks ──
local MARK_R = 13       -- dp

function CoverProgress.markSize() return 2 * U(MARK_R) end

-- The mark, with nothing (transparent) around the circle.
local function drawMark(state)
    local side, r = CoverProgress.markSize(), U(MARK_R)
    local rim = state.done and 255 or 0           -- a thin edge of the other colour, to tell it from the cover
    local flat = Blitbuffer.new(side, side, Blitbuffer.TYPE_BB8)
    flat:paintRect(0, 0, side, side, Blitbuffer.Color8(rim))
    Marks.disc(flat, r, r, r - (state.done and U(1.5) or max(1, U(1))), 255 - rim)
    Marks.state(flat, r, r, r * 0.7, max(2, r * 0.15), state, rim)
    local mark = Marks.cut(flat)
    flat:free()
    return mark
end

local Mark = Widget:extend{ state = nil }

function Mark:getSize()
    local side = CoverProgress.markSize()
    return Geom:new{ w = side, h = side }
end

function Mark:paintTo(bb, x, y)
    local st, side = self.state, CoverProgress.markSize()
    local what = st.done and "done" or st.onhold and "hold" or "next"
    local pic = Pictures.get("mark " .. side .. " " .. what, nil, function() return drawMark(st) end)
    if pic then bb:alphablitFrom(pic, x, y, 0, 0, side, side) end
end

-- ── The number of a book in the queue ──
-- Black with a white edge, in the same corner (see home_pages.lua): CoverBadge.Overlay takes it as its `more`.
local NUMBER = 24       -- dp

local Number = Widget:extend{ n = 1 }

function Number:getSize() return Geom:new{ w = U(NUMBER), h = U(NUMBER) } end

function Number:paintTo(bb, x, y)
    local side = U(NUMBER)
    local pic = Pictures.get("number " .. side .. " " .. self.n, nil, function()
        local flat = Blitbuffer.new(side, side, Blitbuffer.TYPE_BB8)
        flat:paintRect(0, 0, side, side, WHITE)
        Marks.disc(flat, side / 2, side / 2, side / 2 - U(1.5), 0)
        local t = LuminaWidgets.fitText(tostring(self.n), { 13, 11, 9 }, side - U(8), { bold = true, fgcolor = WHITE, bgcolor = BLACK })
        local size = t:getSize()
        t:paintTo(flat, floor((side - size.w) / 2 + 0.5), floor((side - size.h) / 2 + 0.5))
        t:free()
        local round = Marks.cut(flat)
        flat:free()
        return round
    end)
    if pic then bb:alphablitFrom(pic, x, y, 0, 0, side, side) end
end

function CoverProgress.number(n) return Number:new{ n = n }, U(NUMBER) end

-- ── The cover ──
-- told: whether the covers tell how far the book is.
local function labels(told, state, book)
    local shown = CoverLabels.shown
    local o = { volume = shown("volume") and book.volume or nil, favorite = shown("favorite") and book.favorite or nil, title = book.title }
    if not told or state.done or state.next then return o end
    if shown("percent") and state.pct > 0 then o.percent = CoverProgress.text(state) end
    if state.onhold then return o end
    o.pages = shown("pages") and (tonumber(book.pages) or 0) > 1 and book.pages or nil
    return o
end

function CoverProgress.cover(file, w, h, state, book)
    local told = state ~= nil and LuminaPrefs.showsProgress()
    local cover, o = LuminaWidgets.makeCover(file, w, h, { fill = true }), labels(told, state, book or {})
    if o.title and not (o.title:find("%S") and LuminaCovers.get(file, w, h)) then o.title = nil end      -- (a drawn cover is its title already)
    local line = LuminaWidgets.outlineWidth(nil, w)
    return Rounded.wrap(CoverLabels.wrap(cover, o), line),
        told and (state.done or state.onhold or state.next) and Mark:new{ state = state } or nil,
        o.title and CoverTitle.height(w - 2 * line, h - 2 * line) or 0
end

return CoverProgress
