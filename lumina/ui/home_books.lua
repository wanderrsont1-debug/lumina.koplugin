-- lumina/ui/home_books.lua — Lumina
-- The pages of the Home tab with books on them (see home_pages.lua, which gives the frame `f` they are drawn with). Which
-- books they are is worked out in data/home_picks.lua.
--
--   volumes   Grid: a card for each series, with the next volume and how far the one that is being read is; up to three of
--             them, wide, with the synopsis. List: a row for each, with the covers of all the volumes to go. A tap opens the
--             page of the book and not the book: the one before it is not finished
--   picks     Grid: covers with the title and the time they take. List: with the synopsis. The button draws others
--   queue     Grid: the first one large, the others with their number. List: as the picks
--
--   HomeBooks.draw.volumes(f), .picks(f), .queue(f)
--   HomeBooks.shows(shelf, page, file)     is this book on that page of the Home tab?

local Device       = require("device")
local _            = require("lumina.i18n")
local HomePicks    = require("lumina.data.home_picks")
local LuminaPerf   = require("lumina.data.perf")
local LuminaWidgets = require("lumina.ui.widgets")
local OptionSheet  = require("lumina.ui.option_sheet")
local Queue        = require("lumina.data.queue")
local ReadingTime  = require("lumina.data.reading_time")
local Synopsis     = require("lumina.data.synopsis")

local Screen = Device.screen
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
local function U(n) return Screen:scaleBySize(n) end

local DOT = "  \u{00B7}  "
local ROOM = 15                  -- how many books are drawn: a full page of covers
local PICKS_KEY = "lumina_home_picks"      -- the ones that were drawn, in G_reader_settings

local HomeBooks = { draw = {} }

-- They are worked out once for a shelf (Home makes a new one when a book changes), and again when the queue changes.
local function picked(shelf, what, work)
    local p = shelf.home_picks
    if not p or p.revision ~= Queue.revision() then
        p = { revision = Queue.revision() }
        shelf.home_picks = p
    end
    if not p[what] then
        local t = LuminaPerf.start()
        p.lib = p.lib or HomePicks.open()
        p[what] = { work(p.lib) }
        LuminaPerf.log("home " .. what, t)
    end
    return p[what][1], p[what][2], p.lib
end

local function about(b)
    local m = require("lumina.ui.library_shelf").bookMeta(b.file)
    return m.title, m.authors[1]
end

local function volume(b) return ("%g"):format(b.series_index) end

-- The ones there are, with a dot between them.
local function join(...)
    local out = {}
    for i = 1, select("#", ...) do
        local text = select(i, ...)
        if text then out[#out + 1] = text end
    end
    return table.concat(out, DOT)
end

local function slice(list, from, n)
    local out = {}
    for i = from + 1, min(#list, from + n) do out[#out + 1] = list[i] end
    return out
end

-- ── Next volumes ──
-- What is being read, along the bottom of a card: "Reading Dune Messiah  35%", under a line that says the same.
local function foot(f, now, x, y, w)
    local line = f:lineHeight(12, true)
    local percent, room = f:percent(now), w
    if percent then
        local t = f:text(percent, 12, { bold = true, tile = true })
        local tw = f.page:put(t, x + w - t:getSize().w, y - line)
        room = w - tw - U(8)
    end
    f.page:put(f:text(string.format(_("Reading %s"), (about(now))), 12, { soft = true, tile = true, max_width = room }), x, y - line)
    f:bar(x, y - line - U(8), w, now)
end

local function footHeight(f) return f:lineHeight(12, true) + U(15) end

local function tall(f, s, x, y, w, h)
    local b, pad = s.after[1], U(10)
    local title, author = about(b)
    f.page:box(x, y, w, h, 0xEE, U(12))
    local ch = max(U(40), h - 2 * pad - footHeight(f))
    local cw = floor(ch / 1.5)
    f:cover(b.file, x + pad, y + pad, cw, ch)
    local tx, tw = x + pad + cw + U(12), w - cw - 2 * pad - U(14)
    -- from the bottom up: the volume, the time; then the title and the author, in what is left
    local line = f:lineHeight(13, true)
    local ty = y + pad + ch - line + U(2)
    f.page:put(f:text(string.format(_("volume %s"), volume(b)), 13, { tile = true, max_width = tw }), tx, ty)
    local time = ReadingTime.text(b.seconds)
    if time then
        ty = ty - line
        f.page:put(f:text(time, 13, { bold = true, tile = true, max_width = tw }), tx, ty)
    end
    local room = ty - y - pad - U(3)
    local under = author and f:lineHeight(12) or 0
    local one = ceil(1.1 * LuminaWidgets.titleFace(17).size)
    local name, name_h = f:lines(title, 17, tw, max(1, min(4, floor((room - under) / one))), { title = true, bold = true, tile = true })
    f.page:put(name, tx, y + pad - U(3))
    if author and name_h + under <= room then
        f.page:put(f:text(author, 12, { soft = true, tile = true, max_width = tw }), tx, y + pad - U(2) + name_h)
    end
    foot(f, s.now, x + pad, y + h - pad + U(1), w - 2 * pad)
end

local function wide(f, s, x, y, w, h)
    local b, pad = s.after[1], U(11)
    local title, author = about(b)
    f.page:box(x, y, w, h, 0xEE, U(12))
    local ch = max(U(40), h - 2 * pad - footHeight(f))
    local cw = floor(ch / 1.5)
    f:cover(b.file, x + pad, y + pad, cw, ch)
    local tx, tw = x + pad + cw + U(14), w - cw - 2 * pad - U(16)
    local ty, stop = y + pad - U(4), y + pad + ch
    local _w, name_h = f.page:put(f:text(title, 21, { title = true, bold = true, tile = true, max_width = tw }), tx, ty)
    ty = ty + name_h
    local _w2, line = f.page:put(f:text(join(author, string.format(_("volume %s"), volume(b)), ReadingTime.text(b.seconds)), 13,
        { soft = true, tile = true, max_width = tw }), tx, ty)
    ty = ty + line + U(5)
    local most = f:fits(14, stop - ty)
    local synopsis = most > 0 and Synopsis.of(b.file)
    if synopsis then f.page:put((f:lines(synopsis, 14, tw, most, { tile = true })), tx, ty) end
    foot(f, s.now, x + pad, y + h - pad + U(1), w - 2 * pad)
end

-- With only one series: the volumes that come after the next one.
local function rest(f, books, y)
    local h = f.h - y
    local head = f:lineHeight(15, true) + U(7)
    local ch = min(U(190), h - head - f:lineHeight(12, true) - U(4))
    if ch < U(80) or not books[1] then return end
    f.page:heading(_("After it"), #books, 0, y, f.w)
    y = y + head
    local cw, gap = floor(ch / 1.5), U(12)
    -- (two of them leave room for the title beside the cover)
    local beside = #books <= 2
    local step = beside and floor(f.w / 2) or cw + gap
    local n = min(#books, beside and 2 or floor((f.w + gap) / step))
    if n > 1 and not beside then step = min(cw + U(60), floor((f.w - cw) / (n - 1))) end
    for i = 1, n do
        local b, x = books[i], (i - 1) * step
        local time = ReadingTime.text(b.seconds)
        f:cover(b.file, x, y, cw, ch, volume(b))
        if beside then
            local tx, tw = x + cw + gap, step - cw - U(24)
            f.page:put((f:lines((about(b)), 16, tw, max(1, min(4, floor((ch - f:lineHeight(13, true)) / ceil(1.1 * LuminaWidgets.titleFace(16).size)))),
                { title = true, bold = true })), tx, y - U(3))
            if time then f.page:put(f:text(time, 13, { bold = true, max_width = tw }), tx, y + ch - f:lineHeight(13, true)) end
        elseif time then
            f.page:put(f:text(time, 12, { bold = true, max_width = step - U(6) }), x, y + ch + U(4))
        end
        f:slot(b.file, "details", x, y, beside and step - gap or cw, ch)
    end
end

-- A row for each series: the book that is being read and, after an arrow, every volume to go.
local function rows(f, list, lib, top)
    local gap, room = U(12), f.h - top
    local n = max(1, floor((room + gap) / (U(112) + gap)))
    local h = min(U(190), floor((room + gap) / n) - gap)
    local from = (f:turn(ceil(#list / n)) - 1) * n
    local shown = slice(list, from, n)
    local head = f:lineHeight(14, true) + U(4)
    local ch = h - head
    local cw = floor(ch / 1.5)
    local mid = cw + U(14)
    local x0 = mid + U(110)
    local fit = max(1, floor((f.w - x0 + U(8)) / (cw + U(8))))
    local most = min(3, fit)
    for _i, s in ipairs(shown) do most = max(most, min(fit, #s.after)) end
    local step = most > 1 and floor((f.w - x0 - cw) / (most - 1)) or 0
    for i, s in ipairs(shown) do
        local y = top + (i - 1) * (h + gap)
        local cy = y + head
        local shown_name = require("lumina.ui.library_shelf").shownName(s.name, "series")
        local nw = f.page:put(f:text(shown_name, 14, { bold = true, max_width = floor(f.w * 0.55) }), 0, y)
        f.page:put(f:text(join(string.format(_("reading volume %s"), volume(s.now)), string.format(_("%d to go"), #s.after)), 12,
            { soft = true, max_width = f.w - nw - U(10) }), nw + U(10), y + U(2))
        f:cover(s.now.file, 0, cy, cw, ch)
        f:slot(s.now.file, "reading", 0, cy, mid + U(92), ch)
        local percent, line = f:percent(s.now), f:lineHeight(17, true)
        if percent then
            f.page:put(f:text(percent, 17, { bold = true, max_width = U(62) }), mid, cy + ch / 2 - line)
            f:bar(mid, cy + ch / 2 + U(4), U(56), s.now)
        end
        f.page:put(OptionSheet.iconWidget("chevron-right", U(26)), mid + U(68), cy + ch / 2 - U(13))
        for k = 1, min(most, #s.after) do
            local x = x0 + (k - 1) * step
            f:cover(s.after[k].file, x, cy, cw, ch, volume(s.after[k]))
            f:slot(s.after[k].file, "details", x, cy, cw, ch)
        end
    end
end

function HomeBooks.draw.volumes(f)
    local list, reading, lib = picked(f.shelf, "volumes", HomePicks.volumes)
    local n = #list
    if n == 0 then
        if reading > 0 then
            return f:empty(_("Nothing after what you are reading"), _("The next volume shows here when it is on this device."), { "folders", "picks" })
        end
        return f:empty(_("No series being read"), _("Start a book of a series, and the next volume shows here."), { "folders", "picks" })
    end
    local top = f:head(n)
    if f.list then return rows(f, list, lib, top) end
    local gap, room = U(10), f.h - top
    local h = min(U(240), floor((room + gap) / n) - gap)
    if n <= 3 and h >= U(115) then
        local books = n == 1 and slice(list[1].after, 0, 9) or {}
        for i, s in ipairs(list) do books[i] = s.after[1] end
        HomePicks.time(lib, books)
        if n == 1 and books[2] and room >= U(300) then h = min(h, floor((room - gap) / 2)) end
        for i, s in ipairs(list) do
            local y = top + (i - 1) * (h + gap)
            wide(f, s, 0, y, f.w, h)
            f:slot(s.after[1].file, "details", 0, y, f.w, h)
        end
        if n == 1 then rest(f, slice(books, 1, 8), top + h + gap + U(4)) end
        return
    end
    local cols = max(2, floor((f.w + gap) / (U(235) + gap)))
    local lines = max(1, floor((room + gap) / (U(165) + gap)))
    if n <= cols * lines then lines = ceil(n / cols) end
    local w = floor((f.w - (cols - 1) * gap) / cols)
    -- (no taller than what leaves the text more than half of the width)
    h = min(U(230), floor((room + gap) / lines) - gap, floor(w * 0.63) + 2 * U(10) + footHeight(f))
    local shown = slice(list, (f:turn(ceil(n / (cols * lines))) - 1) * cols * lines, cols * lines)
    local books = {}
    for i, s in ipairs(shown) do books[i] = s.after[1] end
    HomePicks.time(lib, books)
    for i, s in ipairs(shown) do
        local x, y = (i - 1) % cols * (w + gap), top + floor((i - 1) / cols) * (h + gap)
        tall(f, s, x, y, w, h)
        f:slot(s.after[1].file, "details", x, y, w, h)
    end
end

-- ── Covers and rows ──
-- Covers that fill `room`, with the title and the time under each: how many across and down, and how large.
local function measure(f, room)
    local gap = U(12)
    local label = f:lineHeight(12, true) + f:lineHeight(12) + U(4)
    local cols = max(3, floor((f.w + gap) / (U(95) + gap)))
    local lines = max(1, floor((room + gap) / (U(120) + label + gap)))
    local ch = max(U(40), min(floor((room + gap) / lines) - gap - label, floor((f.w - (cols - 1) * gap) / cols * 1.5)))
    local cw = floor(ch / 1.5)
    return { cols = cols, lines = lines, n = cols * lines, cw = cw, ch = ch, step = (f.w - cw) / (cols - 1), pitch = ch + label + gap, label = label }
end

-- place: the number of the first one, for the queue.
local function covers(f, g, books, top, place)
    for i, b in ipairs(books) do
        local x, y = floor((i - 1) % g.cols * g.step), top + floor((i - 1) / g.cols) * g.pitch
        f:cover(b.file, x, y, g.cw, g.ch, place and place + i - 1)
        local w = min(floor(g.step) - U(10), f.w - x)
        local ty = y + g.ch + U(4)
        f.page:put(f:text((about(b)), 12, { bold = true, max_width = w }), x, ty)
        local time = ReadingTime.text(b.seconds)
        if time then f.page:put(f:text(time, 12, { soft = true, max_width = w }), x, ty + f:lineHeight(12, true)) end
        f:slot(b.file, "reading", x, y, g.cw, g.ch + g.label)
    end
end

-- In List: how many rows, and one of them.
local function measureRows(f, room)
    local gap = U(14)
    local cols = f.wide and 2 or 1
    local lines = max(1, floor((room + gap) / (U(110) + gap)))
    return { cols = cols, n = cols * lines, h = min(U(170), floor((room + gap) / lines) - gap), gap = gap, w = floor((f.w - (cols - 1) * U(24)) / cols) }
end

local function texts(f, g, books, top, place)
    for i, b in ipairs(books) do
        local x, y = (i - 1) % g.cols * (g.w + U(24)), top + floor((i - 1) / g.cols) * (g.h + g.gap)
        local title, author = about(b)
        local cw = floor(g.h / 1.5)
        f:cover(b.file, x, y, cw, g.h, place and place + i - 1)
        local tx, tw = x + cw + U(18), g.w - cw - U(18)
        local time, room = ReadingTime.text(b.seconds), tw
        if time then
            local t = f:text(time, 15, { bold = true })
            room = tw - t:getSize().w - U(14)
            f.page:put(t, x + g.w - t:getSize().w, y + U(1))
        end
        local _w, th = f.page:put(f:text(title, 19, { title = true, bold = true, max_width = room }), tx, y - U(4))
        local ty = y - U(4) + th
        if author then
            local _aw, ah = f.page:put(f:text(author, 14, { soft = true, max_width = tw }), tx, ty)
            ty = ty + ah
        end
        ty = ty + U(5)
        local most = f:fits(14, y + g.h - ty)
        local synopsis = most > 0 and Synopsis.of(b.file)
        if synopsis then f.page:put((f:lines(synopsis, 14, tw, most)), tx, ty) end
        f:slot(b.file, "reading", x, y, g.w, g.h)
    end
end

-- ── Random picks ──
local function drawn()
    local saved = G_reader_settings:readSetting(PICKS_KEY)
    return type(saved) == "table" and saved or {}
end

-- seen: other books, and not the first `seen` of these.
local function drawBooks(lib, seen)
    local last = drawn()
    local books, total = HomePicks.draw(lib, last, ROOM, os.time(), seen)
    local files, same = {}, #books == #last
    for i, b in ipairs(books) do
        files[i] = b.file
        same = same and last[i] == b.file
    end
    if not same and files[1] then G_reader_settings:saveSetting(PICKS_KEY, files) end
    return books, total
end

function HomeBooks.draw.picks(f)
    local shelf = f.shelf
    local list, total, lib = picked(shelf, "picks", drawBooks)
    if #list == 0 then
        return f:empty(_("No book to draw"), _("Every book that can be begun now was already begun."), { "folders", "volumes" })
    end
    local action = { text = _("Draw others"), icon = "refresh-cw" }
    local top = f:top(action)
    local g = f.list and measureRows(f, f.h - top) or measure(f, f.h - top)
    local shown = slice(list, 0, g.n)
    function action.run()
        shelf.home_picks.picks = { drawBooks(lib, #shown) }
        shelf:rebuild()
    end
    f:head(nil, total > #shown and action or nil)      -- (with all of them on the page, there are no others)
    HomePicks.time(lib, shown)
    local put = f.list and texts or covers
    put(f, g, shown, top)
end

-- ── My queue ──
-- The first one large at the left and two rows of three beside it, or of more held sideways; under them, if the page is that
-- tall, rows of covers.
local function first(f, room)
    local name = f:lineHeight(19, true) + U(2)
    local under = name + f:lineHeight(13) + U(5)
    local cw = floor(min((room - under) / 1.5, f.w * 0.42))
    if room < U(300) or cw < U(130) then return nil end
    local ch, label = floor(cw * 1.5), f:lineHeight(12, true) + U(4)
    local x = cw + U(24)
    local w = f.w - x
    local sw = floor(min((w - 2 * U(10)) / 3, ((ch - label - U(8)) / 2) / 1.5))
    local across = max(3, floor((w + U(16)) / (sw + U(16))))
    local g = { cw = cw, ch = ch, h = ch + under, name = name, x = x, label = label, sw = sw, sh = floor(sw * 1.5), across = across,
        step = (w - sw) / (across - 1), n = 1 + 2 * across }
    g.beside = g.n
    local left = room - g.h - U(16)
    if left >= U(160) then
        g.more = measure(f, left)
        g.n = g.n + g.more.n
    end
    return g
end

local function drawFirst(f, g, books, top)
    local b = books[1]
    f:cover(b.file, 0, top, g.cw, g.ch, 1)
    f.page:put(LuminaWidgets.fitText((about(b)), { 19, 18, 17, 16, 15 }, g.cw, { title = true, bold = true }), 0, top + g.ch + U(4))
    local days = ReadingTime.days(b.seconds)
    local time = join(ReadingTime.text(b.seconds), days and string.format(_("about %d days"), days))
    if time ~= "" then f.page:put(f:text(time, 13, { soft = true, max_width = g.cw }), 0, top + g.ch + U(4) + g.name) end
    f:slot(b.file, "reading", 0, top, g.cw, g.h)
    if #books == 1 then      -- (alone: what it is about, in the place of the others)
        local synopsis = Synopsis.of(b.file)
        local _title, author = about(b)
        local y = top
        if author then
            local _w, h = f.page:put(f:text(author, 16, { bold = true, max_width = f.w - g.x }), g.x, y - U(2))
            y = y + h + U(6)
        end
        if synopsis then f.page:put((f:lines(synopsis, 15, f.w - g.x, f:fits(15, top + g.ch - y))), g.x, y) end
        return
    end
    for i = 2, min(g.beside, #books) do
        -- (the second row stands level with the large one)
        local x, y = floor(g.x + (i - 2) % g.across * g.step), i - 2 < g.across and top or top + g.ch - g.sh
        f:cover(books[i].file, x, y, g.sw, g.sh, i)
        local text = ReadingTime.text(books[i].seconds)
        if text then f.page:put(f:text(text, 12, { bold = true, max_width = floor(g.step) - U(6) }), x, y + g.sh + U(4)) end
        f:slot(books[i].file, "reading", x, y, g.sw, g.sh + g.label)
    end
    if g.more and books[g.beside + 1] then covers(f, g.more, slice(books, g.beside, g.more.n), top + g.h + U(16), g.beside + 1) end
end

function HomeBooks.draw.queue(f)
    local list, _total, lib = picked(f.shelf, "queue", HomePicks.waiting)
    if #list == 0 then
        return f:empty(_("Your queue is empty"), _("Hold a book, anywhere, and choose \"Put in the queue\"."), { "folders", "picks" })
    end
    local top = f:head(#list)
    local room = f.h - top
    if f.list then
        local g = measureRows(f, room)
        local from = (f:turn(ceil(#list / g.n)) - 1) * g.n
        local shown = slice(list, from, g.n)
        HomePicks.time(lib, shown)
        return texts(f, g, shown, top, from + 1)
    end
    local big, g = first(f, room), measure(f, room)
    local lead = big and big.n or 0
    local at = f:turn(ceil(max(0, #list - lead) / g.n) + (big and 1 or 0))
    if big and at == 1 then
        local shown = slice(list, 0, big.n)
        HomePicks.time(lib, shown)
        return drawFirst(f, big, shown, top)
    end
    local from = lead + (at - 1 - (big and 1 or 0)) * g.n
    local shown = slice(list, from, g.n)
    HomePicks.time(lib, shown)
    covers(f, g, shown, top, from + 1)
end

function HomeBooks.shows(shelf, page, file)
    if page == "volumes" then
        for _i, s in ipairs((picked(shelf, "volumes", HomePicks.volumes))) do
            if s.after[1].file == file then return true end
        end
    elseif page == "queue" then
        for i, b in ipairs((picked(shelf, "queue", HomePicks.waiting))) do
            if i <= 7 and b.file == file then return true end
        end
    end
    return false
end

return HomeBooks
