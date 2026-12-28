-- lumina/ui/rounded.lua — Lumina
-- Rounded corners and the shadow of the covers. The options live in Settings >
-- Covers. The corners are rounded by default; off means every cover
-- keeps square corners. The shadow is on by default.
--
--   Rounded.enabled()             whether the corners are rounded
--   Rounded.radiusFor(w, h)       how much, for a cover of that size
--   Rounded.boxRadius()           the same for the box and the case of a series
--   Rounded.wrap(child, line)      the same around a picture that is there already
--   Rounded.cover(file, w, h, o)  LuminaWidgets.makeCover, with the corners
--                                 rounded when the setting is on
--   Rounded.shade(bb, x, y, w, h, r)   the shadow of a cover that is about to be
--                                 painted there; nothing when it is off
--   Rounded.shadow(w, h, foot)    the same as a widget, for a cover that fills the left of a block
--   Rounded.shadeSize(w, h)       how far it goes out of the cover, to the right and down; 0 when it is off
--   Rounded.card(bb, picture, x, y, w, h, r, line)   a finished picture (a pile, a case),
--                                 with its shadow and its corners cut
--   Rounded.snapCorners(...)      }  the two halves of the corner clipping,
--   Rounded.finish(...)           }  for code that paints a cover itself
--
-- The covers of the Home reading row are clipped by home.lua itself (it
-- clips the row, with Rounded.finish); this module covers everything else:
-- the library shelf, folder stacks and the list thumbnails.
--
-- How a corner is cut: the grey of the pixels of the four r x r corners of the
-- background is saved BEFORE the cover is painted, and AFTER it the pixels
-- outside the arc are put back (the shape of the scrubber's
-- _snapCorners/_restoreCorners). So
-- whatever was there shows through the corner (the second book of a stack, a
-- wallpaper) instead of a white square, and no pixel of the cover can stay
-- outside the outline: the same arc cuts the cover and draws the outline.
--
-- The outline's thickness comes from LuminaWidgets.outlineWidth(): 0 when the
-- "cover outline" option is off, and then the corners are cut with no line.
--
-- The arc is anti-aliased: each pixel on the edge takes a grey that is the mix
-- of what is outside, the outline and the cover, by how much of the pixel lies
-- in each. A stair-step arc looked rough on a Kindle's fine screen. If the
-- smoothing ever fails it turns itself off and the plain cut is used.

local Blitbuffer = require("ffi/blitbuffer")
local Device     = require("device")
local Geom       = require("ui/geometry")
local Widget     = require("ui/widget/widget")
local LuminaPrefs   = require("lumina.data.prefs")
local LuminaWidgets = require("lumina.ui.widgets")

local Screen = Device.screen
local WHITE = Blitbuffer.COLOR_WHITE

local M = {}

function M.enabled()
    return LuminaPrefs.cornerLook() ~= "off"
end

-- By how round they are: dp, and the most it can be of the smaller side of the cover (a list
-- thumbnail, where a big radius turns the cover into a blob). `box`: dp for the box of a group.
local RADIUS = {
    little = { 4, 0.04, box = 2 },
    middle = { 10, 0.09, box = 5 },
    much   = { 24, 0.20, box = 12 },
}

local function radii() return RADIUS[LuminaPrefs.choice("corner_look")] end

function M.radiusFor(w, h)
    local look = radii()
    local cap = math.floor(math.min(w, h) * look[2])
    return math.max(3, math.min(Screen:scaleBySize(look[1]), cap))
end

function M.boxRadius() return Screen:scaleBySize(radii().box) end

local function clampRadius(w, h, r)
    return math.max(0, math.min(r or 0, math.floor(w / 2), math.floor(h / 2)))
end

-- How many pixels of row `j` (0 = the edge) of an r x r corner lie outside
-- the arc.
local function outsideInset(j, r)
    if r <= 0 or j < 0 or j >= r then return 0 end
    local d = r - j - 0.5
    return r - math.ceil(math.sqrt(r * r - d * d))
end

-- ── Coverage of the corner pixels ───────────────────────────────────────────
local cov_cache = {}

-- For the top-left r x r corner: how much of each pixel lies inside the circle
-- of radius R centred on (r, r), from a 4 x 4 grid of samples. Row-major,
-- 1-based: t[j * r + i + 1] for the pixel in column i, row j.
local function circleCoverage(r, R)
    local t, N = {}, 4
    for j = 0, r - 1 do
        for i = 0, r - 1 do
            local n = 0
            for b = 0, N - 1 do
                local py = j + (b + 0.5) / N - r
                for a = 0, N - 1 do
                    local px = i + (a + 0.5) / N - r
                    if px * px + py * py <= R * R then n = n + 1 end
                end
            end
            t[j * r + i + 1] = n / (N * N)
        end
    end
    return t
end

-- The coverage of the outer arc (radius r) and of the inner one (radius r - t,
-- the edge of the outline), kept for each pair.
local function coverageTables(r, t)
    local key = r * 64 + t
    local c = cov_cache[key]
    if not c then
        c = { out = circleCoverage(r, r) }
        if t > 0 and r - t >= 1 then c.inn = circleCoverage(r, r - t) end
        -- in each row, how many pixels from the edge there are to look at: the others are inside the cover
        c.reach = {}
        for j = 0, r - 1 do
            local n = r
            while n > 0 do
                local k = j * r + n
                local ci = t > 0 and (c.inn and c.inn[k] or 0) or c.out[k]
                if c.out[k] < 1 or ci < 1 then break end
                n = n - 1
            end
            c.reach[j] = n
        end
        cov_cache[key] = c
    end
    return c
end

-- The grey (0-255) of a pixel as getPixel gives it.
local function gray(color) return color:getColor8().a end

-- bb:getPixel / bb:setPixel do NOT check bounds: a pixel outside the buffer
-- reads or writes whatever memory lies there. A cover that is painted partly
-- outside its buffer (cut by a clip, scrolled off the page) must therefore
-- skip those pixels, or it corrupts memory and crashes KOReader natively.
local function inside(bb, px, py)
    return px >= 0 and py >= 0 and px < bb:getWidth() and py < bb:getHeight()
end
local function getPx(bb, px, py)
    if not inside(bb, px, py) then return nil end
    return bb:getPixel(px, py)
end
local function setPx(bb, px, py, color)
    if inside(bb, px, py) then bb:setPixel(px, py, color) end
end

-- All the pixel work below reads with bb:getPixel and writes with bb:setPixel
-- on the same buffer, and takes the outline's and the bar's grey from pixels
-- that were painted there. Whatever the screen does to colours (night mode
-- inverts them), a value read from it and written back to it comes out the
-- same, so the corners are right in day and in night mode. (A copy of the
-- corners in a buffer of its own holds them the other way round in night mode.)

-- Saves the grey of the four r x r corners of the rect x, y, w, h, only where
-- the arc cuts: the pixels it does not cover completely. Call it before
-- painting. Each corner is a table like circleCoverage's.
function M.snapCorners(bb, x, y, w, h, r)
    r = clampRadius(w, h, r)
    if r < 2 then return nil end
    local ok, snap = pcall(function()
        local tables = coverageTables(r, 0)
        local out, reach = tables.out, tables.reach
        -- px, py: where the corner starts on the screen; flip_x / flip_y: it is
        -- the mirror image of the top-left one `out` is made for.
        local function patch(px, py, flip_x, flip_y)
            local t = {}
            for j = 0, r - 1 do
                local cj = flip_y and (r - 1 - j) or j
                local near = reach[cj]
                for i = flip_x and r - near or 0, flip_x and r - 1 or near - 1 do
                    local ci = flip_x and (r - 1 - i) or i
                    if out[cj * r + ci + 1] < 1 then
                        local pc = getPx(bb, px + i, py + j)
                        if pc then t[j * r + i + 1] = gray(pc) end
                    end
                end
            end
            return t
        end
        return { r = r,
                 tl = patch(x, y, false, false), tr = patch(x + w - r, y, true, false),
                 bl = patch(x, y + h - r, false, true), br = patch(x + w - r, y + h - r, true, true) }
    end)
    return ok and snap or nil
end

-- Cuts the corners of the rect after it was painted: each pixel outside the
-- arc goes back to what `snap` saved (or to `fill`, white by default, when
-- there is no snapshot), the pixels on the arc get a grey that is the mix of
-- what is outside, the outline and the cover by how much of the pixel lies in
-- each, and the outline follows the arc. `line` is the outline's thickness, 0
-- for none. Only the corners are touched: the straight sides are the cover's
-- own frame.
local function finishCorners(bb, x, y, w, h, r, line, snap, fill)
    local t = math.max(0, math.min(line or 0, r - 1))
    local cov = coverageTables(r, t)
    local fill_g
    if not snap then
        fill = fill or WHITE
        fill_g = gray(fill)
        if r >= 4 then
            -- the grey that `fill` has when read back: the corner pixel is outside the arc
            bb:paintRect(x, y, 1, 1, fill)
            local fc = getPx(bb, x, y)
            if fc then fill_g = gray(fc) end
        end
    end
    -- the outline's grey: a pixel of the cover's own frame, on the top side
    local line_g = 0
    if t > 0 then
        line_g = gray(LuminaWidgets.outlineColor())
        local lc = getPx(bb, x + math.floor(w / 2), y)
        if lc then line_g = gray(lc) end
    end
    -- One pixel (i, j) of the top-left corner, mirrored to a corner: bx, by is
    -- where it is on `bb`, `sn`, ki the saved corner and the index in it.
    local buf_w, buf_h = bb:getWidth(), bb:getHeight()
    local function px(i, j, bx, by, sn, ki)
        -- a corner that lies outside the buffer is not touched
        if bx < 0 or by < 0 or bx >= buf_w or by >= buf_h then return end
        local k = j * r + i + 1
        local co = cov.out[k]
        local ci = (t > 0) and (cov.inn and cov.inn[k] or 0) or co
        if co >= 1 and ci >= 1 then return end            -- inside the cover
        -- what was outside the arc (only saved where the arc cuts the pixel)
        local out_g = (co < 1) and (sn and sn[ki] or fill_g) or 0
        if co <= 0 then                                   -- outside the arc
            bb:setPixel(bx, by, Blitbuffer.Color8(out_g))
            return
        end
        local in_g = (ci > 0) and gray(bb:getPixel(bx, by)) or 0
        local v = (1 - co) * out_g + (co - ci) * line_g + ci * in_g
        bb:setPixel(bx, by, Blitbuffer.Color8(math.floor(v + 0.5)))
    end
    for j = 0, r - 1 do
        for i = 0, cov.reach[j] - 1 do
            px(i, j, x + i, y + j, snap and snap.tl, j * r + i + 1)
            px(i, j, x + w - 1 - i, y + j, snap and snap.tr, j * r + (r - 1 - i) + 1)
            px(i, j, x + i, y + h - 1 - j, snap and snap.bl, (r - 1 - j) * r + i + 1)
            px(i, j, x + w - 1 - i, y + h - 1 - j, snap and snap.br, (r - 1 - j) * r + (r - 1 - i) + 1)
        end
    end
end

-- The same cut with whole pixels: no mixing of greys. The fallback if the
-- smoothing ever fails here.
local function finishHard(bb, x, y, w, h, r, line, snap, fill)
    fill = fill or WHITE
    for j = 0, r - 1 do
        local o = outsideInset(j, r)
        for i = 0, o - 1 do
            local function put(bx, by, sn, ki)
                if sn and sn[ki] then
                    setPx(bb, bx, by, Blitbuffer.Color8(sn[ki]))
                else
                    bb:paintRect(bx, by, 1, 1, fill)
                end
            end
            put(x + i, y + j, snap and snap.tl, j * r + i + 1)
            put(x + w - 1 - i, y + j, snap and snap.tr, j * r + (r - 1 - i) + 1)
            put(x + i, y + h - 1 - j, snap and snap.bl, (r - 1 - j) * r + i + 1)
            put(x + w - 1 - i, y + h - 1 - j, snap and snap.br, (r - 1 - j) * r + (r - 1 - i) + 1)
        end
    end
    if (line or 0) <= 0 then return end
    -- The outline: what lies between the outer arc (radius r) and an inner
    -- arc (radius r - line) in each row of the corner.
    local t = math.min(line, r - 1)
    local ri, color = r - t, LuminaWidgets.outlineColor()
    for j = 0, r - 1 do
        local o = outsideInset(j, r)
        local inner
        if j < t then
            inner = r                                   -- the straight top/bottom side
        elseif ri >= 2 then
            inner = t + outsideInset(j - t, ri)
        else
            inner = t
        end
        if inner <= o then inner = o + 1 end
        local span = inner - o
        bb:paintRect(x + o, y + j, span, 1, color)
        bb:paintRect(x + w - inner, y + j, span, 1, color)
        bb:paintRect(x + o, y + h - 1 - j, span, 1, color)
        bb:paintRect(x + w - inner, y + h - 1 - j, span, 1, color)
    end
end

local aa_ok = true

function M.finish(bb, x, y, w, h, r, line, snap, fill)
    r = snap and snap.r or clampRadius(w, h, r)
    if r < 2 then return end
    if aa_ok then
        local ok = pcall(finishCorners, bb, x, y, w, h, r, line, snap, fill)
        if ok then return end
        aa_ok = false  -- the smoothing does not work here: whole pixels from now on
    end
    finishHard(bb, x, y, w, h, r, line, snap, fill)
end

-- ── The shadow ──────────────────────────────────────────────────────────────
-- Two flat greys with sharp edges, and nothing blurred: a dark band beside the cover, as if it were how thick the book is, and
-- a light one past it. It is the shape of the cover pulled to the right and down. It goes SPREAD dp to the right (less on a
-- small cover: PART of its smaller side), and only DROP of that down: a book stands on its shelf, and a deeper shadow would
-- fill the board up to its dark front, or touch the name written under the cover. NEAR is how much of it the dark band takes.
-- It darkens what is there already, so it has to be painted once, before the cover. Its three corners are small pictures, the
-- same for all the covers with that radius; between them there are only lines.
local SPREAD, PART, DROP, NEAR = 6, 0.05, 0.6, 0.42
local DARK, LIGHT, AT_NIGHT = 0.62, 0.27, 0.6
local shade_corners = {}

local function part(n, of) return math.max(1, math.floor(n * of + 0.5)) end

-- How far it goes out of the cover: to the right, and down.
function M.shadeSize(w, h)
    if LuminaPrefs.get("cover_shadow") ~= true then return 0, 0 end
    local n = math.max(3, math.min(Screen:scaleBySize(SPREAD), math.floor(math.min(w, h) * PART)))
    return n, math.max(2, part(n, DROP))
end

-- Whether a point is in the corner of a cover of radius r pulled by a, b. The point is told from the middle of the corner's
-- arc. inSide: the corner at the top right (the one at the left of the foot is the same, with x and y changed over). inFoot: the one at the right of the foot.
local function inSide(x, y, r, a, b)
    if x <= a and y * a >= x * b or x <= a + r and y >= b then return true end
    local t = math.max(0, math.min(1, (x * a + y * b) / (a * a + b * b)))
    local dx, dy = x - t * a, y - t * b
    return dx * dx + dy * dy <= r * r
end

local function inFoot(x, y, r, a, b)
    local dx, dy = math.max(0, x - a), math.max(0, y - b)
    return dx * dx + dy * dy <= r * r
end

-- The picture of a corner, (r + n) x (r + d); cx, cy: where the middle of its arc is.
local function shadeCorner(cx, cy, r, n, d, dim, covers)
    local GRID = 4
    local a, b = part(n, NEAR), part(d, NEAR)
    local bb = Blitbuffer.new(r + n, r + d, Blitbuffer.TYPE_BB8A)
    for py = 0, r + d - 1 do
        for px = 0, r + n - 1 do
            local sum = 0
            for j = 0, GRID - 1 do
                for i = 0, GRID - 1 do
                    local x, y = px + (i + 0.5) / GRID - cx, py + (j + 0.5) / GRID - cy
                    if covers(x, y, r, a, b) then sum = sum + DARK elseif covers(x, y, r, n, d) then sum = sum + LIGHT end
                end
            end
            bb:setPixel(px, py, Blitbuffer.Color8A(0, math.floor(255 * dim * sum / (GRID * GRID) + 0.5)))
        end
    end
    return bb
end

local function shadeCorners(r, n, d, dim)
    local key = table.concat({ r, n, d, dim }, "|")
    local c = shade_corners[key]
    if not c then
        c = {      -- (they go under the cover too: there they do not show)
            tr = shadeCorner(0, r, r, n, d, dim, inSide),
            br = shadeCorner(0, 0, r, n, d, dim, inFoot),
            bl = shadeCorner(r, 0, r, n, d, dim, function(x, y, r_, a, b) return inSide(y, x, r_, b, a) end),
        }
        shade_corners[key] = c
    end
    return c
end

-- (`foot`: how round the corner at the left of its foot is, when it is not like the others)
function M.shade(bb, x, y, w, h, r, foot)
    local n, d = M.shadeSize(w, h)
    if n == 0 then return end
    r = clampRadius(w, h, r)
    local left = foot or r
    local dim = Screen.night_mode and AT_NIGHT or 1
    if w < r + left + n or h < r + math.max(r, left) + d then return end       -- (no cover is that small)
    pcall(function()
        local c = shadeCorners(r, n, d, dim)
        local function corner(pic, px, py) bb:alphablitFrom(pic, px, py, 0, 0, pic:getWidth(), pic:getHeight()) end
        corner(c.tr, x + w - r, y)
        corner(c.br, x + w - r, y + h - r)
        corner(shadeCorners(left, n, d, dim).bl, x, y + h - left)
        local a, b = part(n, NEAR), part(d, NEAR)
        for i = 0, n - 1 do bb:darkenRect(x + w + i, y + r + d, 1, h - 2 * r - d, (i < a and DARK or LIGHT) * dim) end
        for i = 0, d - 1 do bb:darkenRect(x + left + n, y + h + i, w - r - left - n, 1, (i < b and DARK or LIGHT) * dim) end
    end)
end

-- The shadow alone, for a cover that fills the left of a block (its right corners are straight, and the one at the left of its
-- foot is as round as the block) and is painted right after it.
local Shadow = Widget:extend{ w = 0, h = 0, foot = 0 }

function Shadow:getSize() return Geom:new{ w = self.w, h = self.h } end

function Shadow:paintTo(bb, x, y) M.shade(bb, x, y, self.w, self.h, 0, self.foot) end

function M.shadow(w, h, foot) return Shadow:new{ w = w, h = h, foot = foot } end

function M.card(bb, picture, x, y, w, h, r, line)
    M.shade(bb, x, y, w, h, r)
    local snap = r > 0 and M.snapCorners(bb, x, y, w, h, r) or nil
    bb:blitFrom(picture, x, y, 0, 0, w, h)
    if r > 0 then M.finish(bb, x, y, w, h, r, line, snap) end
end

-- A cover drawn with its shadow and its corners rounded. Same size as the cover inside.
local RoundedCover = Widget:extend{ child = nil, line = 0 }

function RoundedCover:getSize()
    return self.child:getSize()
end

function RoundedCover:paintTo(bb, x, y)
    local sz = self.child:getSize()
    self.dimen = Geom:new{ x = x, y = y, w = sz.w, h = sz.h }
    local r = M.enabled() and M.radiusFor(sz.w, sz.h) or 0
    M.shade(bb, x, y, sz.w, sz.h, r)
    if r == 0 then return self.child:paintTo(bb, x, y) end
    local snap = M.snapCorners(bb, x, y, sz.w, sz.h, r)
    self.child:paintTo(bb, x, y)
    M.finish(bb, x, y, sz.w, sz.h, r, self.line, snap)
end

function RoundedCover:free()
    if self.child and self.child.free then self.child:free() end
end

function M.cover(file, w, h, opts)
    return M.wrap(LuminaWidgets.makeCover(file, w, h, opts), LuminaWidgets.outlineWidth(opts, w))
end

-- The same for a picture that is a widget already; `line` is the width of its outline.
function M.wrap(child, line)
    if not M.enabled() and LuminaPrefs.get("cover_shadow") ~= true then return child end
    return RoundedCover:new{ child = child, line = line or 0 }
end

return M
