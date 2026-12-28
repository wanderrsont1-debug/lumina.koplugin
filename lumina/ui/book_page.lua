-- lumina/ui/book_page.lua — Lumina
-- The page of a book (Details), all of it on one page: the cover with the title, the stars, the heart and how far it is; the
-- buttons; how it has been read; the synopsis, the genres and the facts of the file. ui/book_details.lua is the window: it
-- keeps the data, answers the taps and closes.
--
--   BookPage.build(win)     -> the widget, and the page (its spots and zones, see book_kit.lua)
--   BookPage.synopsis(win)  the same for the whole synopsis, one page of it at a time (win.syn_page; win.syn_pages is set)
--
-- win: facts (see data/book_facts.lua), rv (data/review.lua), estimate (BookFacts.estimate, for a book that was not begun),
-- day (1 to 7: the day of the week that was tapped) and what the taps call: dismiss, showCover, setRating, toggleFavorite,
-- openStatus, openBook, openAnnotations, openReview, openCollectionsPicker, openEdit, tapDay, openSynopsis, openOnline.
--
-- The height that is left goes to the synopsis; when there is more of it than text, the letters and the bars grow.

local _             = require("lumina.i18n")
local BookKit       = require("lumina.ui.book_kit")
local BookState     = require("lumina.ui.book_state")
local Charts        = require("lumina.ui.charts")
local Kit           = require("lumina.ui.home_kit")
local LuminaDates   = require("lumina.data.dates")
local LuminaWidgets = require("lumina.ui.widgets")
local MyBooksData   = require("lumina.data.mybooks")

local U, floor, max, min = BookKit.U, math.floor, math.max, math.min
local text, quiet, icon, para = BookKit.text, BookKit.quiet, BookKit.icon, BookKit.para
local duration, short = LuminaDates.duration, LuminaDates.short
local PANEL = BookKit.PANEL
local DOT = "  \u{00B7}  "

local BookPage = {}

local STATUS = {
    reading = function() return _("Reading") end, onhold = function() return _("On hold") end,
    finished = function() return _("Finished") end, unread = function() return _("Unread") end,
}
function BookPage.statusText(id) return STATUS[id]() end

local function height(widget) return widget:getSize().h end

-- ── The top ──

local function note(d, kind)
    if kind == "finished" then
        local last = d.stats and d.stats.last
        return last and string.format(_("ended on %s"), short(last)) or nil
    end
    if kind == "unread" then return nil end
    local page = d.page and d.pages and string.format(_("page %d of %d"), d.page, d.pages)
    local left = d.left and string.format(_("%s left"), duration(d.left))
    return page and left and { page .. DOT .. left, left } or left or page
end

local function header(p, win, d, rv)
    local kind = rv.status
    local cw = min(U(kind == "unread" and 180 or 158), floor(p.w * 0.3), floor(p.H * 0.27))
    local ch, y = floor(cw * BookKit.SPINE), U(p.wide and 24 or 34)
    local x = p.x + cw + U(20)
    local w = p.right - x
    p:spot("close", p.right - U(44), 0, p.W - p.right + U(44), y + U(44), function() win:dismiss() end)
    p:put(LuminaWidgets.icon("close", U(26)), p.right - U(26), y)

    local ty = y
    if d.series then
        local line = d.series .. (d.index and DOT .. string.format(_("volume %s"), d.index) or "")
        p:put(quiet(line, 14, w - U(44)), x, ty)
        ty = ty + U(23)
    end
    -- what stands at the foot of the cover: how far it is and the buttons
    local bh = U(50)
    local foot = bh + (kind == "unread" and (d.pages and U(31) or U(10)) or U(47))
    local rest = U(3) + U(33) + U(23) + U(12)      -- the author and the stars
    local room = y + ch - foot - rest - ty
    local title_w = w - (d.series and 0 or U(40))
    local title
    for i, try in ipairs({ { 27, 2 }, { 24, 2 }, { 22, 2 }, { 20, 3 } }) do
        local cut
        title, cut = Kit.title(d.title, { try }, title_w, "left", BookKit.WHITE)
        if i == 4 or not cut and height(title) <= room then break end
        title:free()
    end
    p:put(title, x, ty)
    ty = ty + height(title) + U(3)
    if d.authors then p:put(quiet(d.authors, 17, w), x, ty) end
    ty = ty + U(33)
    local bottom = max(y + ch, ty + U(23) + U(12) + foot)      -- (a long title: the buttons go lower than the cover)
    p:cover(win.file, p.x, y, cw, ch)
    p:zone("cover", p.x, y, cw, ch, p.cover_drawn.version)
    p:spot("cover", p.x, y, cw, ch, function() win:showCover() end)
    p:zone("top", p.x, 0, p.w, ty, table.concat({ d.title, d.authors or "", d.series or "", d.index or "" }, "|"))

    local step = U(23) + U(6)
    for i = 1, 5 do
        p:put(icon(i <= rv.rating and "img-folder-fav-filled" or "img-folder-fav", 23), x + (i - 1) * step, ty)
        p:spot("star:" .. i, x + (i - 1) * step - U(3), ty - U(9), step, U(41), function() win:setRating(i) end)
    end
    p:zone("stars", x, ty, 5 * step, U(23), rv.rating)
    local hx = x + 5 * step + U(14)
    p:put(icon(rv.favorite and "like-filled" or "like", 23), hx, ty)
    p:spot("heart", hx - U(8), ty - U(9), U(46), U(41), function() win:toggleFavorite() end)
    p:zone("heart", hx, ty, U(23), U(23), rv.favorite)

    local by = bottom - bh
    if kind == "unread" then
        if d.pages then p:put(text(string.format(_("%d pages"), d.pages), 14), x, by - U(31)) end
    else
        local done = kind == "finished"
        p:put(Kit.bar(w, U(8), done and 1 or d.percent), x, by - U(47))
        local label = text(done and _("Finished") or floor(d.percent * 100 + 0.5) .. "%", 14, { bold = true })
        local lw = p:put(label, x, by - U(33))
        local said = note(d, kind)
        if type(said) == "table" then
            local long = quiet(said[1], 14)
            local fits = long:getSize().w <= w - lw - U(12)
            long:free()
            said = fits and said[1] or said[2]
        end
        if said then p:ends(quiet(said, 14, w - lw - U(12)), p.right, by - U(33)) end
    end
    p:zone("progress", x, by - U(48), w, U(44), kind .. "|" .. d.percent)

    local sw = min(U(132), floor(w * 0.46))
    p:button{
        name = "read", x = x, y = by, w = w - sw - U(10), h = bh, icon = "play", dark = true,
        text = kind == "finished" and _("Read again") or kind == "unread" and _("Start") or _("Read now"),
        action = function() win:openBook() end,
    }
    p:zone("read", x, by, w - sw - U(10), bh, kind)
    local sx = p.right - sw
    p:box(sx, by, sw, bh, PANEL, bh / 2)
    p:lead(icon(BookState.ICONS[kind], 18), sx + U(14), by, bh)
    p:lead(LuminaWidgets.fitText(STATUS[kind](), { 16, 15, 14, 13, 12 }, sw - U(68), {}), sx + U(38), by, bh)
    p:tail(icon("chevron-down", 15), p.right - U(12), by, bh)
    local rect = p:spot("status", sx, by, sw, bh, function() win:openStatus() end)
    p:zone("status", sx, by, sw, bh, kind)
    win.status_rect = rect
    return bottom + U(14)
end

local function buttons(p, win, d, y)
    local h = U(60)
    p:tiles({
        { name = "annotations", icon = "bookmark", text = _("Annotations"), count = d.notes, action = function() win:openAnnotations() end },
        { name = "review", icon = "notebook-pen", text = _("Review"), action = function() win:openReview() end },
        { name = "collections", icon = "book-marked", text = _("Collections"), count = d.collections, action = function() win:openCollectionsPicker() end },
        { name = "edit", icon = "pencil", text = _("Edit"), action = function() win:openEdit() end },
    }, y, h)
    p:zone("buttons", p.x, y, p.w, h, (d.notes or 0) .. "|" .. d.collections)
    return y + h + U(12)
end

-- ── How it was read ──
-- Each of them: the heights it can have (big to small; it can be as tall as the first one is when there is room), and how
-- it is drawn.

local function caption(p, x, y, w, left, right)
    local lw = p:put(quiet(left, 14, w), x, y)
    if right then p:ends(text(right, 14, { bold = true, max_w = w - lw - U(10) }), x + w, y) end
end

local function weekSeconds(stats)
    local sum = 0
    for _i, day in ipairs(stats.week or {}) do sum = sum + day.seconds end
    return sum
end

local FIGURES, WEEK_FROM = 92, 122

local function readingBlock(win, d, kind)
    local s = d.stats
    local rate = s.seconds > 0 and s.pages / s.seconds * 3600 or 0
    local list = {
        { duration(s.seconds), _("Time read") }, { duration(s.seconds / max(1, s.days)), _("Per reading day") },
        { tostring(floor(rate + 0.5)), _("Pages an hour") }, { tostring(s.days), _("Reading days") },
    }
    local over = kind == "finished"
    local read = weekSeconds(s)
    local week, last = not over and read > 0, not over and read <= 0 and s.last
    local when
    if s.first then
        when = over and s.last and string.format(_("%s to %s"), short(s.first), short(s.last)) or string.format(_("Since %s"), short(s.first))
    end
    local block = { heights = week and { 300, 226, 196, 176 } or { last and 128 or FIGURES } }
    if week then block.usual = 226 block.heights[#block.heights + 1] = FIGURES end
    function block.draw(p, x, y, w, h)
        p:box(x, y, w, h)
        local l, inner = x + U(16), w - U(32)
        caption(p, l, y + U(12), inner, _("Your reading"), when)
        p:figures(list, l, y + U(38), inner)
        p:zone("reading", x, y, w, min(h, U(FIGURES)), kind .. "|" .. s.seconds)
        if h < U(FIGURES + 20) then return end
        p:line(l, y + U(FIGURES), inner)
        if last then return caption(p, l, y + U(FIGURES + 8), inner, _("Last read"), short(last)) end
        local day = win.day and s.week[win.day]
        local top, items = y + U(WEEK_FROM), {}
        for i, d_ in ipairs(s.week) do
            items[i] = { seconds = d_.seconds, label = d_.label, strong = win.day == i or not win.day and d_.today }
        end
        if day then
            local n = day.pages or 0
            caption(p, l, y + U(FIGURES + 8), inner, LuminaDates.inline(LuminaDates.format("%a", day.ts)) .. ", " .. short(day.ts),
                duration(day.seconds) .. (n > 0 and DOT .. string.format(n == 1 and _("%d page") or _("%d pages"), n) or ""))
        else
            caption(p, l, y + U(FIGURES + 8), inner, _("Last 7 days"), duration(read))
        end
        local bars, col = Charts.bars(inner, y + h - U(10) - top, { items = items })
        p:put(bars, l, top)
        for i = 1, #items do
            p:spot("day:" .. i, l + (i - 1) * col, top - U(6), col, y + h - top + U(6), function() win:tapDay(i) end)
        end
        p:zone("week", x, y + U(FIGURES + 2), w, h - U(FIGURES + 2), tostring(win.day))
    end
    return block
end

local function paceBlock(e)
    local list = { { duration(e.seconds >= 3600 and floor(e.seconds / 600 + 0.5) * 600 or e.seconds), _("To read it all") } }
    if e.days then
        list[2] = { Kit.days(e.days), string.format(_("Reading %d min a day"), e.minutes) }
        list[3] = { short(e.ends), _("If you start today") }
    end
    return { heights = { 94 }, draw = function(p, x, y, w, h)
        p:box(x, y, w, h)
        p:put(quiet(_("At your pace"), 14, w - U(32)), x + U(16), y + U(12))
        p:figures(list, x + U(16), y + U(37), w - U(32))
        p:zone("reading", x, y, w, h, e.seconds)
    end }
end

-- What was written about it, up to so many lines.
local function reviewBlock(p, win, note_, w, lines)
    local inner = w - U(32)
    local paper = require("ffi/blitbuffer").Color8(PANEL)
    local body = para(note_, 16, inner, nil, { paper = paper })
    local most = body:getLineHeight() * lines
    if height(body) > most then
        body:free()
        body = para(note_, 16, inner, most, { paper = paper })
    end
    local h = height(body) + U(52)
    return h, function(x, y)
        p:box(x, y, w, h)
        p:put(quiet(_("What you thought"), 14, inner - U(30)), x + U(16), y + U(12))
        p:tail(icon("pencil", 16), x + w - U(16), y + U(10), U(22))
        p:put(body, x + U(16), y + U(38))
        p:spot("review", x, y, w, h, function() win:openReview() end)
        p:zone("thought", x, y, w, h, note_)
    end
end

-- ── The synopsis ──

-- As in a book: each paragraph after the first one starts a little to the right.
local function paragraphs(str) return (str:gsub("\n+", "\n\u{2003}")) end

local SIZES = { 19, 18, 17, 16 }

-- The biggest letters in which it is seen whole; else the smallest, cut.
local function fitSynopsis(str, w, room)
    str = paragraphs(str)
    local body
    for _i, size in ipairs(SIZES) do
        body = para(str, size, w)
        if height(body) <= room then return body, false end
        if size > SIZES[#SIZES] then body:free() end
    end
    local line = body:getLineHeight()
    body:free()
    return para(str, SIZES[#SIZES], w, max(1, floor(room / line)) * line), true
end

local function synopsis(p, win, d, x, y, w, room)
    local head = U(25)
    p:put(text(_("Synopsis"), 15, { bold = true }), x, y)
    if not d.synopsis then
        p:put(quiet(_("This book has no synopsis."), 15, w), x, y + head)
        if room >= head + U(76) then
            p:button{ name = "complete", x = x, y = y + head + U(30), w = min(w, U(280)), h = U(42), icon = "globe",
                text = _("Look for it online"), action = function() win:openOnline() end }
        end
        p:zone("synopsis", x, y, w, room, "")
        return
    end
    local body, cut = fitSynopsis(d.synopsis, w, room - head)
    p:put(body, x, y + head)
    if cut then
        local _more_w, more_h = p:ends(text(_("Read it all"), 14, { bold = true }), x + w - U(18), y)
        p:ends(icon("chevron-right", 16), x + w + U(4), y + (more_h - U(16)) / 2 + U(1))      -- (it has some air in its square)
        p:spot("synopsis", x, y, w, height(body) + head, function() win:openSynopsis() end)
    end
    p:zone("synopsis", x, y, w, room, d.synopsis)
end

-- The least room the synopsis wants, and what it takes when it is seen whole.
local function synopsisWants(d, w)
    if not d.synopsis then return U(101), U(101) end
    local body = para(paragraphs(d.synopsis), SIZES[1], w)
    local whole = height(body)
    body:free()
    return min(whole, U(66)) + U(25), whole + U(25)
end

local function footLine(p, d, y)
    local kinds = { stable = _("stable pages"), metadata = _("pages from the metadata") }
    local parts = {}
    local function add(s) if s and s ~= "" then parts[#parts + 1] = s end end
    add(d.format)
    add(MyBooksData.formatSize(d.size))
    add(d.language and require("lumina.data.metadata").languageName(d.language))
    add(kinds[d.page_kind])
    add(d.added and string.format(_("added on %s"), short(d.added, true)))
    p:put(Kit.fit(table.concat(parts, DOT), { 13, 12, 11 }, p.w, { secondary = true, color = BookKit.QUIET }), p.x, y)
end

-- ── The page ──

function BookPage.build(win)
    local p, d, rv = BookKit.page(), win.facts, win.rv
    local y = header(p, win, d, rv)
    y = buttons(p, win, d, y)
    local foot = p.H - U(p.wide and 28 or 38)
    footLine(p, d, foot)
    local bottom, gap = foot - U(10), U(14)

    -- the genres stand over the facts of the file, under the synopsis
    local block = d.stats and readingBlock(win, d, rv.status) or win.estimate and paceBlock(win.estimate)
    local columns = p.wide and (block or rv.note)
    local left_w = columns and floor(p.w * 0.56) or p.w               -- (the four numbers need more room than the synopsis)
    local col_w = columns and p.w - left_w - U(28) or p.w
    local sx, sy = columns and p.right - col_w or p.x, y      -- where the synopsis goes
    local words = #d.words > 0 and U(30) + U(12) or 0
    local wants, whole = synopsisWants(d, col_w)

    local thought_h, thought
    if rv.note then thought_h, thought = reviewBlock(p, win, rv.note, left_w, 3) end
    if columns then
        local ly = y
        if block then
            local room = bottom - y - (thought_h and thought_h + gap or 0)
            local h = FIGURES
            for _i, try in ipairs(block.heights) do if U(try) <= room then h = try break end end
            block.draw(p, p.x, ly, left_w, U(h))
            ly = ly + U(h) + gap
        end
        if thought and ly + thought_h <= bottom + U(4) then thought(p.x, ly) end
    else
        local room = bottom - y - words
        if thought and room - thought_h - gap - (block and U(FIGURES) + gap or 0) < wants then
            thought_h, thought = reviewBlock(p, win, rv.note, col_w, 1)
            if room - thought_h - gap - (block and U(FIGURES) + gap or 0) < wants then thought = nil end
        end
        local taken = thought and thought_h + gap or 0
        if block then
            local h
            for _i, try in ipairs(block.heights) do
                local usual = not block.usual or try <= block.usual      -- (bigger than that: only over the room nobody wants)
                if room - taken - U(try) - gap >= (usual and wants or whole) then h = U(try) break end
            end
            h = h or U(block.heights[#block.heights])
            if block.usual and h == U(block.usual) then      -- the bars take what is left
                h = max(h, min(U(block.heights[1]), room - taken - gap - whole))
            end
            block.draw(p, p.x, sy, col_w, h)
            sy = sy + h + gap
        end
        if thought then
            thought(p.x, sy)
            sy = sy + thought_h + gap
        end
    end
    synopsis(p, win, d, sx, sy, col_w, bottom - words - sy)
    if words > 0 then
        local cy = bottom - U(30)
        p:chips(d.words, sx, cy, col_w, { lines = 1 })
        p:zone("words", sx, cy, col_w, U(30), table.concat(d.words, ","))
    end
    return p:done(), p
end

-- The whole synopsis, in the letters of a book.
function BookPage.synopsis(win)
    local p, d = BookKit.page(), win.facts
    local y = p:bar(_("Synopsis"), function() win:dismiss() end, function() win:closeSynopsis() end)
    p:put(quiet(d.title .. (d.authors and DOT .. d.authors or ""), 15, p.w), p.x, y)
    y = y + U(34)
    local w = min(p.w, U(720))
    local x = floor((p.W - w) / 2)
    local str = paragraphs(d.synopsis or "")      -- (the book may be being read again)
    local body = para(str, 20, w)
    local line = body:getLineHeight()
    local shown = floor((p.H - U(74) - y) / line)
    win.syn_pages = max(1, math.ceil(floor(height(body) / line + 0.5) / shown))
    win.syn_page = max(1, min(win.syn_pages, win.syn_page or 1))
    if win.syn_pages > 1 then
        body:free()
        body = para(str, 20, w, shown * line, { whole = true })
        for _i = 2, win.syn_page do body:scrollDown() end
        BookPage.pager(p, win.syn_page, win.syn_pages, function(step) win:stepSynopsis(step) end)
    end
    p:put(body, x, y)
    p:zone("text", 0, y, p.W, p.H - y, win.syn_page)
    return p:done(), p
end

-- "‹ 2 of 6 ›" at the foot of a page. words: something else in the middle.
function BookPage.pager(p, page, pages, step, y, words)
    local h = U(44)
    y = y or p.H - U(58)
    local label = text(words or string.format(_("%d of %d"), page, pages), 15, { bold = true })
    local half = max(U(90), label:getSize().w / 2 + U(50))
    local mid = p.x + p.w / 2
    p:middle(label, p.x, y, p.w, h)
    for _i, side in ipairs({ { "chevron-left", -1, page > 1 }, { "chevron-right", 1, page < pages } }) do
        local arrow = icon(side[1], 22)
        p:middle(side[3] and arrow or LuminaWidgets.faded(arrow), mid + side[2] * half - U(22), y, U(44), h)
        if side[3] then
            p:spot(side[2] < 0 and "previous" or "next", side[2] < 0 and mid - half - U(60) or mid, y - U(8), half + U(60), h + U(16), function() step(side[2]) end)
        end
    end
end

return BookPage
