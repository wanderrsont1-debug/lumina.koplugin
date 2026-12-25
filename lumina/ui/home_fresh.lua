-- lumina/ui/home_fresh.lua — Lumina
-- The new drawings of the cards at the top of Home (Settings > Home > Top of Home > Card design; "classic" keeps the ones
-- in home_goal.lua, home_week.lua, home_calendar.lua, home_quote.lua, home_clock.lua and home_book.lua). They all have the
-- same order: see home_card.lua.
--
--   Fresh.on()               is it what was chosen?
--   Fresh.goal(o, g)         g: { seconds, goal, streak, books = { done, goal, year } or nil }
--   Fresh.week(o, wk, goal)  wk: LuminaStats.general("week"); goal: seconds a day
--   Fresh.calendar(o, goal)  the month; on a wide card the one before it too
--   Fresh.quote(o)           o.highlight: { file, text }
--   Fresh.clock(o)           o.now, o.pad
--   Fresh.book(o)            the current book beside another card; `o` is the one of home_book.lua. Returns the card and its
--                            places for the taps
-- o: { w, h, pager_w }

local Geom            = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan  = require("ui/widget/horizontalspan")
local TextBoxWidget   = require("ui/widget/textboxwidget")
local TextWidget      = require("ui/widget/textwidget")
local Blitbuffer      = require("ffi/blitbuffer")
local _               = require("lumina.i18n")
local LuminaClock     = require("lumina.data.clock")
local LuminaDates     = require("lumina.data.dates")
local LuminaPrefs     = require("lumina.data.prefs")
local LuminaStats     = require("lumina.data.stats")
local LuminaWidgets   = require("lumina.ui.widgets")
local Rounded         = require("lumina.ui.rounded")
local Kit             = require("lumina.ui.home_kit")
local Card            = require("lumina.ui.home_card")

local U = Kit.U
local floor, max, min = math.floor, math.max, math.min

local Fresh = {}

function Fresh.on() return LuminaPrefs.choice("top_look") == "fresh" end

-- ── Daily goal ──

local function flame(days)
    return HorizontalGroup:new{
        align = "center", Kit.icon("flame", U(17)), HorizontalSpan:new{ width = U(3) }, Card.strong(Kit.days(days)),
    }
end

-- What goes inside the ring: the minutes, and of how many.
local function inside(p, g, x, y, size, thick)
    local room = size - 2 * thick - U(8)
    local minutes = floor(g.seconds / 60 + 0.5)
    -- (only the number, when the goal under it says it is minutes)
    local text = g.goal < 3600 and minutes < 100 and tostring(minutes) or Kit.duration(g.seconds)
    local cx, cy = x + size / 2, y + size / 2
    local big = floor(size / U(1) * 0.3)
    local sizes = {}
    for s = big, 12, -2 do sizes[#sizes + 1] = s end
    if size < U(84) then
        return p:middle(Kit.fit(text, #sizes > 0 and sizes or { 12 }, room, { bold = true }), cx, cy)
    end
    local number = Kit.fit(text, sizes, room, { bold = true })
    local of = Kit.fit(string.format(_("of %s"), Kit.duration(g.goal)), { 14, 13, 12, 11 }, room * 0.94, { secondary = true, color = Blitbuffer.Color8(0x44) })
    p:middle(number, cx, cy - U(7))
    p:middle(of, cx, cy - U(7) + number:getSize().h * 0.34 + U(11))
end

function Fresh.goal(o, g)
    local p = Card.page(o)
    local frac = g.goal > 0 and min(1, g.seconds / g.goal) or 0
    local reached = g.seconds >= g.goal
    local beside = Card.wide(o)
    local head, streak = reached and _("Goal reached") or _("Today's goal"), (g.streak or 0) > 0 and flame(g.streak) or nil

    local size, y, q
    if beside then
        size = floor(min(o.h, o.w * 0.4))
        q = p:part(size + U(26), o.w - size - U(26))
        -- (on a tall card the two lines go over and under the ring too)
        local lines = o.h - size > 2 * p.line + U(24) and p or q
        lines:head(head, streak)
        if g.books then lines:foot(string.format(_("Books in %d"), g.books.year), string.format(_("%d of %d"), g.books.done, g.books.goal)) end
        q.top, q.bottom = lines.top, lines.bottom
        y = lines == p and floor((p.top + p.bottom - size) / 2) or floor((o.h - size) / 2)
    else
        p:head(head, streak)
        size = floor(min(o.h - p.top - U(4), o.w * 0.6))
        y = p.top + U(4) + floor((o.h - p.top - U(4) - size) / 2)
        q = p:part(size + U(16), o.w - size - U(16))
        q.top, q.bottom = y, y + size
    end
    local thick = max(U(5), floor(size * 0.09))
    p:picture(0, y, size, size, function(ink)
        ink:ring(size / 2, size / 2, size / 2 - 1, thick, frac, Card.BLACK, Card.TRACK)
    end)
    inside(p, g, 0, y, size, thick)

    -- beside the ring: what is left, or what was read over the goal
    local sizes = beside and { 32, 30, 28, 26, 24, 22, 20, 18, 16, 14 } or { 24, 22, 20, 18, 16, 14, 13, 12 }
    local cy = (q.top + q.bottom) / 2
    if reached then
        local more = floor((g.seconds - g.goal) / 60 + 0.5)
        local check = Kit.icon("check", U(beside and 34 or 28))
        if more < 1 then
            q:put(check, 0, cy - check:getSize().h / 2)
        else
            local text = Kit.fit("+" .. Kit.duration(more * 60), sizes, q.w, { bold = true })
            local h = check:getSize().h + U(4) + text:getSize().h
            q:put(check, 0, cy - h / 2)
            q:put(text, 0, cy - h / 2 + check:getSize().h + U(4))
        end
    else
        local label = Card.quiet(_("Still to go"), 14, q.w)
        local text = Kit.fit(Kit.duration(g.goal - g.seconds), sizes, q.w, { bold = true })
        local h = label:getSize().h + text:getSize().h - U(3)
        q:put(label, 0, cy - h / 2)
        q:put(text, 0, cy - h / 2 + label:getSize().h - U(3))
    end
    return p:done()
end

-- ── Your week ──

function Fresh.week(o, wk, goal)
    local p = Card.page(o)
    p:head(_("Last 7 days"), Kit.duration(wk.seconds))
    local before = (tonumber(wk.prev_seconds) or 0) > 0 and string.format(_("before: %s"), Kit.duration(wk.prev_seconds))
        or wk.pages and string.format(wk.pages == 1 and _("%d page") or _("%d pages"), wk.pages) or nil
    local foot = p:foot(string.format(_("%s / day"), Kit.duration(wk.seconds / 7)), before)

    local days, best = wk.buckets, 0
    for _i, d in ipairs(days) do best = max(best, d.seconds) end
    local line = goal > 0 and best >= goal * 0.4      -- (too far over the bars it says nothing)
    local whole = max(best, line and goal or 0, 1)
    local letter = Card.quiet("S", 13)
    local letters, col = letter:getSize().h, p.w / #days
    letter:free()
    local base = p.bottom + (foot and U(4) or 0) - letters - U(2)
    local number_h = U(15)
    local room = max(U(8), base - p.top - number_h)
    local top = base - room
    local bar_w = min(U(38), col - U(8))
    local function height(d) return d.seconds > 0 and max(U(5), room * d.seconds / whole) or 0 end
    p:picture(0, top - number_h, p.w, room + number_h, function(ink)
        for i, d in ipairs(days) do
            local cx, h = (i - 0.5) * col, height(d)
            if h > 0 then
                ink:rect(cx - bar_w / 2, ink.h - h, bar_w, h, d.current and Card.BLACK or Card.BAR, min(U(6), h / 2))
            else
                ink:disc(cx, ink.h - U(3), U(2.5), Card.BAR)
            end
        end
        if not line then return end
        local y = number_h + room - room * goal / whole
        local dash = U(3)
        for x = 0, ink.w - dash, 2 * dash do      -- (it stops at the numbers it would cross)
            local i = min(#days, floor((x + dash / 2) / col) + 1)
            local h = height(days[i])
            local crossed = h > 0 and math.abs(ink.h - h - U(8) - y) < U(8) and math.abs(x + dash / 2 - (i - 0.5) * col) < U(11)
            if not crossed then ink:rect(x, y, dash, max(2, U(1)), 0x55) end
        end
    end)
    for i, d in ipairs(days) do
        local cx = (i - 0.5) * col
        if d.seconds > 0 then
            local text = tostring(max(1, floor(d.seconds / 60 + 0.5)))
            p:middle(d.current and Card.strong(text, 12) or Card.quiet(text, 12), cx, base - height(d) - U(8))
        end
        p:middle(d.current and Card.strong(d.label, 13) or Card.quiet(d.label, 13), cx, base + U(3) + letters / 2)
    end
    return p:done()
end

-- ── Reading calendar ──

-- One month in `q`: the days with reading, joined when they come one after the other; a full circle is a day the goal
-- was reached.
local function month(q, by_day, goal, first)
    local t = os.date("*t", first)
    local today = os.date("%Y-%m-%d")
    local count = os.date("*t", os.time{ year = t.year, month = t.month + 1, day = 0, hour = 12 }).day
    local shift = LuminaDates.weekColumn(t.wday) - 1
    local read, seconds = 0, {}
    for d = 1, count do
        seconds[d] = by_day[string.format("%04d-%02d-%02d", t.year, t.month, d)] or 0
        if seconds[d] > 0 then read = read + 1 end
    end
    q:head(LuminaDates.format("%B", first):gsub("^%l", string.upper), string.format(read == 1 and _("%d day read") or _("%d days read"), read))

    local col, rows = q.w / 7, math.ceil((shift + count) / 7)
    local y = q.top
    if q.h >= U(120) then      -- the letters of the days (any week has them)
        local h = 0
        for i = 0, 6 do
            local ts = os.time{ year = t.year, month = t.month, day = 1 - shift + i, hour = 12 }
            local letter = Card.quiet(LuminaDates.format("%a", ts):match("^[%z\1-\127\194-\244][\128-\191]*"):upper(), 12)
            h = letter:getSize().h
            q:middle(letter, (i + 0.5) * col, y + h / 2)
        end
        y = y + h + U(1)
    end
    local rh = (q.h - y) / rows
    local size = max(U(5), min(rh - U(3), col - U(2)))
    local function at(d)
        local n = shift + d - 1
        return (n % 7 + 0.5) * col, (floor(n / 7) + 0.5) * rh, n % 7
    end
    local function key(d) return string.format("%04d-%02d-%02d", t.year, t.month, d) end
    q:picture(0, y, q.w, q.h - y, function(ink)
        for d = 1, count do
            local cx, cy, c = at(d)
            if seconds[d] > 0 then
                if c > 0 and d > 1 and seconds[d - 1] > 0 then ink:rect(cx - col, cy - size / 2, col, size, Card.SOFT) end
            elseif size < U(15) then
                ink:disc(cx, cy, max(1, U(1.5)), key(d) > today and Card.TRACK or Card.BAR)
            end
        end
        for d = 1, count do
            local cx, cy = at(d)
            if seconds[d] > 0 then ink:disc(cx, cy, size / 2, Card.SOFT) end
        end
        for d = 1, count do
            local cx, cy = at(d)
            if goal > 0 and seconds[d] >= goal then
                ink:disc(cx, cy, size / 2, Card.BLACK)
            elseif key(d) == today then      -- (the ring of today)
                ink:disc(cx, cy, size / 2, Card.BLACK)
                ink:disc(cx, cy, size / 2 - max(2, U(2)), seconds[d] > 0 and Card.SOFT or 0xEE)
            end
        end
    end)
    if size < U(15) then return end      -- too small for the numbers
    local font = max(9, min(16, floor(size / U(1) * 0.58)))
    for d = 1, count do
        local cx, cy = at(d)
        local full, now = goal > 0 and seconds[d] >= goal, key(d) == today
        local color = full and Blitbuffer.COLOR_WHITE or (seconds[d] > 0 or now) and Blitbuffer.COLOR_BLACK
            or Blitbuffer.Color8(key(d) > today and 0xA0 or 0x66)
        q:middle(Kit.text(tostring(d), font, { bold = full or now, secondary = not (full or now), color = color }), cx, y + cy)
    end
end

function Fresh.calendar(o, goal)
    local p = Card.page(o)
    local map = LuminaStats.heatmap(11) or {}
    local by_day, now = map.by_day or {}, os.date("*t")
    local this = os.time{ year = now.year, month = now.month, day = 1, hour = 12 }
    if o.w < U(420) then
        month(p, by_day, goal, this)
    else
        local gap = U(30)
        local w = floor((o.w - gap) / 2)
        month(p:part(0, w), by_day, goal, os.time{ year = now.year, month = now.month - 1, day = 1, hour = 12 })
        month(p:part(o.w - w, w), by_day, goal, this)
    end
    return p:done()
end

-- ── Highlight of the day ──

-- (a sentence that starts with one of these has its own marks)
local OPENS = { ['"'] = true, ["\u{201C}"] = true, ["\u{2018}"] = true, ["\u{00AB}"] = true }

-- As big as it fits; cut at the smallest (`whole`: nil instead).
local function sentence(text, w, h, sizes, whole)
    local args = { text = text, width = w, bgcolor = Kit.PANEL, line_height = 0.22 }
    for i, size in ipairs(sizes) do
        args.face = LuminaWidgets.titleFace(size)
        local box = TextBoxWidget:new(args)
        if box:getSize().h <= h then return box end
        box:free()
        if i == #sizes and not whole then
            args.height, args.height_overflow_show_ellipsis = h, true
            return TextBoxWidget:new(args)
        end
    end
end

function Fresh.quote(o)
    local p = Card.page(o)
    local file, text = o.highlight.file, o.highlight.text
    if not OPENS[text:match("^[%z\1-\127\194-\244][\128-\191]*")] then text = "\u{201C}" .. text .. "\u{201D}" end
    local ok, meta = pcall(function() return require("lumina.ui.library_shelf").bookMeta(file) end)
    meta = ok and type(meta) == "table" and meta or {}
    local title = meta.title or file:match("([^/]+)%.[^%.]+$") or ""
    local author = type(meta.authors) == "table" and table.concat(meta.authors, ", ") or ""
    local beside = Card.wide(o)

    local want = beside and floor(min(o.h / 1.5, o.w * (o.h > U(230) and 0.4 or 0.3))) or U(32)
    local cw, ch = LuminaWidgets.coverBox(file, want, floor(want * 1.5))
    cw, ch = min(cw or want, want), min(ch or floor(want * 1.5), floor(want * 1.5))
    local cover = Rounded.cover(file, want, floor(want * 1.5))
    if beside then
        local x = cw + U(20)
        local w = o.w - x
        p:put(cover, 0, (o.h - ch) / 2)
        -- (level with the cover, when it is not as tall as the card and the sentence is not long)
        local top = floor((o.h - ch) / 2)
        local box = top > 0 and sentence(text, w, ch - p.line - U(2), { 34, 32, 30, 28, 26, 24, 22, 20, 18 }, true) or nil
        local name = Card.strong(title, 14, w)
        local y = (box and top + ch or o.h) - p.line + U(2)
        local nw = p:put(name, x, y)
        if author ~= "" and w - nw > U(60) then p:put(Card.quiet("  ·  " .. author, 14, w - nw), x + nw, y) end
        p:put(box or sentence(text, w, y - U(4), { 26, 24, 22, 20, 18, 17, 16, 15, 14, 13, 12 }), x, (box and top or 0) - U(4))
    else
        local x = cw + U(10)
        p:put(cover, 0, o.h - ch)
        local mid = o.h - ch / 2
        p:put(Card.strong(title, 14, o.w - x), x, author ~= "" and mid - p.line + U(1) or mid - p.line / 2)
        if author ~= "" then p:put(Card.quiet(author, 14, o.w - x), x, mid - U(1)) end
        p:put(sentence(text, o.w, o.h - ch - U(6), { 23, 22, 21, 20, 19, 18, 17, 16, 15, 14, 13, 12 }), 0, -U(4))
    end
    return p:done()
end

-- ── Clock ──

function Fresh.clock(o)
    local now, pad = o.now or os.time(), o.pad or U(13)
    local dateText = require("lumina.ui.home_clock").dateText
    local p = Card.page{ w = o.w, h = o.h }
    local q = Card.page{ w = o.w, h = o.h - 2 * pad }
    q:head(LuminaClock.expand("%A", now), Card.wide(o) and Card.quiet(dateText(_("%B %e"), now)) or nil)
    if not Card.wide(o) then q:foot(dateText(_("%B %e"), now)) end
    -- (the line of the time has a lot of empty height over and under the digits: these are about half of it)
    local room = q.bottom - q.top
    local text, time = LuminaClock.timeText(now), nil
    for size = 130, 20, -4 do
        time = TextWidget:new{ text = text, face = LuminaWidgets.titleFace(size) }
        local s = time:getSize()
        if (s.w <= o.w * 0.98 and s.h * 0.66 <= room) or size - 4 < 20 then break end
        time:free()
    end
    q:middle(time, o.w / 2, (q.top + q.bottom) / 2 - time:getSize().h * 0.02)
    p:put(q:done(), 0, pad)
    return p:done()
end

-- ── Current book ──

function Fresh.book(o)
    local HomeCurrent = require("lumina.ui.home_current")
    local part = o.done and 1 or max(0, min(1, tonumber(o.pct) or 0))
    local reading = not (o.done or o.onhold)
    local right = reading and o.seconds_left and string.format(_("%s left"), Kit.duration(o.seconds_left))
        or HomeCurrent.pageText(o, _("page %d of %d"))
    local label, value
    local minutes = reading and tonumber(o.minutes_left)
    if minutes then
        label, value = _("left in chapter"), minutes < 1 and _("< 1 min") or Kit.duration(floor(minutes + 0.5) * 60)
    elseif o.next_title then
        label, value = _("Up next"), o.next_title
    elseif o.series and o.series_index then
        label, value = o.series, string.format(_("volume %s"), ("%g"):format(o.series_index))
    end
    local card, at = Card.book{
        w = o.w, h = o.h, file = o.file, title = o.title or "", authors = type(o.authors) == "table" and table.concat(o.authors, ", ") or nil,
        instead = o.next_title and string.format(_("Next: %s"), o.next_title) or nil,
        part = part, left = HomeCurrent.state(o, part), right = right, label = label, value = value,
    }
    return card, { cover = Geom:new{ x = o.x + at.x, y = o.y + at.y, w = at.w, h = at.h }, whole = true }
end

return Fresh
