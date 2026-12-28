-- lumina/ui/mosaic_cover.lua — Lumina
-- The picture of an author / series / genre in the Library, and of any group of
-- books when it is chosen (see group_card.lua, which asks for it): ONE
-- cover-shaped box (the caller gives it a book's proportion) with a mosaic of
-- up to three covers inside, as Google Play Books shows its collections: the
-- first book big on the left, the second and the third stacked on the right.
-- With only two books the second fills the whole right column.
--
-- There are two more pictures:
--
--   pile    the first cover whole, and the edges of the next two behind it
--   four    the first four covers, two by two (with fewer books, the mosaic: empty places would look like books
--           that have no cover)
--
--   MosaicCover.build(look, files, w, h)   look: "mosaic", "pile" or "four"; files: 2 paths or more (a book's cover each)
--
-- Every tile is a cover scaled and cropped from the middle to fill its slot.
-- A book that has no picture (or none yet: the page redraws when it is
-- extracted) has the drawn one, as everywhere else, made for that slot so that
-- its title is not cut. The box has the same outline and rounded corners as
-- a cover (Settings > Lists and groups), so it sits among them like one more cover.

local Blitbuffer    = require("ffi/blitbuffer")
local Device        = require("device")
local Geom          = require("ui/geometry")
local Widget        = require("ui/widget/widget")
local LuminaCovers  = require("lumina.data.covers")
local LuminaPrefs   = require("lumina.data.prefs")
local Pictures      = require("lumina.ui.pictures")
local LuminaWidgets = require("lumina.ui.widgets")
local Rounded       = require("lumina.ui.rounded")

local Screen = Device.screen

local COVER_RATIO = 1.5            -- height / width of a book cover
local BIG = 0.62                   -- width of the big tile, of the box's
local C_TILE = Blitbuffer.Color8(0xDD)

-- The cover of `file` scaled and cropped (from the middle) to exactly tw x th,
-- or nil when the book has no cover (yet).
local function tileBitmap(file, tw, th)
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
        cy = math.floor((sh - ch) / 2)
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

local MosaicCover = Widget:extend{ w = 0, h = 0, files = nil, line = 0, four = nil }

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
    if files[3] then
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

function MosaicCover:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self.w, h = self.h }
    local rounded = Rounded.enabled()
    local r = Rounded.radiusFor(self.w, self.h)
    Rounded.shade(bb, x, y, self.w, self.h, rounded and r or 0)
    -- the grey of the corners is kept before painting, to put back what lies outside the arc
    local snap = rounded and Rounded.snapCorners(bb, x, y, self.w, self.h, r) or nil
    bb:paintRect(x, y, self.w, self.h, Blitbuffer.COLOR_WHITE)   -- the gaps between tiles
    if not self.freed then
        for _i, t in ipairs(self.tiles) do
            local bm = tileBitmap(t.file, t.w, t.h) or drawnTile(t.file, t.w, t.h)
            if bm then
                pcall(function() bb:blitFrom(bm, x + t.x, y + t.y, 0, 0, t.w, t.h) end)
                pcall(function() bm:free() end)
            else
                bb:paintRect(x + t.x, y + t.y, t.w, t.h, C_TILE)
            end
        end
    end
    -- (with round corners the thin outline is only the white one between the covers)
    if self.line > 0 and (not rounded or LuminaPrefs.outlineLook() == "thick") then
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

-- The pile: every cover a little higher and more to the right than the one over it, all on the same foot. It is as
-- large with two books as with three, so the first covers of a page are all of one size.
local STEP_X, STEP_Y = 0.10, 0.065         -- of the width and of the height

local function drawPile(files, w, h, spread)
    local bb = Pictures.canvas(w + spread, h + spread)
    local dx, dy = math.floor(w * STEP_X + 0.5), math.floor(h * STEP_Y + 0.5)
    local cw, ch = w - 2 * dx, h - 2 * dy
    local r = Rounded.enabled() and Rounded.radiusFor(cw, ch) or 0
    local air = math.max(1, Screen:scaleBySize(1.5))          -- a white edge, to tell a dark cover from the next
    for i = math.min(3, #files), 1, -1 do
        local x, y = (i - 1) * dx, (3 - i) * dy
        if files[i + 1] and i < 3 then
            bb:paintRoundedRect(x, y - air, cw + air, ch + air, Blitbuffer.COLOR_WHITE, r > 0 and r + air or 0)
        end
        local cover = Rounded.cover(files[i], cw, ch, { fill = true })
        cover:paintTo(bb, x, y)
        if cover.free then cover:free() end
    end
    return bb
end

local Pile = Widget:extend{ w = 0, h = 0, files = nil }

function Pile:getSize() return Geom:new{ w = self.w, h = self.h } end

function Pile:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self.w, h = self.h }
    if self.freed then return end          -- a repaint still waiting for a row that was thrown away
    local files, w, h = self.files, self.w, self.h
    local spread = Rounded.shadeSize(w, h)        -- (the shadow goes out of it)
    local pic = Pictures.get(table.concat({ "pile", w, h }, "|"), files, function() return drawPile(files, w, h, spread) end)
    if pic then bb:blitFrom(pic, x, y, 0, 0, w + spread, h + spread) end
end

function Pile:free() self.freed = true end

local M = {}

-- (also used by folder_card.lua for the folder's one cover)
M.tileBitmap, M.drawnTile = tileBitmap, drawnTile

function M.build(look, files, w, h, opts)
    if look == "pile" then return Pile:new{ w = w, h = h, files = { files[1], files[2], files[3] } } end
    return MosaicCover:new{
        w = w, h = h, files = files, line = LuminaWidgets.outlineWidth(opts, w), four = look == "four" and files[4] ~= nil,
    }
end

return M
