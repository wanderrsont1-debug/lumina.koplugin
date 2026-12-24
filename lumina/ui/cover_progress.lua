-- lumina/ui/cover_progress.lua — Lumina
-- How far a book is, told on its cover instead of under it (Settings > Appearance > Progress on the covers; under it
-- is progress_tag.lua): along the foot of the cover, or in a round seal in its corner.
--
--              being read           finished          on hold           next of its series
--   foot       a black bar          black, a tick     grey, a pause     white, an arrow
--   seal       a ring and "62%"     black, a tick     white, a pause    white, an arrow
--
--   CoverProgress.state(pct, done, onhold, next)   what there is to tell of a book, or nil: { pct, done, onhold, next }
--   CoverProgress.cover(file, w, h, state)         its cover (w x h, corners and all) and, when the seal is the one
--                                                  chosen, the seal: it goes to CoverBadge.Overlay as its `more`
--   CoverProgress.sealSize()                       (and this as its `more_size`)
--   CoverProgress.under(w, h, state)               for under a spine, which has no room for a bar: the number or the mark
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

-- ── Along the foot ──
-- Painted over the cover before its corners are cut (see Rounded.wrap), so the bar follows them.
local Foot = Widget:extend{ child = nil, state = nil }

function Foot:getSize() return self.child:getSize() end

function Foot:free()
    if self.child.free then self.child:free() end
end

function Foot:paintTo(bb, x, y)
    self.child:paintTo(bb, x, y)
    local size, st, line = self.child:getSize(), self.state, max(1, U(1))
    local marked = st.done or st.onhold or st.next
    local h = U(marked and 13 or 9)
    local top = y + size.h - h
    bb:paintRect(x, top, size.w, h, st.done and BLACK or st.onhold and Blitbuffer.Color8(0xC8) or WHITE)
    if not marked then bb:paintRect(x, top, floor(size.w * st.pct), h, BLACK) end
    if not st.done then bb:paintRect(x, top, size.w, line, BLACK) end
    Marks.state(bb, x + size.w / 2, top + (h + (st.done and 0 or line)) / 2, U(7), max(2, U(1.6)), st, st.done and 255 or 0)
    if LuminaWidgets.outlineWidth() > 0 then      -- the outline of the cover goes round the bar too
        local dark = Blitbuffer.COLOR_DARK_GRAY
        bb:paintRect(x, top, line, h, dark)
        bb:paintRect(x + size.w - line, top, line, h, dark)
        bb:paintRect(x, y + size.h - line, size.w, line, dark)
    end
end

-- ── The seal ──
local SEAL_R = 17       -- dp

function CoverProgress.sealSize() return 2 * U(SEAL_R) end

-- The seal, with nothing (transparent) around the circle.
local function drawSeal(state)
    local side, r = CoverProgress.sealSize(), U(SEAL_R)
    local rim = state.done and 255 or 0           -- a thin edge of the other colour, to tell it from the cover
    local flat = Blitbuffer.new(side, side, Blitbuffer.TYPE_BB8)
    flat:paintRect(0, 0, side, side, Blitbuffer.Color8(rim))
    Marks.disc(flat, r, r, r - (state.done and U(1.5) or max(1, U(1))), 255 - rim)
    if not Marks.state(flat, r, r, U(12), U(2.6), state, rim) then
        local out, inn = r - U(2), r - U(5)
        Marks.disc(flat, r, r, out, 0xD0, inn)
        Marks.arc(flat, r, r, out, inn, state.pct, 0)
        local t = TextWidget:new{ text = CoverProgress.text(state), face = LuminaWidgets.face(10), bold = true }
        local size = t:getSize()
        t:paintTo(flat, floor(r - size.w / 2 + 0.5), floor(r - size.h / 2 + 0.5))
        t:free()
    end
    local seal = Blitbuffer.new(side, side, Blitbuffer.TYPE_BB8A)
    for y = 0, side - 1 do
        for x = 0, side - 1 do
            local dx, dy = x + 0.5 - r, y + 0.5 - r
            local part = max(0, math.min(1, r - math.sqrt(dx * dx + dy * dy) + 0.5))
            seal:setPixel(x, y, Blitbuffer.Color8A(flat:getPixel(x, y).a, floor(part * 255 + 0.5)))
        end
    end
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

-- ── The cover ──
function CoverProgress.cover(file, w, h, state)
    local look = state and LuminaPrefs.progressLook()
    if look == "foot" then
        local cover = Foot:new{ child = LuminaWidgets.makeCover(file, w, h, { fill = true }), state = state }
        return Rounded.wrap(cover, LuminaWidgets.outlineWidth())
    end
    return Rounded.cover(file, w, h, { fill = true }), look == "seal" and Seal:new{ state = state } or nil
end

-- ── Under a spine ──
local Under = Widget:extend{ w = 0, h = 0, state = nil, label = nil }

function Under:getSize() return Geom:new{ w = self.w, h = self.h } end

function Under:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self.w, h = self.h }
    local cx, cy = x + self.w / 2, y + self.h / 2
    if self.label then
        local size = self.label:getSize()
        self.label:paintTo(bb, floor(cx - size.w / 2 + 0.5), floor(cy - size.h / 2 + 0.5))
    else
        Marks.state(bb, cx, cy, U(9), max(2, U(2)), self.state, 0)
    end
end

function Under:free()
    if self.label then self.label:free() end
end

function CoverProgress.under(w, h, state)
    local label
    if not (state.done or state.onhold or state.next) then
        label = TextWidget:new{ text = CoverProgress.text(state), face = LuminaWidgets.face(12), bold = true }
    end
    return Under:new{ w = w, h = h, state = state, label = label }
end

return CoverProgress
