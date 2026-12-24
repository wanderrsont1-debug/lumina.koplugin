-- lumina/ui/home_folders.lua — Lumina
-- "Continue and folders" (Settings > Appearance > Folders on Home, or the adjust button): the Home chip, when the home
-- folder is open. On top, the covers of what there is to go on with (LuminaHomeData.toContinue); under them the folders,
-- as small tiles side by side: the cover of the first volume with the next one behind it, the name, the folder that was
-- gone through (see data/folders.lua) and how many of its books were read. Held sideways, one beside the other.
--
-- The books that are in no folder are in the Library; with home_loose they come here too, after the folders, drawn by
-- the shelf as it draws any books (grid or list). In selection mode they always do, before the folders, and there is
-- nothing to go on with: it is for choosing the books of this folder.
--
--   HomeFolders.on()                      is it chosen?
--   HomeFolders.build(shelf, content, avail, loose)
--       the page shelf.page, body_w x avail. content: { folders, books }, the folders from Folders.split. loose: a
--       function that draws books: loose(books, room), as LibraryShelf:buildList does. Like the other pages of the
--       shelf it leaves in it what is where: total_pages, page_items, page_kinds ("cards", "reading", "books") and
--       item_rects.

local Blitbuffer     = require("ffi/blitbuffer")
local Device         = require("device")
local TextWidget     = require("ui/widget/textwidget")
local _              = require("lumina.i18n")
local Canvas         = require("lumina.ui.canvas")
local CoverBadge     = require("lumina.ui.cover_badge")
local CoverProgress  = require("lumina.ui.cover_progress")
local GroupProgress  = require("lumina.ui.group_progress")
local LuminaHomeData = require("lumina.data.home")
local LuminaMetrics  = require("lumina.ui.metrics")
local LuminaPrefs    = require("lumina.data.prefs")
local LuminaWidgets  = require("lumina.ui.widgets")
local Rounded        = require("lumina.ui.rounded")

local Screen = Device.screen
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
local function U(n) return Screen:scaleBySize(n) end
local TILE, SOFT = Blitbuffer.Color8(0xEE), Blitbuffer.Color8(0x55)

local COVERS = 4                     -- what there is to go on with, at most
local GAP = 7                        -- dp, between two tiles
local TILE_H, TILE_MAX = 48, 78      -- dp, how tall a tile is: more than the least only when all of them fit
local COVER_MIN, COVER_MAX = 112, 174    -- dp, how tall those covers are
local COVER_LEAST = 92               -- (when that is what it takes to have all the folders on the page)

local HomeFolders = {}

function HomeFolders.on() return LuminaPrefs.choice("home_folders") == "continue" end

local LABELS = { reading = _("Reading"), next = _("Up next"), onhold = _("On hold") }

local function labelHeight() return Canvas.lineHeight(LuminaWidgets.face(12), true) + U(3) end

-- One of the covers to go on with, and how it is under it. `room`: how wide its words can be.
local function continueCell(page, e, x, y, w, h, room)
    page:put(Rounded.cover(e.file, w, h, { fill = true }), x, y)
    page:put(CoverBadge.Overlay:new{ w = w, h = h, rect = { x = 0, y = 0, w = w, h = h }, path = e.file }, x, y)
    local text = LABELS[e.status]
    if e.percent and e.percent > 0 and LuminaPrefs.progressLook() ~= "off" then
        text = text .. "  " .. CoverProgress.text({ pct = min(1, e.percent) })
    end
    page:put(TextWidget:new{ text = text, face = LuminaWidgets.face(12), bold = true, max_width = room }, x, y + h + U(3))
end

local function tileHeight()
    return max(U(TILE_H), Canvas.lineHeight(LuminaWidgets.titleFace(14), true) + Canvas.lineHeight(LuminaWidgets.face(12)) + U(6))
end

local function tile(page, f, x, y, w, h)
    page:box(x, y, w, h, 0xEE, U(8))
    local ch = h - U(10)
    local cw = floor(ch / 1.5)
    local cx, cy = x + U(8), y + U(5)
    if f.files[2] then
        page:put(Rounded.cover(f.files[2], floor(cw * 0.9), floor(ch * 0.9), { fill = true }), cx + floor(cw * 0.36), cy + floor(ch * 0.05))
    end
    page:put(Rounded.cover(f.files[1], cw, ch, { fill = true }), cx, cy)
    local tx = cx + floor(cw * 1.26) + U(10)
    local right = x + w - U(10)
    local total, count = #f.files, nil
    if LuminaPrefs.get("group_show") == false then
        count = total == 1 and _("1 book") or string.format(_("%d books"), total)
    else
        local p = GroupProgress.of(f.files)
        count = string.format(_("%d of %d"), p and p.read or 0, total)
    end
    local n = TextWidget:new{ text = count, face = LuminaWidgets.face(12), fgcolor = SOFT, bgcolor = TILE }
    local nw, nh = n:getSize().w, n:getSize().h
    local name = TextWidget:new{ text = f.name, face = LuminaWidgets.titleFace(14), bold = true, max_width = right - tx, bgcolor = TILE }
    local name_h = name:getSize().h
    local ty = y + (h - name_h - nh) / 2
    page:put(name, tx, ty)
    if f.inner and right - nw - U(8) - tx > U(24) then
        page:put(TextWidget:new{ text = f.inner, face = LuminaWidgets.face(12), fgcolor = SOFT, bgcolor = TILE,
            max_width = right - nw - U(8) - tx }, tx, ty + name_h)
        page:put(n, right - nw, ty + name_h)
    else
        page:put(n, tx, ty + name_h)
    end
end

-- How the pages are: `first`, what the page with the covers to go on with has (nil when there is none): the covers
-- (w, h, step), where its tiles go (x, y, w, cols, rows); and the tiles of the other pages.
local function measure(shelf, go, folders, avail)
    local W, head, label, tile_h, gap = shelf.body_w, Canvas.headingHeight(), labelHeight(), tileHeight(), U(GAP)
    local wide = LuminaMetrics.isLandscape()
    local m = { head = head, tile_h = tile_h, gap = gap, cols = max(1, floor((W + gap) / (U(wide and 230 or 240) + gap))) }
    if not wide then m.cols = max(2, m.cols) end
    local function rowsIn(room) return max(0, floor((room - head + gap) / (tile_h + gap))) end
    m.rows = max(1, rowsIn(avail))
    -- The height that is left goes to the tiles, when all of them are on this page.
    local function grown(rows, room)
        if rows < 1 then return tile_h end
        return max(tile_h, min(U(TILE_MAX), floor((room + gap) / rows) - gap))
    end
    if #go == 0 then
        local need = ceil(#folders / m.cols)
        if need <= m.rows then m.tile_h = grown(need, avail - head) end
        return m
    end
    local first = {}
    if wide then
        -- the covers on the left, the folders beside them
        local h = max(U(48), min(U(COVER_MAX), avail - head - label - U(4)))
        local w = floor(h / 1.5)
        local space = U(14)
        first.n = max(1, min(#go, COVERS, floor((W * 0.5 + space) / (w + space))))
        first.w, first.h, first.step = w, h, w + space
        first.room = w + space - U(4)
        first.x = max(first.n, 2) * (w + space) + U(8)
        first.tw, first.y = W - first.x, 0
        first.cols = max(1, floor((first.tw + gap) / (U(190) + gap)))
        first.rows = rowsIn(avail)
        local need = ceil(#folders / first.cols)
        first.tile_h = need <= first.rows and grown(need, avail - head) or tile_h
    else
        local over = head + label + U(10)        -- the heading, the words under the covers and the air after them
        local room = avail - over - head
        local need = ceil(#folders / m.cols)
        local function pitch(n) return n > 0 and n * (tile_h + gap) - gap or 0 end
        local h = room - pitch(need)
        first.rows = need
        if h < U(COVER_LEAST) then                -- they do not all fit: as many as leave the covers a good size
            first.rows = max(0, floor((room - U(COVER_MIN) + gap) / (tile_h + gap)))
            h = room - pitch(first.rows)
        end
        if first.rows == 0 then h = avail - over + U(10) end
        h = max(U(48), min(U(COVER_MAX), h, floor((W / COVERS - U(8)) * 1.5)))
        first.tile_h = first.rows == need and grown(need, room - h) or tile_h
        first.n = min(#go, COVERS)
        first.w, first.h = floor(h / 1.5), h
        first.step = floor((W - first.w) / (COVERS - 1))
        first.room = first.step - U(6)
        first.x, first.y, first.tw, first.cols = 0, over + h, W, m.cols
    end
    m.first = first
    return m
end

-- The files to go on with: worked out once for each shelf (Home makes a new one when a book changes).
local function toContinue(shelf)
    if not shelf.to_continue then shelf.to_continue = LuminaHomeData.toContinue(shelf:recentFiles(), COVERS) end
    return shelf.to_continue
end

function HomeFolders.build(shelf, content, avail, loose)
    local selecting = shelf:selecting()
    local folders, books = content.folders, content.books
    if not selecting and not LuminaPrefs.get("home_loose") then books = {} end
    local go = selecting and {} or toContinue(shelf)
    local m = measure(shelf, go, folders, avail)
    local first = m.first
    local on_first = first and first.rows * first.cols or 0
    local folder_pages = ceil(max(0, #folders - on_first) / (m.cols * m.rows)) + (first and 1 or 0)
    local W = shelf.body_w

    -- The books in no folder: their pages are the ones of the shelf, a heading shorter.
    local wanted, book_pages, body = shelf.page, 0, nil
    if #books > 0 then
        local before = selecting and 0 or folder_pages
        shelf.page = max(1, wanted - before)
        body = loose(books, avail - m.head)
        book_pages = shelf.total_pages
        shelf.page = wanted
    end
    local total = max(1, folder_pages + book_pages)
    local at = max(1, min(wanted, total))
    shelf.page, shelf.total_pages = at, total

    local page = Canvas.of(W, avail)
    local is_books = book_pages > 0 and (selecting and at <= book_pages or not selecting and at > folder_pages)
    if is_books then
        page:heading(_("Loose books"), #books, 0, 0, W)
        page:put(body, 0, m.head)
        for _i, r in ipairs(shelf.item_rects) do r.y = r.y + m.head end
        return page
    end
    if body and body.free then body:free() end

    shelf.page_items, shelf.page_kinds, shelf.item_rects = {}, {}, {}
    local function slot(item, kind, x, y, w, h)
        local i = #shelf.page_items + 1
        shelf.page_items[i], shelf.page_kinds[i], shelf.item_rects[i] = item, kind, { x = x, y = y, w = w, h = h }
    end
    local k = selecting and at - book_pages or at
    local x, y, w, cols, rows, tile_h, from = 0, 0, W, m.cols, m.rows, m.tile_h, 0
    if first and k == 1 then
        page:heading(_("Continue"), first.n, 0, 0, first.x > 0 and first.x - U(22) or W)
        local label = labelHeight()
        for i = 1, first.n do
            local cx = (i - 1) * first.step
            continueCell(page, go[i], cx, m.head, first.w, first.h, first.room)
            slot(go[i].file, "reading", cx, m.head, first.w, first.h + label)
        end
        x, y, w, cols, rows, tile_h = first.x, first.y, first.tw, first.cols, first.rows, first.tile_h
    else
        from = on_first + (k - 1 - (first and 1 or 0)) * m.cols * m.rows
    end
    if rows > 0 and folders[from + 1] then
        page:heading(_("Folders"), #folders, x, y, w)
        y = y + m.head
        local tw = floor((w - (cols - 1) * m.gap) / cols)
        for i = 1, min(rows * cols, #folders - from) do
            local f = folders[from + i]
            local tx, ty = x + (i - 1) % cols * (tw + m.gap), y + floor((i - 1) / cols) * (tile_h + m.gap)
            tile(page, f, tx, ty, tw, tile_h)
            slot(f, "cards", tx, ty, tw, tile_h)
        end
    end
    return page
end

return HomeFolders
