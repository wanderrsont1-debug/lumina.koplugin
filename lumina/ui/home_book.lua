-- lumina/ui/home_book.lua — Lumina
-- The other shapes of the Current book card of the top of Home (the first one, the cover beside the text, is
-- in home_current.lua). Settings > Home > Top of Home chooses them.
--
--   compact    [cover]  Title                              ( play )
--              [     ]  Author
--              [     ]  [=====---------]  42%
--
--   showcase        42%          [ cover ]       2 h 7 min
--              page 124 of 300   [       ]       to finish
--                                [       ]
--                                  Title
--                                  Author
--                          [=======-----------]
--                          [ (play) Read now ] (bookmark) (pencil)
--
--   half       [cover]  Title     what goes in one of two cards side by side:
--              [     ]  Author    a tap anywhere on it opens the book
--              [     ]  [==---]
--              [     ]  42%  2 h 7 min
--
--   line       [cover]  Title  42%    the same for the top of Home in one line (home_strip.lua)
--                       [==---]
--
-- (half: the classic one; the new one is in home_fresh.lua)
-- With o.others (the two books opened before it, see home_recent.lua) the showcase has them in the place of the time left, and the
-- half under its text. hits.others: where they are.
--
-- HomeBook.build(shape, o) returns the widget and the rects for home.lua's taps (screen coordinates); `o` is
-- the one of HomeCurrent.build. hits.whole: a tap where there is no button opens the book too (else its
-- details). When the book is finished and its series goes on (o.next_title), the button, or the card when it
-- has none, opens the next volume, and the card says which one it is.
-- HomeBook.line(o, w, h, alone) returns only the widget.

local Geom            = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan  = require("ui/widget/horizontalspan")
local OverlapGroup    = require("ui/widget/overlapgroup")
local VerticalGroup   = require("ui/widget/verticalgroup")
local VerticalSpan    = require("ui/widget/verticalspan")
local _               = require("lumina.i18n")
local CoverColor      = require("lumina.data.cover_color")
local HomeCurrent     = require("lumina.ui.home_current")
local Card            = require("lumina.ui.home_card")
local Kit             = require("lumina.ui.home_kit")
local Fresh           = require("lumina.ui.home_fresh")
local Recent          = require("lumina.ui.home_recent")
local LuminaDates     = require("lumina.data.dates")
local LuminaWidgets   = require("lumina.ui.widgets")
local Rounded         = require("lumina.ui.rounded")
local Blitbuffer      = require("ffi/blitbuffer")

local U = Kit.U
local BLACK = Blitbuffer.COLOR_BLACK

local HomeBook = {}

local function hspan(n) return HorizontalSpan:new{ width = math.max(0, n) } end
local function vspan(n) return VerticalSpan:new{ width = math.max(0, n) } end

local function fraction(o) return o.done and 1 or math.max(0, math.min(1, tonumber(o.pct) or 0)) end

local function timeLeft(o)
    return o.seconds_left and not (o.done or o.onhold) and LuminaDates.duration(o.seconds_left) or nil
end

-- The quiet line under the title: the author (and, with `series`, the book's place in its series) or, where no
-- button says it, the next volume.
local function underTitle(o, size, w, series)
    if o.next_title and not series then
        return Kit.text(string.format(_("Next: %s"), o.next_title), size, { bold = true, max_width = w })
    end
    local parts = {}
    if type(o.authors) == "table" and #o.authors > 0 then parts[1] = table.concat(o.authors, ", ") end
    if series then parts[#parts + 1] = HomeCurrent.seriesText(o) end
    if #parts == 0 then return nil end
    return Kit.grey(table.concat(parts, "  ·  "), size, w)
end

-- The cover, and the size it really has.
local function coverOf(o, w, h)
    local cw, ch = LuminaWidgets.coverBox(o.file, w, h)
    cw, ch = math.min(cw or w, w), math.min(ch or h, h)
    return Rounded.cover(o.file, w, h), cw, ch
end

-- The column make{ size, lines } gives for the first of `tries` that fits the height with its title whole. A
-- title too long for all of them is cut: in the first of `long` that fits.
local function fitting(h, tries, long, make)
    for _i, try in ipairs(tries) do
        local col, cut = make(try)
        if not cut and col:getSize().h <= h then return col end
        col:free()
    end
    for i, try in ipairs(long) do
        local col = make(try)
        if i == #long or col:getSize().h <= h then return col end
        col:free()
    end
end

local function compact(o)
    local W, H = o.w, o.h
    local frac = fraction(o)
    local cover, cw, ch = coverOf(o, math.floor(H / 1.5), H)
    local button, gap = U(48), U(14)
    local text_w = W - cw - gap - U(16) - button
    -- the marks of the views, at the top right corner, can be wider than the button under them
    local title_w = text_w - math.max(0, (o.pager_w or 0) + U(12) - button - U(16))
    local col = fitting(H, { { 24, 1 }, { 22, 1 }, { 20, 1 }, { 20, 2 }, { 18, 2 } }, { { 18, 2 }, { 17, 1 } }, function(try)
        local title, cut = Kit.title(o.title or "", { try }, title_w)
        local state = Kit.text(HomeCurrent.state(o, frac), 14, { bold = true })
        local c = VerticalGroup:new{ align = "left", title }
        c[#c + 1] = underTitle(o, 14, text_w)
        c[#c + 1] = vspan(U(6))
        c[#c + 1] = HorizontalGroup:new{
            align = "center",
            Kit.bar(text_w - state:getSize().w - U(10), U(7), frac), hspan(U(10)), state,
        }
        return c, cut
    end)
    local by = math.floor((H - button) / 2)
    local play = Kit.pill(button, button, BLACK, Kit.icon("play", U(20), true))
    local top = math.floor((H - ch) / 2)
    cover.overlap_offset = { 0, top }
    col.overlap_offset = { cw + gap, math.max(0, math.floor((H - col:getSize().h) / 2)) }
    play.overlap_offset = { W - button, by }
    return OverlapGroup:new{ dimen = Geom:new{ w = W, h = H }, cover, col, play }, {
        cover = Geom:new{ x = o.x, y = o.y + top, w = cw, h = ch },
        read = Geom:new{ x = o.x + W - button, y = o.y + by, w = button, h = button },
    }
end

-- The two books opened before this one, in a box of the card. Returns it and where a finger finds each.
local function booksBefore(o, w, h, x, y, left)
    local p = Card.page{ w = w, h = h }
    local spots = Recent.put(p, o.others, 0, U(4), w, h - U(4), { gap = U(14), left = left })
    local box = p:done()
    box.overlap_offset = { x, y }
    return box, Recent.hits(spots, o.x + x, o.y + y)
end

local function half(o)
    local W, clear = o.w, o.clear or 0
    local H = o.h - clear
    local frac = fraction(o)
    local want = math.min(U(104), math.floor(H / 1.5), math.floor(W * 0.42))
    local cover, cw, ch = coverOf(o, want, math.floor(want * 1.5))
    local gap = U(12)
    local w = W - cw - gap
    -- (with the two books opened before it: under the text, which has less height and no author)
    local low = o.others and math.floor(H * 0.44) or 0
    local tries = o.others and { { 21, 1 }, { 19, 2 }, { 17, 2 }, { 15, 2 } } or { { 21, 3 }, { 19, 3 }, { 17, 4 }, { 15, 5 } }
    local long = o.others and { { 15, 2 }, { 15, 1 } } or { { 16, 4 }, { 16, 3 }, { 15, 2 }, { 15, 1 } }
    local col = fitting(H - low, tries, long, function(try)
        local title, cut = Kit.title(o.title or "", { try }, w)
        local state = Kit.text(HomeCurrent.state(o, frac), 14, { bold = true, max_width = w })
        local row = HorizontalGroup:new{ align = "center", state }
        local left = timeLeft(o) and Kit.grey(timeLeft(o), 13)
        local free = left and w - state:getSize().w - left:getSize().w or 0
        if free >= U(8) then
            row[2], row[3] = hspan(free), left
        elseif left then
            left:free()
        end
        local c = VerticalGroup:new{ align = "left", title, vspan(U(3)) }
        if low == 0 or o.next_title then c[#c + 1] = underTitle(o, 14, w) end
        c[#c + 1] = vspan(U(low > 0 and 4 or 9))
        c[#c + 1] = Kit.bar(w, U(7), frac)
        c[#c + 1] = vspan(U(4))
        c[#c + 1] = row
        return c, cut
    end)
    local top = clear + math.floor((H - ch) / 2)
    cover.overlap_offset = { 0, top }
    col.overlap_offset = { cw + gap, clear + math.max(0, math.floor((H - low - col:getSize().h) / 2)) }
    local hits = { cover = Geom:new{ x = o.x, y = o.y + top, w = cw, h = ch }, whole = true }
    local card = OverlapGroup:new{ dimen = Geom:new{ w = W, h = o.h }, cover, col }
    if o.others then
        card[3], hits.others = booksBefore(o, w, low, cw + gap, clear + H - low, true)
    end
    return card, hits
end

-- One of the two figures beside the cover: big, with a few quiet words under it.
local function figure(w, big, small)
    local c = VerticalGroup:new{ align = "center", Kit.fit(big, { 26, 24, 22, 20, 18, 16 }, w, { bold = true }) }
    if small then
        c[2] = vspan(U(2))
        c[3] = Kit.grey(small, 14, w)
    end
    return c
end

local function showcase(o)
    local W, H = o.w, o.h
    local frac = fraction(o)
    local buttons = o.buttons or "all"
    local row_w, button, gap = math.min(W, U(340)), U(42), U(9)

    -- what goes under the cover, from the title down
    local title = Kit.title(o.title or "", { { 24, 1 }, { 22, 1 }, { 20, 1 }, { 20, 2 }, { 18, 2 } }, W - U(20), "center")
    local under = VerticalGroup:new{ align = "center", title }
    under[#under + 1] = underTitle(o, 15, W, true)
    if buttons == "none" and o.next_title then
        under[#under + 1] = Kit.text(string.format(_("Next in the series: %s"), o.next_title), 15, { bold = true, max_width = W })
    end
    under[#under + 1] = vspan(U(9))
    under[#under + 1] = Kit.bar(row_w, U(7), frac)
    local under_h = under:getSize().h
    local row_h = buttons ~= "none" and (U(11) + button) or 0

    local room = H - under_h - row_h - U(9)
    local cover, cw, ch = coverOf(o, math.min(math.floor(room / 1.5), math.floor(W * 0.42)), room)
    local total = ch + U(9) + under_h + row_h
    local y = math.max(0, math.floor((H - total) / 2))
    local x = math.floor((W - cw) / 2)
    local card = OverlapGroup:new{ dimen = Geom:new{ w = W, h = H }, cover, under }
    cover.overlap_offset = { x, y }
    under.overlap_offset = { math.floor((W - under:getSize().w) / 2), y + ch + U(9) }

    -- how far it is, at the left, and how long is left (or how many pages it has), at the right
    local side = x - U(16)
    local small = (o.done and _("Finished")) or (o.onhold and _("On hold"))
        or HomeCurrent.pageText(o, _("page %d of %d")) or (frac == 0 and _("Unread")) or nil
    local left = figure(side, math.floor(frac * 100 + 0.5) .. "%", small)
    local time, right = timeLeft(o), nil
    local hits = { cover = Geom:new{ x = o.x + x, y = o.y + y, w = cw, h = ch }, whole = buttons == "none" or nil }
    if o.others then      -- (or the two books opened before it)
        local most = math.min(side - U(4), 2 * U(74) + U(14))
        card[#card + 1], hits.others = booksBefore(o, most, ch, W - x + math.floor((x + U(8) - most) / 2), y)
    elseif time then
        right = figure(side, time, _("to finish"))
    elseif o.pages and o.pages > 0 then
        right = figure(side, tostring(o.pages), _("pages"))
    end
    for i, f in pairs({ left, right }) do
        local s = f:getSize()
        f.overlap_offset = {
            (i == 1 and 0 or W - x) + math.floor((x - s.w) / 2), y + math.floor((ch - s.h) / 2),
        }
        card[#card + 1] = f
    end

    if buttons ~= "none" then
        local rounds = buttons == "all" and 2 or 0
        local main = row_w - rounds * (button + gap)
        local rx, ry = math.floor((W - row_w) / 2), y + total - button
        local row = HorizontalGroup:new{ align = "center", HomeCurrent.readPill(o, main, button) }
        hits.read = Geom:new{ x = o.x + rx, y = o.y + ry, w = main, h = button }
        local color = CoverColor.pill(o.file) or Kit.PILL
        for i, b in ipairs(rounds > 0 and { { "annot", "bookmark" }, { "edit", "pencil" } } or {}) do
            row[#row + 1] = hspan(gap)
            row[#row + 1] = Kit.pill(button, button, color, Kit.icon(b[2], U(18)))
            hits[b[1]] = Geom:new{ x = o.x + rx + main + gap + (i - 1) * (button + gap), y = o.y + ry, w = button, h = button }
        end
        row.overlap_offset = { rx, ry }
        card[#card + 1] = row
    end
    return card, hits
end

function HomeBook.line(o, w, h, alone)
    local frac = fraction(o)
    local ch = h - 2 * U(7)
    local cw = math.floor(ch / 1.5)
    local row = HorizontalGroup:new{ align = "center", Rounded.cover(o.file, cw, ch), hspan(U(12)) }
    local tail = HorizontalGroup:new{ align = "center", Kit.text(HomeCurrent.state(o, frac), 14, { bold = true }) }
    if alone and timeLeft(o) then
        tail[2] = hspan(U(12))
        tail[3] = Kit.grey(string.format(_("%s left"), timeLeft(o)), 14)
    end
    local text_w = w - row[1]:getSize().w - U(12) - U(12) - tail:getSize().w
    local title = o.next_title and string.format(_("Next: %s"), o.next_title) or o.title or ""
    row[#row + 1] = VerticalGroup:new{
        align = "left", Kit.titleLine(title, { 18, 17, 16, 15 }, text_w), vspan(U(4)), Kit.bar(text_w, U(5), frac),
    }
    row[#row + 1] = hspan(U(12))
    row[#row + 1] = tail
    return row
end

local SHAPES = { compact = compact, showcase = showcase, half = half }

function HomeBook.build(shape, o)
    if shape == "half" and Fresh.on() then return Fresh.book(o) end
    return SHAPES[shape](o)
end

return HomeBook
