-- lumina/ui/cover_badge.lua — Lumina
-- What is drawn on top of a book cover, in My Books (Library) and on Home. (How far a
-- book is goes under the cover, see progress_tag.lua, unless Settings say otherwise.)
--   * in selection mode, a square in the bottom right corner (`more`); else, in the same
--     place, the round seal of how far the book is, when that is chosen (cover_progress.lua);
--   * while a book opens, an "Opening" bar along the foot of its cover, flush
--     with the cover's edges and its bottom corners (it covers that square);
--   * the same black pill, on its own, for the "Closing" message and under
--     the cover splash (CoverBadge.pill).
--
-- Usage:
--   local CoverBadge = require("lumina.ui.cover_badge")
--   local overlay = CoverBadge.Overlay:new{
--       w = cell_w, h = cell_h,
--       rect = { x = 0, y = cell_h - sh, w = sw, h = sh },  -- the cover inside the cell
--       more = icon, more_size = size,                      -- optional
--       path = file,                                        -- for the "Opening" pill
--   }
-- and put `overlay` over the cover in an OverlapGroup.

local Blitbuffer     = require("ffi/blitbuffer")
local Device         = require("device")
local Geom           = require("ui/geometry")
local OverlapGroup   = require("ui/widget/overlapgroup")
local TextWidget     = require("ui/widget/textwidget")
local UIManager      = require("ui/uimanager")
local Widget         = require("ui/widget/widget")
local _              = require("lumina.i18n")
local LuminaWidgets  = require("lumina.ui.widgets")
local Rounded        = require("lumina.ui.rounded")

local Screen = Device.screen
local BLACK, WHITE = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE

local CoverBadge = {}

-- Distance from the cover's edges to the things drawn on it.
function CoverBadge.inset() return Screen:scaleBySize(5) end

-- ── The layer over one cover ────────────────────────────────────────────────
-- `rect` is the cover inside the cell (x, y, w, h): there can be other things in it,
-- so it can be smaller than the cell.
CoverBadge.Overlay = Widget:extend{
    w = 0, h = 0, rect = nil, more = nil, more_size = 0,
    path = nil,  -- the book's file; used to show the "Opening" pill
    group = nil, -- a name for CoverBadge.forget
}

-- ── The pill ────────────────────────────────────────────────────────────────
-- A black pill with white bold text: "Opening" on a cover, "Closing" while a
-- book closes. Not narrower than `min_w`; its text shrinks, down to a small
-- size, until it fits `max_w`.
local Pill = Widget:extend{ label = nil, w = 0, h = 0 }

function Pill:getSize() return Geom:new{ w = self.w, h = self.h } end

function Pill:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self.w, h = self.h }
    bb:paintRoundedRect(x, y, self.w, self.h, BLACK, Screen:scaleBySize(5))
    local ts = self.label:getSize()
    self.label:paintTo(bb, x + math.floor((self.w - ts.w) / 2), y + math.floor((self.h - ts.h) / 2))
end

function Pill:free()
    if self.label then self.label:free() end
end

function CoverBadge.pill(text, min_w, max_w, start_size)
    local padx, pady = Screen:scaleBySize(8), Screen:scaleBySize(3)
    local label
    for size = start_size or 13, 9, -1 do
        if label then label:free() end
        label = TextWidget:new{
            text = text, face = LuminaWidgets.face(size), bold = true, fgcolor = WHITE,
        }
        if not max_w or label:getSize().w + 2 * padx <= max_w then break end
    end
    local ts = label:getSize()
    return Pill:new{
        label = label,
        w = math.max(ts.w + 2 * padx, min_w or 0),
        h = ts.h + 2 * pady,
    }
end

-- ── Which book is opening ───────────────────────────────────────────────────
-- The book being opened (its file), or nil. Every overlay of that book draws
-- the pill the next time it is painted. `seen` remembers the overlays that
-- have been painted (weakly, so closed screens do not stay alive) and in
-- which order, to find the one on screen.
local opening_path = nil
local opening_target = nil  -- the one overlay that draws the pill
local seen, paint_count = setmetatable({}, { __mode = "k" }), 0

-- Marks `path` as opening and paints it at once, before KOReader starts the
-- slow part of opening the book. `screen` is the window that holds the cover.
-- When the same book is on screen more than once (the top row and the list
-- under it), only the cover that was tapped gets the pill: the one nearest to
-- `pos`, the tap point. Without `pos`, the one painted last.
function CoverBadge.setOpening(path, screen, pos)
    opening_path = path
    opening_target = nil
    if not path then return false end
    local best
    for ov, serial in pairs(seen) do
        if ov.path == path and ov.dimen then
            local d = ov.dimen
            local dist = 0
            if pos then
                local dx = math.max(d.x - pos.x, 0, pos.x - (d.x + d.w))
                local dy = math.max(d.y - pos.y, 0, pos.y - (d.y + d.h))
                dist = dx * dx + dy * dy
            end
            if not best or dist < best.dist or (dist == best.dist and serial > best.serial) then
                best = { ov = ov, dist = dist, serial = serial }
            end
        end
    end
    if best then
        opening_target = best.ov
        UIManager:setDirty(screen or "all", "ui", best.ov.dimen)
        UIManager:forceRePaint()
        return true
    end
    return false
end

-- The overlays of a `group` are not on the screen any more: whoever drew them draws something else
-- there now. (Until the memory is cleaned they would still be found, and get a pill nobody sees.)
function CoverBadge.forget(group)
    for ov in pairs(seen) do
        if ov.group == group then seen[ov] = nil end
    end
end

-- The screen area of the cover that shows the "Opening" pill, or nil.
function CoverBadge.openingRegion()
    return opening_target and opening_target.dimen or nil
end

-- Takes the pill away. With `refresh`, the cover is repainted too (use it
-- when the screen is still visible, for example when the book failed to open).
function CoverBadge.clearOpening(screen, refresh)
    local target = opening_target
    opening_path, opening_target = nil, nil
    if refresh and target and target.dimen then
        UIManager:setDirty(screen or "all", "ui", target.dimen)
    end
end

-- "Opening" on a cover: a black bar along the foot of the cover, as wide as
-- the cover and flush with its edges, with a straight top and the two bottom
-- corners rounded like the cover's own, so it looks like part of the cover.
-- On a small cover the text gets smaller to fit.
function CoverBadge.Overlay:paintOpening(bb, x, y)
    local r = self.rect
    if not self.opening_pill then
        self.opening_pill = CoverBadge.pill(_("Opening"), nil, r.w - 2 * CoverBadge.inset(), 13)
    end
    if self.opening_pill.label:getSize().w > r.w then       -- (a very narrow cover has no room for the word)
        self.opening_pill:free()
        self.opening_pill = CoverBadge.pill("…", nil, nil, 13)
    end
    local label = self.opening_pill.label
    local ts = label:getSize()
    local bar_h = ts.h + 2 * Screen:scaleBySize(5)
    local bx, by = x + r.x, y + r.y + r.h - bar_h
    local radius = Rounded.enabled() and Rounded.radiusFor(r.w, r.h) or 0
    local ok = pcall(Rounded.fillBottomBar, bb, bx, by, r.w, bar_h, radius, BLACK)
    if not ok then bb:paintRect(bx, by, r.w, bar_h, BLACK) end
    label:paintTo(bb, bx + math.floor((r.w - ts.w) / 2), by + math.floor((bar_h - ts.h) / 2))
end

function CoverBadge.Overlay:getSize() return Geom:new{ w = self.w, h = self.h } end

function CoverBadge.Overlay:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self.w, h = self.h }
    local r, inset = self.rect, CoverBadge.inset()
    paint_count = paint_count + 1
    seen[self] = paint_count
    if opening_target and self == opening_target then
        -- the pill takes the place of the square
        self:paintOpening(bb, x, y)
        return
    end
    if self.more then
        local s = self.more_size
        self.more:paintTo(bb, x + r.x + r.w - s - inset, y + r.y + r.h - s - inset)
    end
end

function CoverBadge.Overlay:free()
    if self.opening_pill then self.opening_pill:free() end
    seen[self] = nil
end

return CoverBadge
