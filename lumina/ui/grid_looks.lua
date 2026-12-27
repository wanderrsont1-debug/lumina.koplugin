-- lumina/ui/grid_looks.lua — Lumina
-- Other drawings for a page of books in grid view, on Home and in the Library. Each tab chooses its own with the adjust button
-- (LuminaPrefs.gridLook); "covers" is the usual grid, which each of the two screens draws by itself.
--
--   wall      covers side by side up to the edges of the screen, with square corners and nothing written
--   feature   the first book twice as large as the others, which go beside it and under it
--   cards     each book on a grey card: its cover, its title, its author and how far it is
--
-- How many books there are on a page comes from the drawing: "Covers per page" and "Name under the covers" (Settings) are for
-- the usual grid. A list of authors, series... is never drawn like this; a folder or the case of a series among the books is.
--
--   GridLooks.measure(look, w, h, left, right)   what fits in w x h, as a table for draw; m.n: how many on a page. left, right:
--                                                from there to the edges of the screen, for the wall. nil when there is no
--                                                room for it, or when it is the usual grid
--   GridLooks.draw(m, w, h, things, mark_size)   the page (a widget) and where each thing is in it ({ x, y, w, h })
--       things: a book   { file, title, author, pct, done, onhold, next, mark }     mark: the square of the selection mode
--               another  { tile = function(w, h, above), group }     its picture, and what GroupPage.card says of it

local Blitbuffer    = require("ffi/blitbuffer")
local Device        = require("device")
local LuminaPrefs   = require("lumina.data.prefs")
local CoverBadge    = require("lumina.ui.cover_badge")
local CoverProgress = require("lumina.ui.cover_progress")
local GroupPage     = require("lumina.ui.group_page")
local LuminaWidgets = require("lumina.ui.widgets")
local Pictures      = require("lumina.ui.pictures")
local ProgressTag   = require("lumina.ui.progress_tag")
local VolumeTitle   = require("lumina.ui.volume_title")

local Screen = Device.screen
local floor, ceil, max, min, abs = math.floor, math.ceil, math.max, math.min, math.abs
local function U(n) return Screen:scaleBySize(n) end

local RATIO = 1.5
local LOWEST = 1.3                            -- the shape of a cover of the wall: not lower than this
local TILE, TRACK = 0xEE, 0xBB
local TAG = 18                                -- dp, the line that tells how far a book is

local GridLooks = {}
local measure, draw = {}, {}

-- ── Pieces ──
-- The cover of a book, or the picture of what is not one. o.square: with square corners, and how far it is on its foot, as there
-- is nothing under it; o.above: the sheets of a folder may peek out over it.
local function picture(f, t, x, y, w, h, o)
    x, y, w, h = floor(x), floor(y), floor(w), floor(h)
    if t.tile then
        f.page:put(t.tile(w, h, o.above), x, y)
        return
    end
    local look = LuminaPrefs.progressLook()
    if o.square and look == "under" then look = "foot" end
    -- (in selection mode the corner of the cover is for the square)
    local state = (look == "foot" or look == "seal") and not t.mark and CoverProgress.state(t.pct, t.done, t.onhold, t.next) or nil
    local cover, seal = CoverProgress.cover(t.file, w, h, state, { look = look, square = o.square })
    f.page:put(cover, x, y)
    if t.mark or seal then
        f.page:put(CoverBadge.Overlay:new{
            w = w, h = h, rect = { x = 0, y = 0, w = w, h = h },
            more = t.mark or seal, more_size = t.mark and f.mark_size or CoverProgress.sealSize(),
        }, x, y)
    end
end

-- How far the book is, in words and with its bar, when that goes beside or under the covers.
local function tag(f, t, x, y, w, track)
    if t.tile or LuminaPrefs.progressLook() ~= "under" then return end
    local line = ProgressTag.make{ w = floor(w), h = U(TAG), pct = t.pct, done = t.done, onhold = t.onhold, next = t.next, track = track }
    if line then f.page:put(line, x, y) end
end

-- ── The wall ──
-- The columns and rows that cut the covers the least, with covers of about 135 dp: much smaller ones would be a page of stamps.
-- (that number is not halfway between two of the usual widths, or a few points more of height would change them all)
function measure.wall(w, h, left, right)
    local across, best = w + left + right, nil
    for cols = max(2, ceil(across / U(165))), max(2, floor(across / U(95))) do
        local cw = across / cols
        for rows = 1, max(1, floor(h / (cw * LOWEST))) do
            local ch, off = h / rows, nil
            if ch > cw * 1.65 then          -- (too tall: the page is not filled)
                ch = cw * RATIO
                off = 1 + 1 - rows * ch / h
            else
                off = abs(ch / cw / RATIO - 1) + 0.5 * abs(cw / U(135) - 1) + (ch < cw * LOWEST and 1 or 0)
            end
            if not best or off < best.off then best = { off = off, cols = cols, rows = rows, n = cols * rows, ch = ch } end
        end
    end
    best.left, best.across = left, across
    return best
end

function draw.wall(f, things, m)
    local line, places = max(1, U(1)), {}
    for i, t in ipairs(things) do
        local c, r = (i - 1) % m.cols, floor((i - 1) / m.cols)
        local x, y = floor(c * (m.across + line) / m.cols), floor(r * m.ch)
        local w, h = floor((c + 1) * (m.across + line) / m.cols) - line - x, floor((r + 1) * m.ch) - line - y
        picture(f, t, x - m.left, y, w, h, { square = true })
        places[i] = { x = x - m.left, y = y, w = w, h = h }
    end
    return places
end

-- ── The first one large ──
-- It takes the place of two columns and two rows. The rows are the ones that leave the others closest to 110 dp; where it is
-- the width that decides, as beside the index of the folders, as many as fit.
function measure.feature(w, h)
    local under = U(LuminaPrefs.progressLook() == "under" and TAG or 9) + U(5)
    local least, best = U(12), nil
    for rows = 2, 6 do
        local cw = (floor(h / rows) - under) / RATIO
        local cols = floor((w + least) / (cw + least))
        if cols < 3 then
            cols = 3
            cw = (w - 2 * least) / 3
        end
        cw = floor(cw)
        local off = abs(cw - U(110))
        if cw >= U(36) and (not best or off <= best.off) then
            best = { off = off, rows = rows, cols = cols, n = cols * rows - 3, cw = cw, ch = floor(cw * RATIO), under = under,
                gap = floor((w - cols * cw) / (cols - 1)) }
        end
    end
    return best
end

function draw.feature(f, things, m)
    local spots, places = {}, {}
    for r = 0, m.rows - 1 do
        for c = 0, m.cols - 1 do
            if r > 1 or c > 1 then spots[#spots + 1] = { c * (m.cw + m.gap), r * (m.ch + m.under) } end
        end
    end
    -- (a book before a folder: the card of a folder has nothing to show in that size)
    local first = 1
    for i, t in ipairs(things) do if not t.tile then first = i break end end
    local k = 0
    for i, t in ipairs(things) do
        local x, y, w, h = 0, 0, m.cw, m.ch
        if i == first then
            h = 2 * m.ch + m.under
            w = floor(min(2 * m.cw + m.gap, h / 1.46))
        else
            k = k + 1
            x, y = spots[k][1], spots[k][2]
        end
        picture(f, t, x, y, w, h, { above = true })
        tag(f, t, x, y + h, w)
        places[i] = { x = x, y = y, w = w, h = h + m.under - U(5) }
    end
    return places
end

-- ── Cards ──
function measure.cards(w, h)
    local gap = U(8)
    local cols, rows = max(1, floor((w + gap) / (U(230) + gap))), floor((h + gap) / (U(118) + gap))
    if rows < 2 then rows = (h - gap) / 2 >= U(74) and 2 or 1 end
    local cw, ch = floor((w - (cols - 1) * gap) / cols), floor((h + gap) / rows) - gap
    if cw < U(160) or ch < U(74) then return nil end
    return { cols = cols, rows = rows, n = cols * rows, w = cw, h = ch, gap = gap, pic_w = floor(min((ch - 2 * U(10)) / RATIO, cw * 0.42)) }
end

local function bookCard(f, t, x, y, m)
    local pad, w = U(10), m.w
    f.page:box(x, y, w, m.h, TILE, U(12))
    local ph = floor(m.pic_w * RATIO)
    local py = y + floor((m.h - ph) / 2)
    picture(f, t, x + pad, py, m.pic_w, ph, {})
    local tx = x + pad + m.pic_w + U(12)
    local tw, foot = x + w - U(10) - tx, py + ph
    if LuminaPrefs.progressLook() == "under" then
        tag(f, t, tx, foot - U(TAG) + U(1), tw, Blitbuffer.Color8(TRACK))
        foot = foot - U(TAG)
    end
    local face, line = LuminaWidgets.titleFace(17), t.author and f:lineHeight(13) or 0
    local one = ceil((1 + VolumeTitle.SPREAD) * face.size)
    local title = VolumeTitle.box(t.title or "", face, tw, max(1, min(4, floor((foot - py - line) / one))))
    f.page:put(title, tx, py - U(3))
    local ty = py - U(1) + title:getSize().h
    if t.author and ty + line <= foot + U(3) then
        f.page:put(f:text(t.author, 13, { soft = true, tile = true, max_width = tw }), tx, ty)
    end
end

function draw.cards(f, things, m)
    local places = {}
    for i, t in ipairs(things) do
        local x, y = (i - 1) % m.cols * (m.w + m.gap), floor((i - 1) / m.cols) * (m.h + m.gap)
        if t.tile then GroupPage.card(f, t.group, x, y, m) else bookCard(f, t, x, y, m) end
        places[i] = { x = x, y = y, w = m.w, h = m.h }
    end
    return places
end

-- ── The page ──
function GridLooks.measure(look, w, h, left, right)
    if not measure[look] or w <= 0 or h <= 0 then return nil end
    local m = measure[look](w, h, left or 0, right or 0)
    if m then m.look = look end
    return m
end

function GridLooks.draw(m, w, h, things, mark_size)
    local f = require("lumina.ui.home_pages").frame(w, h)
    f.mark_size = mark_size
    if m.look ~= "cards" then return f.page, draw[m.look](f, things, m) end
    -- (what is drawn on the cards has their grey around it, also the pictures that are put together when they are painted)
    local places
    Pictures.on(TILE, function() places = draw.cards(f, things, m) end)
    local page = f.page
    local paint = page.paintTo
    function page:paintTo(bb, x, y) Pictures.on(TILE, function() paint(self, bb, x, y) end) end
    return page, places
end

return GridLooks
