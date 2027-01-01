-- lumina/ui/folder_card.lua — Lumina
-- The picture "Card" of a group of books, after the collections of a Kindle: the cover of its first book, with two sheets of
-- paper that peek out behind it. With no cover, light grey and the icon of what it is.
--
-- It is the picture beside a text (a row of a list, a card that has its own words): it says nothing by itself. In a grid there is
-- the same with a foot under the cover, see group_foot.lua.
--
-- It has an outline all round, always (whatever the cover outline setting says), or a light cover would melt into the sheets. Its
-- corners, and those of the sheets, follow Settings > Books and covers > Fine tuning > Corners.
--
-- Only ONE cover is used (a folder can hold many books, and decoding a lot of them for one page would make the Library slow). The
-- bitmap is made when painting and released right after, as mosaic_cover.lua does, so rows thrown away by quick tab changes leave
-- nothing behind.
--
--   FolderCard.build(file, w, h, opts)
--     file   path of the first book, or nil
--     opts   icon    "folder" (default), "book-marked" (collections)...: shown when there is no cover
--            above   true: the card itself is w x h, as tall as the cover of a book beside it, and the
--                    sheets peek out over it (the caller leaves ABOVE_DP of air there); else they
--                    are inside w x h
--   FolderCard.paintSheets(bb, x, y, w, r)   the sheets of a card whose corner is at (x, y), painted before it

local Blitbuffer      = require("ffi/blitbuffer")
local Device          = require("device")
local Geom            = require("ui/geometry")
local Widget          = require("ui/widget/widget")
local LuminaWidgets   = require("lumina.ui.widgets")
local MosaicCover     = require("lumina.ui.mosaic_cover")
local OptionSheet     = require("lumina.ui.option_sheet")
local Rounded         = require("lumina.ui.rounded")

local Screen = Device.screen

local C_BODY = Blitbuffer.Color8(0xDD)   -- the body when there is no cover
local STEP_DP = 3                        -- how far each sheet peeks out

local function U(n) return Screen:scaleBySize(n) end

local M = { ABOVE_DP = 2 * STEP_DP }

-- The two sheets: the farther one narrower. Drawn BEFORE the card's corners are saved, so where the card's corner is cut they
-- show through.
function M.paintSheets(bb, x, y, w, r)
    local dark, white, lw, step = LuminaWidgets.outlineColor(), Blitbuffer.COLOR_WHITE, LuminaWidgets.boxLine(), U(STEP_DP)
    local sheets = {
        { inset = math.floor(w * 0.10), top = y - 2 * step },
        { inset = math.floor(w * 0.05), top = y - step },
    }
    for _i, s in ipairs(sheets) do
        local sx, sw = x + s.inset, w - 2 * s.inset
        local sh = (y - s.top) + 2 * r + U(2)      -- tucked behind the card
        if r > 0 then
            local radius = math.min(r, math.floor(sw / 2))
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

local FolderCard = Widget:extend{ w = 0, h = 0, file = nil, icon_name = nil, above = nil }

function FolderCard:init()
    self.lw = LuminaWidgets.boxLine()                    -- the outline, always there
    self.card_y = self.above and 0 or 2 * U(STEP_DP)     -- where the card starts, and how tall it is
    self.card_h = self.h - self.card_y
    self.rounded = Rounded.enabled()
end

function FolderCard:getSize()
    return Geom:new{ w = self.w, h = self.h }
end

function FolderCard:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self.w, h = self.h }
    local w, lw = self.w, self.lw
    local dark = LuminaWidgets.outlineColor()
    local rounded = self.rounded

    local cy, ch = y + self.card_y, self.card_h      -- the card itself
    local r = rounded and Rounded.radiusFor(w, ch) or 0

    M.paintSheets(bb, x, cy, w, r)
    Rounded.shade(bb, x, cy, w, ch, r)
    local snap = rounded and Rounded.snapCorners(bb, x, cy, w, ch, r) or nil

    local bm = (not self.freed) and (MosaicCover.tileBitmap(self.file, w, ch) or MosaicCover.drawnTile(self.file, w, ch, ch)) or nil
    if bm then
        pcall(function() bb:blitFrom(bm, x, cy, 0, 0, w, ch) end)
        pcall(function() bm:free() end)
    else
        bb:paintRect(x, cy, w, ch, C_BODY)
        if not self.freed then      -- no book, or its cover is not known (yet)
            local s = math.floor(w * 0.36)
            self.big_icon = self.big_icon
                or OptionSheet.iconWidget(self.icon_name or "folder", s, Blitbuffer.COLOR_BLACK)
            self.big_icon:paintTo(bb, x + math.floor((w - s) / 2), cy + math.floor((ch - s) / 2))
        end
    end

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
    if self.big_icon then pcall(function() self.big_icon:free() end) end
end

function M.build(file, w, h, opts)
    opts = opts or {}
    return FolderCard:new{ w = w, h = h, file = file, icon_name = opts.icon, above = opts.above }
end

return M
