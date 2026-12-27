-- lumina/ui/home_folders.lua — Lumina
-- The folders on the Home tab (see home_pages.lua, which gives the frame `f` they are drawn with). With few of them, large
-- cards: three covers one behind the other, the name and how many of its books were read. With many, lower cards with the
-- text beside the covers. In List, the rows of the other tabs. The books that are in no folder are one more card, the last:
-- it opens them as a folder does. A home folder with no folders in it has its books, as the shelf draws any.
--
--   HomeFolders.draw(f, content)     content: { folders (from Folders.split), books }

local Device        = require("device")
local _             = require("lumina.i18n")
local GroupProgress = require("lumina.ui.group_progress")
local LuminaPrefs   = require("lumina.data.prefs")
local LuminaWidgets = require("lumina.ui.widgets")
local PinMark       = require("lumina.ui.pin_mark")

local Screen = Device.screen
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
local function U(n) return Screen:scaleBySize(n) end

local GAP = 8                             -- dp, between two cards
local CARD_W, CARD_H = 125, 160           -- dp, the large cards: no narrower and no lower than this
local LOW_W, LOW_H, LOW_MAX = 168, 82, 118        -- dp, the ones with the text beside

local HomeFolders = {}
local HomePages = require("lumina.ui.home_pages")

local function count(folder)
    local total = #folder.files
    if folder.loose or LuminaPrefs.get("group_show") == false then
        return total == 1 and _("1 book") or string.format(_("%d books"), total)
    end
    local p = GroupProgress.of(folder.files)
    local read = p and p.read or 0
    return read == total and _("All read") or string.format(_("%d of %d read"), read, total)
end

-- In a large card: the height of the first cover, and the height of the card with which it is as large as its width lets it.
-- (There is always room for two lines of name, so the ones of a row start level.)
local PAD = 11
local function cover(f, w, h)
    local words = 2 * ceil(1.1 * LuminaWidgets.titleFace(15).size) + f:lineHeight(12) + U(4)
    local most = floor((w - 2 * U(PAD)) / 1.4 * 1.5)
    return max(U(30), min(h - 2 * U(PAD) - words, most)), most + 2 * U(PAD) + words
end

local function large(f, folder, x, y, w, h)
    local pad = U(PAD)
    local inner = w - 2 * pad
    f.page:box(x, y, w, h, 0xEE, U(12))
    local name, name_h = f:lines(folder.name, 15, inner, 2, { title = true, bold = true, tile = true })
    local ch = cover(f, w, h)
    local cw = floor(ch / 1.5)
    local step = floor((inner - cw) / 2)
    for k = min(3, #folder.files), 1, -1 do
        local size = 1 - (k - 1) * 0.09
        f:cover(folder.files[k], x + pad + cw * (1 - size) + (k - 1) * step, y + pad + ch * (1 - size) / 2, cw * size, ch * size)
    end
    if f.shelf:isPinned(folder) then
        local disc = PinMark.disc()
        f.page:put(disc, x + w - disc.size - U(6), y + U(6))
    end
    f.page:put(name, x + pad, y + pad + ch + U(5))
    f.page:put(f:text(count(folder), 12, { soft = true, tile = true, max_width = inner }), x + pad, y + pad + ch + U(5) + name_h)
end

local function low(f, folder, x, y, w, h)
    local pad = U(9)
    f.page:box(x, y, w, h, 0xEE, U(10))
    local ch = h - 2 * pad
    local cw = floor(ch / 1.5)
    if folder.files[2] then f:cover(folder.files[2], x + pad + cw * 0.4, y + pad + ch * 0.05, cw * 0.9, ch * 0.9) end
    f:cover(folder.files[1], x + pad, y + pad, cw, ch)
    local tx = x + pad + floor(cw * 1.3) + U(10)
    local tw = x + w - U(6) - tx
    if f.shelf:isPinned(folder) then
        f.page:put(PinMark.icon(15), x + w - U(8) - U(15), y + U(8))
        tw = tw - U(19)
    end
    local line = f:lineHeight(12)
    local most = max(1, min(3, floor((ch - line) / ceil(1.1 * LuminaWidgets.titleFace(14).size))))
    local name, name_h = f:lines(folder.name, 14, tw, most, { title = true, bold = true, tile = true })
    local ty = y + floor((h - name_h - line) / 2)
    f.page:put(name, tx, ty)
    f.page:put(f:text(count(folder), 12, { soft = true, tile = true, max_width = tw }), tx, ty + name_h)
end

-- What the shelf draws by itself, under the name of the page.
local function asShelf(f, entries, n, name)
    local top = f:top()
    local body = f.draw(entries, f.h - top)
    for _i, r in ipairs(f.shelf.item_rects) do r.y = r.y + top end
    f:head(n, nil, name)
    f.page:put(body, 0, top)
end

function HomeFolders.draw(f, content)
    local n = #content.folders
    if n == 0 then
        local entries = {}
        for i, file in ipairs(content.books) do entries[i] = { kind = "book", data = file } end
        return asShelf(f, entries, #entries, _("Books"))
    end
    local cards = {}
    for i, folder in ipairs(content.folders) do cards[i] = folder end
    if content.books[1] then cards[n + 1] = { name = _("Loose books"), files = content.books, loose = true } end
    if f.list then
        for i, card in ipairs(cards) do cards[i] = { kind = "card", data = card } end
        return asShelf(f, cards, n)
    end
    local top = f:head(n)
    local gap, room = U(GAP), f.h - top
    local total = #cards
    -- the large ones, if all of them fit
    local card, cols, _w, rows, h = large, nil, nil, max(1, floor((room + gap) / (U(CARD_H) + gap))), nil
    local most = max(3, floor((f.w + gap) / (U(CARD_W) + gap)))
    if total <= rows * most then
        -- as many across as fill the page best, with large covers
        local best, limit = 0, rows
        for c = 2, most do
            local r = ceil(total / c)
            if r <= limit then
                local cw = floor((f.w - (c - 1) * gap) / c)
                local _ch, natural = cover(f, cw, 0)
                local card_h = min(natural, floor((room + gap) / r) - gap)
                local score = total * cw * card_h * math.sqrt((cover(f, cw, card_h)))
                if score > best then best, cols, rows, h = score, c, r, card_h end
            end
        end
    else
        card = low
        -- (no higher than what leaves the name some width beside the covers)
        cols, rows, _w, h = HomePages.fill(f.w, room, gap, total, { most = max(2, floor((f.w + gap) / (U(LOW_W) + gap))), least = U(LOW_H),
            height = function(w) return min(U(LOW_MAX), w * 0.6) end })
    end
    local w = floor((f.w - (cols - 1) * gap) / cols)
    local from = (f:turn(ceil(total / (cols * rows))) - 1) * cols * rows
    for i = 1, min(cols * rows, total - from) do
        local x, y = (i - 1) % cols * (w + gap), top + floor((i - 1) / cols) * (h + gap)
        card(f, cards[from + i], x, y, w, h)
        f:slot(cards[from + i], "cards", x, y, w, h)
    end
end

return HomeFolders
