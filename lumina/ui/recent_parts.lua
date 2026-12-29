-- lumina/ui/recent_parts.lua — Lumina
-- The Recent chip in parts: what is being read, what is on hold and what was finished, each with its name. The adjust
-- button says which of them there are ("Show in parts"); with none, Recent is the one list it always was.
--
-- As a grid the parts share the shelves (LibraryShelf:buildShelves draws them, with the names over the covers). As a list
-- they are here: rows of the format that was chosen, and the finished ones only as covers, which take less room. Held
-- sideways the page has two columns. A part that does not end in its column goes on in the next one, with its name again.
--
--   RecentParts.read(text)            "reading,onhold" -> { reading = true, onhold = true }, or nil when there is none
--   RecentParts.write(set)            and back; nil for none
--   RecentParts.all(set)              are all of them there?
--   RecentParts.only(set)             just one? Then it needs no name over its books: it is as any other filter
--   RecentParts.split(files, set)     -> { { id, name, files } }, only the ones with books, in their order
--   RecentParts.list(shelf, parts, avail, look)
--                                     the page shelf.page of the list, body_w x avail; it leaves in the shelf what is where

local Device        = require("device")
local _             = require("lumina.i18n")
local BookRow       = require("lumina.ui.book_row")
local Canvas        = require("lumina.ui.canvas")
local LuminaMetrics = require("lumina.ui.metrics")
local MyBooksData   = require("lumina.data.mybooks")
local Rounded       = require("lumina.ui.rounded")

local Screen = Device.screen
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
local function U(n) return Screen:scaleBySize(n) end

local ORDER = { "reading", "onhold", "finished" }
local NAMES = { reading = _("Reading"), onhold = _("On hold"), finished = _("Finished books") }

local ROW = { rows = 126, dense = 54, roomy = 172 }      -- dp of a row, near the one of the usual list
local COVER, COVER_LEAST = 108, 76                       -- dp, how tall the covers of the finished ones are
local GAP = 12                                           -- dp, between two of them
local BETWEEN = 8                                        -- dp, before the next part
local COLUMNS = 24                                       -- dp, between the two columns

local RecentParts = {}

function RecentParts.read(text)
    local set = {}
    for _i, id in ipairs(ORDER) do
        if type(text) == "string" and ("," .. text .. ","):find("," .. id .. ",", 1, true) then set[id] = true end
    end
    return next(set) and set or nil
end

function RecentParts.write(set)
    local list = {}
    for _i, id in ipairs(ORDER) do if set[id] then list[#list + 1] = id end end
    return #list > 0 and table.concat(list, ",") or nil
end

function RecentParts.all(set)
    for _i, id in ipairs(ORDER) do if not set[id] then return false end end
    return true
end

function RecentParts.only(set)
    local n = 0
    for _i, id in ipairs(ORDER) do if set[id] then n = n + 1 end end
    return n == 1
end

function RecentParts.split(files, set)
    local by = { reading = {}, onhold = {}, finished = {} }
    for _i, file in ipairs(files) do
        -- (a book that was opened and is still at its first page is being read)
        local status = MyBooksData.stateOf(file)
        table.insert(by[status] or by.reading, file)
    end
    local out = {}
    for _i, id in ipairs(ORDER) do
        if set[id] and #by[id] > 0 then out[#out + 1] = { id = id, name = NAMES[id], files = by[id] } end
    end
    return out
end

-- How tall a row is, for a column with one name in it to come out full.
local function rowHeight(look, room)
    local least = BookRow.least(look)
    if look == "dense" then return max(U(ROW.dense), least) end
    local usual = max(U(ROW[look]), least)
    local n = max(1, floor(room / (usual * 0.9)))
    return min(floor(room / n), floor(usual * 1.15))
end

-- What goes in each column, one after the other: { col, y, part, from, n, h, covers }. A piece with no `from` is a name.
local function layout(parts, avail, look, width, columns, named)
    local head, gap = named and Canvas.headingHeight() or 0, U(GAP)
    local row_h = rowHeight(look, avail - head)
    local tall = max(U(40), min(U(COVER), floor((avail - head) / columns.covers) - gap))
    local least = min(U(COVER_LEAST), tall)
    local out, col, y = {}, 1, 0
    local function put(piece, h)
        piece.col, piece.y = col, y
        out[#out + 1] = piece
        y = y + h
    end
    for _i, part in ipairs(parts) do
        local covers = part.id == "finished"
        if y > 0 then y = y + U(BETWEEN) end
        if y > 0 and y + head + (covers and least or row_h) > avail then col, y = col + 1, 0 end
        local at, total = 1, #part.files
        while at <= total do
            if at > 1 then col, y = col + 1, 0 end
            if named then put({ part = part }, head) end
            if covers then
                repeat
                    local h = min(tall, avail - y)
                    local w = floor(h / 1.5)
                    local across = max(1, floor((width + gap) / (w + gap)))
                    local n = min(across, total - at + 1)
                    put({ part = part, from = at, n = n, h = h, w = w, across = across, covers = true }, h + gap)
                    at = at + n
                until at > total or y + tall > avail
            else
                local n = max(1, min(total - at + 1, floor((avail - y) / row_h)))
                put({ part = part, from = at, n = n, h = row_h }, n * row_h)
                at = at + n
            end
        end
    end
    return out, col
end

function RecentParts.list(shelf, parts, avail, look)
    local wide = LuminaMetrics.isLandscape()
    local cols, space = wide and 2 or 1, U(COLUMNS)
    local width = floor((shelf.body_w - (cols - 1) * space) / cols)
    local named = not RecentParts.only(shelf.parts)
    local pieces, last = layout(parts, avail, look, width, { covers = wide and 1 or 2 }, named)
    local total = max(1, ceil(last / cols))
    local at = max(1, min(shelf.page, total))
    local page = Canvas.of(shelf.body_w, avail)
    local items, kinds, rects = {}, {}, {}
    local function slot(file, x, y, w, h)
        local i = #items + 1
        items[i], kinds[i], rects[i] = file, "books", { x = x, y = y, w = w, h = h }
    end
    for _i, p in ipairs(pieces) do
        if ceil(p.col / cols) == at then
            local x = (p.col - 1) % cols * (width + space)
            if not p.from then
                page:heading(p.part.name, #p.part.files, x, p.y, width)
            elseif p.covers then
                local step = p.across > 1 and (width - p.w) / (p.across - 1) or 0
                for i = 0, p.n - 1 do
                    local file, cx = p.part.files[p.from + i], x + floor(i * step)
                    page:put(Rounded.cover(file, p.w, p.h, { fill = true }), cx, p.y)
                    slot(file, cx, p.y, p.w, p.h)
                end
            else
                local entries = {}
                for i = 1, p.n do entries[i] = { kind = "book", data = p.part.files[p.from + i - 1], part = named and p.part or nil } end
                page:put(shelf:buildList(entries, p.n * p.h, look, { width = width, row_h = p.h }), x, p.y)
                for i, r in ipairs(shelf.item_rects) do slot(entries[i].data, x + r.x, p.y + r.y, r.w, r.h) end
            end
        end
    end
    shelf.page, shelf.total_pages = at, total
    shelf.page_items, shelf.page_kinds, shelf.item_rects = items, kinds, rects
    return page
end

return RecentParts
