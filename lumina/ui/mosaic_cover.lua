-- lumina/ui/mosaic_cover.lua — Lumina
-- The picture of any group of books when it is chosen (see group_card.lua, which asks for it): ONE
-- cover-shaped box (the caller gives it a book's proportion) with its first covers inside:
--
--   mosaic  up to three, as Google Play Books shows its collections: the first book big on the left, the second
--           and the third stacked on the right. With only two books the second fills the whole right column
--   four    the first four, two by two (with fewer books, the mosaic: empty places would look like books
--           that have no cover)
--
--   MosaicCover.build(look, files, w, h)   files: 2 paths or more (a book's cover each)
--   MosaicCover.paint(bb, look, files, x, y, w, h)   only the covers, there and now, with no outline, corners nor shadow: for a
--                                          card that has more than them (group_foot.lua). Any other look, or one book: its cover.
--                                          They are cut only at the bottom: that place is short, and a title is mostly at the top
--
-- Every tile is a cover scaled and cropped from the middle to fill its slot.
-- A book that has no picture (or none yet: the page redraws when it is
-- extracted) has the drawn one, as everywhere else, made for that slot so that
-- its title is not cut. The box has the same outline and rounded corners as
-- a cover (Settings > Covers and groups), so it sits among them like one more cover.

local Blitbuffer    = require("ffi/blitbuffer")
local Device        = require("device")
local Geom          = require("ui/geometry")
local Widget        = require("ui/widget/widget")
local LuminaCovers  = require("lumina.data.covers")
local LuminaWidgets = require("lumina.ui.widgets")
local Rounded       = require("lumina.ui.rounded")

local Screen = Device.screen

local COVER_RATIO = 1.5            -- height / width of a book cover
local BIG = 0.62                   -- width of the big tile, of the box's
local C_TILE = Blitbuffer.Color8(0xDD)

-- The cover of `file` scaled and cropped (from the middle) to exactly tw x th,
-- or nil when the book has no cover (yet). from_top: what is too tall is cut at the bottom.
local function tileBitmap(file, tw, th, from_top)
    if not file or tw < 1 or th < 1 then return nil end
    -- ask for a bitmap big enough to fill the slot, not just to fit in it
    local need_w = math.max(tw, math.ceil(th / COVER_RATIO))
    local need_h = math.ceil(need_w * COVER_RATIO)
    local src = LuminaCovers.get(file, need_w, need_h)
    if not src then return nil end
    local sw, sh = src:getWidth(), src:getHeight()
    local want = tw / th
    local cx, cy, cw, ch = 0, 0, sw, sh
    if sw / sh > want then
        cw = math.max(1, math.floor(sh * want + 0.5))
        cx = math.floor((sw - cw) / 2)
    else
        ch = math.max(1, math.floor(sw / want + 0.5))
        cy = from_top and 0 or math.floor((sh - ch) / 2)
    end
    local ok_crop, crop = pcall(Blitbuffer.new, cw, ch, src:getType())
    if not ok_crop or not crop then return nil end
    local ok, out = pcall(function()
        crop:blitFrom(src, 0, 0, cx, cy, cw, ch)
        local scaled = crop:scale(tw, th)
        -- night mode inverts the screen: inverted here first, as ImageWidget does, a cover keeps its colours
        if Screen.night_mode then scaled:invertRect(0, 0, tw, th) end
        return scaled
    end)
    -- the crop is released whatever happened (its memory is not Lua's)
    pcall(function() crop:free() end)
    if ok and out then return out end
    return nil
end

-- The drawn cover of a book without a picture, tw x th, or nil when it could not be drawn. (A copy: the one of drawn_cover.lua
-- may be on show somewhere else)
-- seen: only this much of its height is seen, so it is drawn there.
local function drawnTile(file, tw, th, seen)
    if not file or tw < 1 or th < 1 then return nil end
    local ok, bm = pcall(function()
        local picture = LuminaWidgets.titlePicture(file, tw, seen or th)
        if not seen or seen == th then return picture:copy() end
        local whole = Blitbuffer.new(tw, th, picture:getType())
        whole:blitFrom(picture, 0, 0, 0, 0, tw, seen)
        return whole
    end)
    if not ok then return nil end
    if Screen.night_mode then bm:invertRect(0, 0, tw, th) end
    return bm
end

local MosaicCover = Widget:extend{ w = 0, h = 0, files = nil, line = 0, four = nil, alone = nil, from_top = nil }

function MosaicCover:init()
    local line = self.line
    local iw, ih = self.w - 2 * line, self.h - 2 * line
    local g = math.max(1, Screen:scaleBySize(2))   -- the light gap between tiles
    if self.four then
        local w1, h1 = math.floor((iw - g) / 2), math.floor((ih - g) / 2)
        self.tiles = {}
        for i = 1, 4 do
            local right, low = i % 2 == 0, i > 2
            self.tiles[i] = {
                x = line + (right and w1 + g or 0), w = right and iw - w1 - g or w1,
                y = line + (low and h1 + g or 0), h = low and ih - h1 - g or h1, file = self.files[i],
            }
        end
        return
    end
    local lw = math.floor((iw - g) * BIG)
    local rw = iw - lw - g
    local rx = line + lw + g
    local files = self.files
    local tiles = { { x = line, y = line, w = lw, h = ih, file = files[1] } }
    if self.alone or not files[2] then
        tiles[1].w = iw
    elseif files[3] then
        local h1 = math.floor((ih - g) / 2)
        tiles[2] = { x = rx, y = line, w = rw, h = h1, file = files[2] }
        tiles[3] = { x = rx, y = line + h1 + g, w = rw, h = ih - g - h1, file = files[3] }
    else
        tiles[2] = { x = rx, y = line, w = rw, h = ih, file = files[2] }
    end
    -- Only the layout is kept: the bitmaps are made when painting and released
    -- right after, so rows that are thrown away (quick tab changes) leave no
    -- bitmaps behind.
    self.tiles = tiles
end

function MosaicCover:getSize()
    return Geom:new{ w = self.w, h = self.h }
end

function MosaicCover:paintTiles(bb, x, y)
    bb:paintRect(x, y, self.w, self.h, Blitbuffer.COLOR_WHITE)   -- the gaps between tiles
    if self.freed then return end
    for _i, t in ipairs(self.tiles) do
        local bm = tileBitmap(t.file, t.w, t.h, self.from_top) or drawnTile(t.file, t.w, t.h)
        if bm then
            pcall(function() bb:blitFrom(bm, x + t.x, y + t.y, 0, 0, t.w, t.h) end)
            pcall(function() bm:free() end)
        else
            bb:paintRect(x + t.x, y + t.y, t.w, t.h, C_TILE)
        end
    end
end

function MosaicCover:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self.w, h = self.h }
    local rounded = Rounded.enabled()
    local r = Rounded.radiusFor(self.w, self.h)
    Rounded.shade(bb, x, y, self.w, self.h, rounded and r or 0)
    -- the grey of the corners is kept before painting, to put back what lies outside the arc
    local snap = rounded and Rounded.snapCorners(bb, x, y, self.w, self.h, r) or nil
    self:paintTiles(bb, x, y)
    if self.line > 0 then
        local c, l = LuminaWidgets.outlineColor(), self.line
        bb:paintRect(x, y, self.w, l, c)
        bb:paintRect(x, y + self.h - l, self.w, l, c)
        bb:paintRect(x, y, l, self.h, c)
        bb:paintRect(x + self.w - l, y, l, self.h, c)
    end
    if rounded then Rounded.finish(bb, x, y, self.w, self.h, r, self.line, snap) end
end

function MosaicCover:free()
    self.freed = true   -- a repaint still waiting for a discarded row draws only grey tiles
end

local M = {}

-- (also used by folder_card.lua for the folder's one cover)
M.tileBitmap, M.drawnTile = tileBitmap, drawnTile

function M.build(look, files, w, h, opts)
    return MosaicCover:new{
        w = w, h = h, files = files, line = LuminaWidgets.outlineWidth(opts, w), four = look == "four" and files[4] ~= nil,
    }
end

function M.paint(bb, look, files, x, y, w, h)
    MosaicCover:new{
        w = w, h = h, files = files, four = look == "four" and files[4] ~= nil, alone = look ~= "mosaic" and look ~= "four",
        from_top = true,
    }:paintTiles(bb, x, y)
end

return M
