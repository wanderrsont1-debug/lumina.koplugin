-- lumina/ui/cover_progress.lua — Lumina
-- How far a book is, told on its cover instead of under it (Settings > Covers > Progress on the covers; under it
-- is progress_tag.lua): in a bar at the foot of the cover, or in a round seal in its corner.
--
--              being read           finished          on hold           next of its series
--   foot       a bar                a round mark in the corner, the same as the seal and a little smaller
--   seal       a ring and "62%"     black, a tick     white, a pause    white, an arrow
--
--   CoverProgress.state(pct, done, onhold, next)   what there is to tell of a book, or nil: { pct, done, onhold, next }
--   CoverProgress.cover(file, w, h, state)         its cover (w x h, corners and all) and the round mark of its corner, or
--                                                  nil when it has none: it goes to CoverBadge.Overlay as its `more`
--   CoverProgress.sealSize()                       (and this as its `more_size`)
--   CoverProgress.number(n)                        a number in a black circle, for the same place, and its size
--   CoverProgress.text(state)                      "62%"

local Blitbuffer    = require("ffi/blitbuffer")
local Device        = require("device")
local Geom          = require("ui/geometry")
local TextWidget    = require("ui/widget/textwidget")
local Widget        = require("ui/widget/widget")
local LuminaPrefs   = require("lumina.data.prefs")
local LuminaWidgets = require("lumina.ui.widgets")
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

-- ── The bar at the foot ──
-- White with a black line around it, and black as far as the book was read. The thin white edge outside the line tells it from
-- a dark cover. It keeps clear of the edges of the cover.
local BAR_H, BAR_SIDE, BAR_FOOT = 7, 7, 6       -- dp

local Bar = Widget:extend{ child = nil, pct = 0 }

function Bar:getSize() return self.child:getSize() end

function Bar:free()
    if self.child.free then self.child:free() end
end

function Bar:paintTo(bb, x, y)
    self.child:paintTo(bb, x, y)
    local size, h, side = self.child:getSize(), U(BAR_H), U(BAR_SIDE)
    local line = max(1, floor(U(10) / 10))
    local w = size.w - 2 * side
    local left, top = x + side, y + size.h - U(BAR_FOOT) - h
    if w < 2 * h then return end
    local function box(out, width, color)
        local tall = h + 2 * out
        bb:paintRoundedRect(left - out, top - out, width + 2 * out, tall, color, floor(tall / 2))
    end
    box(line, w, WHITE)
    box(0, w, BLACK)
    box(-line, w, WHITE)
    box(-line, max(h, floor(w * self.pct)), BLACK)
end

-- ── The round marks ──
local SEAL_R, MARK_R = 17, 13       -- dp: the seal with the number, and the one that goes with the bar

local function sealRadius() return U(LuminaPrefs.progressLook() == "foot" and MARK_R or SEAL_R) end

function CoverProgress.sealSize() return 2 * sealRadius() end

-- The seal, with nothing (transparent) around the circle.
local function drawSeal(state)
    local side, r = CoverProgress.sealSize(), sealRadius()
    local rim = state.done and 255 or 0           -- a thin edge of the other colour, to tell it from the cover
    local flat = Blitbuffer.new(side, side, Blitbuffer.TYPE_BB8)
    flat:paintRect(0, 0, side, side, Blitbuffer.Color8(rim))
    Marks.disc(flat, r, r, r - (state.done and U(1.5) or max(1, U(1))), 255 - rim)
    if not Marks.state(flat, r, r, r * 0.7, max(2, r * 0.15), state, rim) then
        local out, inn = r - U(2), r - U(5)
        Marks.disc(flat, r, r, out, 0xD0, inn)
        Marks.arc(flat, r, r, out, inn, state.pct, 0)
        local t = TextWidget:new{ text = CoverProgress.text(state), face = LuminaWidgets.face(10), bold = true }
        local size = t:getSize()
        t:paintTo(flat, floor(r - size.w / 2 + 0.5), floor(r - size.h / 2 + 0.5))
        t:free()
    end
    local seal = Marks.cut(flat)
    flat:free()
    return seal
end

local Seal = Widget:extend{ state = nil }

function Seal:getSize()
    local side = CoverProgress.sealSize()
    return Geom:new{ w = side, h = side }
end

function Seal:paintTo(bb, x, y)
    local st, side = self.state, CoverProgress.sealSize()
    local what = st.done and "done" or st.onhold and "hold" or st.next and "next" or CoverProgress.text(st)
    local pic = Pictures.get("seal " .. side .. " " .. what, nil, function() return drawSeal(st) end)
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
function CoverProgress.cover(file, w, h, state)
    local look = state and LuminaPrefs.progressLook()
    local cover = LuminaWidgets.makeCover(file, w, h, { fill = true })
    local marked = state and (state.done or state.onhold or state.next)
    if look == "foot" and not marked then cover = Bar:new{ child = cover, pct = state.pct } end
    return Rounded.wrap(cover, LuminaWidgets.outlineWidth(nil, w)),
        (look == "seal" or look == "foot" and marked) and Seal:new{ state = state } or nil
end

return CoverProgress
