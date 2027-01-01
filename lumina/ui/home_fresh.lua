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
-- o: { w, h, pager_w, edge, size }. Beside another card they are drawn on the whole grey block (Card.sheet); size: "small" or
-- "tall", when they share it with more than one (home_slots.lua): a drawing of its own for each, with less in it

local Geom            = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan  = require("ui/widget/horizontalspan")
local TextBoxWidget   = require("ui/widget/textboxwidget")
local TextWidget      = require("ui/widget/textwidget")
local _               = require("lumina.i18n")
local LuminaClock     = require("lumina.data.clock")
local LuminaDates     = require("lumina.data.dates")
local LuminaPrefs     = require("lumina.data.prefs")
local LuminaStats     = require("lumina.data.stats")
local LuminaWidgets   = require("lumina.ui.widgets")
local Rounded         = require("lumina.ui.rounded")
local Kit             = require("lumina.ui.home_kit")
local Card            = require("lumina.ui.home_card")
local Recent          = require("lumina.ui.home_recent")
local Charts          = require("lumina.ui.charts")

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

local function tick(s, x, y)
    local n = s.n
    s:picture(x, y, n(28), n(22), function(ink)
        ink:line(n(3), n(10), n(9), n(16), n(1.9), Card.BLACK)
        ink:line(n(9), n(16), n(23), n(3), n(1.9), Card.BLACK)
    end)
end

-- What is left, or what was read over the goal (nil: the goal and nothing else), and what that is.
local function toGoal(g)
    if g.seconds < g.goal then return Kit.duration(g.goal - g.seconds), _("Still to go") end
    local more = floor((g.seconds - g.goal) / 60 + 0.5)
    return more > 0 and "+" .. Kit.duration(more * 60) or nil, _("Goal reached")
end

local function goalSmall(o, g)
    local s = Card.sheet(o)
    local n, y = s.n, s.y
    local size = n(82)
    s:put(Charts.dial(size, g.seconds, g.goal), n(10), floor((s.h - size) / 2))
    local x = n(108)
    local w = s.w - x - n(10)
    local value, label = toGoal(g)
    local down = (g.streak or 0) > 0 and 0 or 11
    s:text(label, 13, x, y(29 + down), { max_w = w, sizes = { 12, 11 } })
    if value then
        s:text(value, 27, x, y(57 + down), { title = true, max_w = w, sizes = { 25, 23, 21, 19, 17 } })
    else
        tick(s, x, y(36 + down))
    end
    if down == 0 then s:text(Kit.days(g.streak), 14, x + s:icon("flame", x, y(84)), y(84), { bold = true, max_w = w - n(19), sizes = { 13, 12 } }) end
    return s:done()
end

local function goalTall(o, g)
    local s = Card.sheet(o)
    local n = s.n
    local size, foot = n(126), s.h - n(15)
    s:put(Charts.dial(size, g.seconds, g.goal), floor((s.w - size) / 2), floor((s.h - n(56) - size) / 2) + n(6))
    local right = s.w - n(13)
    local room = right - n(13)
    if (g.streak or 0) > 0 then      -- (only the number: the days have no room beside the flame)
        local taken = s:text(tostring(g.streak), 15, right, foot, { bold = true, align = "right" })
        s:icon("flame", right - taken - n(19), foot)
        room = room - taken - n(27)
    end
    local value, label = toGoal(g)
    s:text(label, 13, n(13), foot - n(23), { max_w = s.w - n(26), sizes = { 12, 11 } })
    if value then
        s:text(value, 21, n(13), foot, { title = true, max_w = room, sizes = { 19, 17, 15, 14 } })
    else
        tick(s, n(13), foot - n(17))
    end
    return s:done()
end

-- Beside another card: the marks of the minutes at the left; at the right today, what is left and the days in a row.
local function goalHalf(o, g)
    local s = Card.sheet(o)
    local n, mid = s.n, s.h / 2
    local size = min(n(146), s.h - n(22))
    s:put(Charts.dial(size, g.seconds, g.goal), n(14), floor(mid - size / 2))
    local x = n(14) + size + n(15)
    local w = s.w - x - n(10)
    s:text(_("Today"), 14, x, n(38), { max_w = w })
    local more = floor((g.seconds - g.goal) / 60 + 0.5)
    if g.seconds < g.goal then
        s:text(_("Still to go"), 13, x, mid - n(5), { max_w = w })
        s:text(Kit.duration(g.goal - g.seconds), 23, x, mid + n(21), { title = true, max_w = w, sizes = { 21, 19, 17, 15, 14, 13 } })
    else
        tick(s, x, mid - n(21))
        if more > 0 then
            s:text("+" .. Kit.duration(more * 60), 23, x, mid + n(24), { title = true, max_w = w, sizes = { 21, 19, 17, 15, 14, 13 } })
        end
    end
    if (g.streak or 0) > 0 then
        local icon = Kit.icon("flame", n(18))
        s:put(icon, x - n(2), s.h - n(37))
        s:text(Kit.days(g.streak), 14, x + n(19), s.h - n(23), { bold = true, max_w = w - n(17), sizes = { 13, 12 } })
    end
    return s:done()
end

function Fresh.goal(o, g)
    if o.size then return (o.size == "small" and goalSmall or goalTall)(o, g) end
    if not Card.wide(o) then return goalHalf(o, g) end
    local p = Card.page(o)
    local reached = g.seconds >= g.goal
    local size = floor(min(o.h, o.w * 0.4))
    local q = p:part(size + U(26), o.w - size - U(26))
    -- (on a tall card the two lines go over and under the dial too)
    local lines = o.h - size > 2 * p.line + U(24) and p or q
    lines:head(reached and _("Goal reached") or _("Today's goal"), (g.streak or 0) > 0 and flame(g.streak) or nil)
    if g.books then lines:foot(string.format(_("Books in %d"), g.books.year), string.format(_("%d of %d"), g.books.done, g.books.goal)) end
    q.top, q.bottom = lines.top, lines.bottom
    p:put(Charts.dial(size, g.seconds, g.goal), 0, lines == p and floor((p.top + p.bottom - size) / 2) or floor((o.h - size) / 2))

    -- beside the dial: what is left, or what was read over the goal
    local function fit(text)
        local t
        for _i, size_ in ipairs({ 34, 32, 30, 28, 26, 24, 22, 20, 18, 16, 14 }) do
            if t then t:free() end
            t = Card.serif(text, size_)
            if t:getSize().w <= q.w then break end
        end
        return t
    end
    local cy = (q.top + q.bottom) / 2
    if reached then
        local more = floor((g.seconds - g.goal) / 60 + 0.5)
        local check = Kit.icon("check", U(34))
        if more < 1 then
            q:put(check, 0, cy - check:getSize().h / 2)
        else
            local text = fit("+" .. Kit.duration(more * 60))
            local h = check:getSize().h + U(4) + text:getSize().h
            q:put(check, 0, cy - h / 2)
            q:put(text, 0, cy - h / 2 + check:getSize().h + U(4))
        end
    else
        local label, text = Card.quiet(_("Still to go"), 14, q.w), fit(Kit.duration(g.goal - g.seconds))
        local h = label:getSize().h + text:getSize().h - U(3)
        q:put(label, 0, cy - h / 2)
        q:put(text, 0, cy - h / 2 + label:getSize().h - U(3))
    end
    return p:done()
end

-- ── Your week ──

-- What changed since the 7 days before; the pages, when there is nothing to compare with.
local function weekDetail(wk)
    local change = (tonumber(wk.prev_seconds) or 0) > 0 and wk.seconds - wk.prev_seconds or nil
    local detail
    if change and math.abs(change) >= 30 then
        detail = (change > 0 and "+" or "\u{2212}\u{200A}") .. Kit.duration(math.abs(change))
    elseif not change and wk.pages then
        detail = string.format(wk.pages == 1 and _("%d page") or _("%d pages"), wk.pages)
    end
    return detail
end

-- The bars are at the right on a small card and under the numbers on a tall one.
local function weekLittle(o, wk, goal, items)
    local s = Card.sheet(o)
    local n, y, small = s.n, s.y, o.size == "small"
    local x, detail = n(13), weekDetail(wk)
    local w = small and n(104) or s.w - 2 * x
    local function down(v) return small and y(v + 1) or n(v) end
    s:text(_("Last 7 days"), 12, x, down(24), { max_w = w, sizes = { 11 } })
    s:figures(Kit.duration(wk.seconds), small and 27 or 28, x, down(54), w)
    if detail then s:text(detail, 13, x, down(small and 79 or 74), { bold = true, max_w = w, sizes = { 12, 11 } }) end
    local from = small and x + w + n(6) or n(9)
    local top = small and n(9) or n(82)
    s:put(Charts.bars(s.w - from - n(9), s.h - top - n(8), { items = items, goal = goal, numbers = not small }), from, top)
    return s:done()
end

function Fresh.week(o, wk, goal)
    local items = {}
    for i, d in ipairs(wk.buckets) do items[i] = { seconds = d.seconds, label = d.label, strong = d.current } end
    if o.size then return weekLittle(o, wk, goal, items) end
    local s = Card.sheet(o)
    local n, left = s.n, U(13)
    local right = s.w - left
    local detail = weekDetail(wk)
    local half = (right - left) / 2
    local taken = s:text(_("Last 7 days"), 13, right, n(27), { align = "right", max_w = half })
    if detail then taken = max(taken, s:text(detail, 14, right, n(45), { bold = true, align = "right", max_w = half })) end
    s:figures(Kit.duration(wk.seconds), 34, left, n(45), right - left - taken - n(10))

    local top = n(62)
    s:put(Charts.bars(right - left, s.h - U(11) - top, { items = items, goal = goal }), left, top)
    return s:done()
end

-- ── Reading calendar ──

-- The days of the month that starts at `first`, for Charts.days: { days, shift, goal, read, full }. read: how many have
-- reading; full: in how many the goal was reached.
local function monthOf(by_day, goal, first)
    local t = os.date("*t", first)
    local today = os.date("%Y-%m-%d")
    local count = os.date("*t", os.time{ year = t.year, month = t.month + 1, day = 0, hour = 12 }).day
    local out = { days = {}, shift = LuminaDates.weekColumn(t.wday) - 1, goal = goal, read = 0, full = 0, first = t }
    for d = 1, count do
        local key = string.format("%04d-%02d-%02d", t.year, t.month, d)
        local seconds = by_day[key] or 0
        out.days[d] = { seconds = seconds, future = key > today, today = key == today }
        if seconds > 0 then out.read = out.read + 1 end
        if goal > 0 and seconds >= goal then out.full = out.full + 1 end
    end
    return out
end

-- The letter of the i-th column (0 to 6) of a calendar.
local function letter(month, i)
    local ts = os.time{ year = month.first.year, month = month.first.month, day = 1 - month.shift + i, hour = 12 }
    return LuminaDates.format("%a", ts):match("^[%z\1-\127\194-\244][\128-\191]*"):upper()
end

-- "in December". (The names of the months come with a capital letter.)
local function inMonth(month)
    return (LuminaClock.expand(_("in %B"), os.time(month.first)):gsub("^(e[mn] )(%u)", function(a, b) return a .. b:lower() end))
end

local function letters(s, month, x, y, col)
    for i = 0, 6 do s:text(letter(month, i), 11, x + (i + 0.5) * col, y, { align = "middle" }) end
end

-- This week and the one before, whatever month they are in, for Charts.days.
local function twoWeeks(by_day, goal, month)
    local t, today = os.date("*t"), os.date("%Y-%m-%d")
    local out = { days = {}, shift = 0, goal = goal }
    local first = t.day - (month.shift + t.day - 1) % 7 - 7
    for i = 1, 14 do
        local d = os.date("*t", os.time{ year = t.year, month = t.month, day = first + i - 1, hour = 12 })
        local key = string.format("%04d-%02d-%02d", d.year, d.month, d.day)
        out.days[i] = { number = d.day, seconds = by_day[key] or 0, future = key > today, today = key == today }
    end
    return out
end

local function calendarSmall(o, month, by_day)
    local s = Card.sheet(o)
    local n, y = s.n, s.y
    local x, right = n(105), s.w - n(10)
    local col, room = (right - x) / 7, x - n(18)
    s:text(tostring(month.read), 44, n(12), y(52), { title = true, max_w = room })
    s:text(month.read == 1 and _("day read") or _("days read"), 12, n(13), y(70), { max_w = room, sizes = { 11, 10 } })
    s:text(inMonth(month), 12, n(13), y(85), { max_w = room, sizes = { 11, 10, 9 } })
    letters(s, month, x, y(20), col)
    s:put(Charts.days(right - x, n(66), twoWeeks(by_day, month.goal, month)), x, y(26))
    return s:done()
end

local function calendarTall(o, month)
    local s = Card.sheet(o)
    local n = s.n
    local x, w = n(8), s.w - 2 * n(8)
    local taken = s:text(Kit.days(month.read), 12, s.w - n(13), n(25), { align = "right" })
    local name = LuminaDates.format("%B", os.time(month.first)):gsub("^%l", string.upper)
    s:text(name, 14, n(13), n(25), { bold = true, max_w = s.w - n(32) - taken, sizes = { 13, 12, 11 } })
    letters(s, month, x, n(45), w / 7)
    s:put(Charts.days(w, s.h - n(51) - n(8), month), x, n(51))
    return s:done()
end

-- Beside another card: how many days at the left, the month at the right.
local function calendarHalf(o, month)
    local s = Card.sheet(o)
    local n = s.n
    local x, right = n(106), s.w - n(12)
    local col, room = (right - x) / 7, x - n(20)
    s:text(tostring(month.read), 54, n(12), n(66), { title = true, max_w = room })
    s:text(month.read == 1 and _("day read") or _("days read"), 12, n(14), n(85), { max_w = room, sizes = { 11, 10 } })
    s:text(inMonth(month), 12, n(14), n(101), { max_w = room, sizes = { 11, 10 } })
    local y = s.h - n(26)
    s:picture(n(13), y - n(5), n(10), n(10), function(ink) ink:disc(ink.w / 2, ink.h / 2, ink.w / 2 - 0.5, Card.BLACK) end)
    s:text(string.format(_("%d at goal"), month.full), 12, n(27), y + n(4.3), { bold = true, max_w = x - n(33), sizes = { 11, 10 } })
    letters(s, month, x, n(28), col)
    local top = n(34.5)
    s:put(Charts.days(right - x, s.h - top - n(18), month), x, top)
    return s:done()
end

-- One month in `q`, on a wide card.
local function monthIn(q, month, name)
    q:head(name:gsub("^%l", string.upper), string.format(month.read == 1 and _("%d day read") or _("%d days read"), month.read))
    local col, y = q.w / 7, q.top
    if q.h >= U(120) then
        local h = 0
        for i = 0, 6 do
            local text = Card.quiet(letter(month, i), 12)
            h = text:getSize().h
            q:middle(text, (i + 0.5) * col, y + h / 2)
        end
        y = y + h + U(1)
    end
    q:put(Charts.days(q.w, q.h - y, month), 0, y)
end

function Fresh.calendar(o, goal)
    local map = LuminaStats.heatmap(11) or {}
    local by_day, now = map.by_day or {}, os.date("*t")
    local function at(back)
        local first = os.time{ year = now.year, month = now.month - back, day = 1, hour = 12 }
        return monthOf(by_day, goal, first), LuminaDates.format("%B", first)
    end
    if o.size == "small" then return calendarSmall(o, (at(0)), by_day) end
    if o.size then return calendarTall(o, (at(0))) end
    if not Card.wide(o) then return calendarHalf(o, (at(0))) end
    local p = Card.page(o)
    if o.w < U(420) then
        monthIn(p, at(0))
    else
        local w = floor((o.w - U(30)) / 2)
        monthIn(p:part(0, w), at(1))
        monthIn(p:part(o.w - w, w), at(0))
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

-- No cover: the sentence, and its book in one line (a tall card: two).
local function quoteLittle(o, text, title, author)
    local s = Card.sheet(o)
    local n, y = s.n, s.y
    local x = n(13)
    local w = s.w - 2 * x
    if o.size == "tall" then
        local low = s.h - n(author ~= "" and 45 or 29)
        s:put(sentence(text, w, low - n(8), { s:size(18), s:size(17), s:size(16), s:size(15), s:size(14), s:size(13) }), x, n(6))
        s:text(title, 13, x, s.h - n(author ~= "" and 29 or 13), { bold = true, max_w = w, sizes = { 12 } })
        if author ~= "" then s:text(author, 12, x, s.h - n(13), { max_w = w, sizes = { 11 } }) end
        return s:done()
    end
    local foot = s.h - n(11)
    local top, room = n(4), foot - n(14) - n(4)
    local box = sentence(text, w, room, { s:size(18), s:size(17), s:size(16), s:size(15), s:size(14), s:size(13), s:size(12) })
    s:put(box, x, top + max(0, floor((room - box:getSize().h) / 2)))
    local taken = s:text(title, 12, x, foot, { bold = true, max_w = author ~= "" and floor(w * 0.66) or w, sizes = { 11 } })
    if author ~= "" and w - taken > n(60) then s:text("  ·  " .. author, 12, x + taken, foot, { max_w = w - taken, sizes = { 11 } }) end
    return s:done()
end

function Fresh.quote(o)
    local file, text = o.highlight.file, o.highlight.text
    if not OPENS[text:match("^[%z\1-\127\194-\244][\128-\191]*")] then text = "\u{201C}" .. text .. "\u{201D}" end
    local ok, meta = pcall(function() return require("lumina.ui.library_shelf").bookMeta(file) end)
    meta = ok and type(meta) == "table" and meta or {}
    local title = meta.title or file:match("([^/]+)%.[^%.]+$") or ""
    local author = type(meta.authors) == "table" and table.concat(meta.authors, ", ") or ""
    if o.size then return quoteLittle(o, text, title, author) end
    local p = Card.page(o)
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
    if o.size then
        local s = Card.sheet(o)
        local y, mid, w = s.y, s.w / 2, s.w - s.n(18)
        local time = { title = true, align = "middle", max_w = w, sizes = { 46, 42, 38, 34, 30, 26 } }
        if o.size == "small" then
            s:text(LuminaClock.timeText(now), 50, mid, y(59), time)
            s:text(dateText(_("%A, %B %e"), now), 14, mid, y(84), { align = "middle", max_w = w, sizes = { 13, 12, 11 } })
        else
            s:text(LuminaClock.expand("%A", now), 15, mid, y(52), { bold = true, align = "middle", max_w = w, sizes = { 14, 13 } })
            s:text(LuminaClock.timeText(now), 50, mid, y(123), time)
            s:text(dateText(_("%B %e"), now), 13, mid, y(165), { align = "middle", max_w = w, sizes = { 12, 11 } })
        end
        return s:done()
    end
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

-- How much was read, big, or the word that says how the book is.
local function stateAt(s, state, reading, size, x, y, w)
    if reading and state:match("^%d") then return s:figures(state, size, x, y, w) end
    return s:text(state, size * 0.6, x, y, { title = true, max_w = w, sizes = { size * 0.55, size * 0.5, size * 0.45 } })
end

-- The next volume, where the covers of other books leave it little width: two short lines, the last one on the line y.
local function upNext(s, o, x, y, w)
    s:text(_("Up next"), 12, x, y - s.n(17), { max_w = w })
    s:text(o.next_title, 14, x, y, { bold = true, max_w = w, sizes = { 13, 12 } })
end

local function bookSmall(o, state, part, reading, right)
    local s = Card.sheet(o)
    local n, y = s.n, s.y
    local cw = floor(min(s.h * 0.65, s.w * 0.4))
    s:cover(o.file, cw)
    local x = cw + n(13)
    local w = s.w - x - n(12)
    local spots
    if o.others then      -- (the two before it, at the right; the time left goes, there is no width for it)
        local most = 2 * n(40) + n(8)
        local taken
        spots, taken = Recent.put(s, o.others, s.w - n(11) - most, 0, most, s.h, { gap = n(8), bar = n(4), under = n(5), reach = n(15), right = true })
        w, right = w - taken - n(8), nil
    end
    s:title(o.title or "", { 18, 17, 16, 15, 14 }, x, y(7), w, n(45))
    if spots and o.next_title then
        upNext(s, o, x, y(88), w)
        return s:done(), cw, s.h, 0, spots
    end
    local taken = stateAt(s, state, reading, 28, x, y(74), w)
    if o.next_title then
        s:text(string.format(_("Next: %s"), o.next_title), 13, x, y(91), { bold = true, max_w = w, sizes = { 12, 11 } })
        return s:done(), cw, s.h
    end
    if right then s:text(right, 12, x + w, y(74), { align = "right", max_w = w - taken - n(9), sizes = { 11, 10 }, whole = true }) end
    s:bar(x, y(83), w, part)
    return s:done(), cw, s.h, 0, spots
end

local function bookTall(o, state, part, reading, right)
    local s = Card.sheet(o)
    local n = s.n
    local x = n(13)
    local w, foot = s.w - 2 * x, s.h - n(13)
    local cw = floor(min((foot - n(53) - x) / 1.5, s.w * 0.52))
    local ch = floor(cw * 1.5)
    s:put(Rounded.cover(o.file, cw, ch, { fill = true }), x, x)
    local number = reading and state:match("^%d")
    local spots
    if o.others then      -- (the two before it, where the big number was: it goes to the last line)
        local from = x + cw + n(8)
        spots = Recent.put(s, o.others, from, x, s.w - n(8) - from, ch, { gap = n(9), bar = n(4), under = n(4), down = true })
    elseif number then
        s:figures(state, 27, x + cw + n(9), x + ch - n(1), s.w - x - cw - n(17))
    end
    s:title(o.title or "", { 16, 15, 14 }, x, x + ch + n(4), w, n(25))
    if o.next_title then
        s:text(state, 12, x, foot - n(17), { max_w = w })
        s:text(string.format(_("Next: %s"), o.next_title), 13, x, foot, { bold = true, max_w = w, sizes = { 12, 11 } })
    else
        s:bar(x, foot - n(20), w, part)
        if spots then
            local taken = s:text(state, 13, x, foot, { bold = true, max_w = w, sizes = { 12, 11 } })
            if right then s:text(right, 12, x + w, foot, { align = "right", max_w = w - taken - n(6), sizes = { 11, 10 }, whole = true }) end
            return s:done(), cw, ch, x, spots
        end
        s:text(number and right or state, 12, x, foot, { bold = not number, max_w = w, sizes = { 11 } })
    end
    return s:done(), cw, ch, x, spots
end

-- Beside another card: the cover fills the left of the block; how much was read, big.
local function bookHalf(o, part, reading, right)
    local HomeCurrent = require("lumina.ui.home_current")
    local s = Card.sheet(o)
    local n = s.n
    local cw = floor(min(s.h * 0.615, s.w * 0.48))
    s:cover(o.file, cw)
    local x = cw + n(14)
    local w = s.w - x - n(12)
    local low = s.h - n(50)      -- where the big text stands
    local hits = { cover = Geom:new{ x = o.x - s.edge.x, y = o.y - s.edge.y, w = cw, h = s.h }, whole = true }
    if o.others then      -- the two before it, under the bar
        s:title(o.title or "", { 19, 18, 17, 16, 15, 14 }, x, n(9), w - (o.pager_w and o.pager_w + n(6) or 0), n(46))
        if o.next_title then      -- (finished, and the series goes on: a tap opens that one)
            upNext(s, o, x, n(91), w)
        else
            stateAt(s, HomeCurrent.state(o, part), reading, 28, x, n(79), w)
            s:bar(x, n(88), w, part)
        end
        local spots = Recent.put(s, o.others, x, n(104), w, s.h - n(104) - n(11), { gap = n(12), bar = n(4), under = n(5), left = true })
        hits.others = Recent.hits(spots, o.x - s.edge.x, o.y - s.edge.y)
        return s:done(), hits
    end

    local authors = type(o.authors) == "table" and table.concat(o.authors, ", ") or ""
    local top, second = n(15), authors ~= "" and n(20) or 0
    local box = Card.title(o.title or "", { s:size(19), s:size(18), s:size(17), s:size(16), s:size(15) }, w, low - n(38) - top - second, 0.24)
    s:put(box, x, top)
    if second > 0 then s:text(authors, 13, x, top + box:getSize().h + n(14), { max_w = w }) end

    local state = HomeCurrent.state(o, part)
    if reading and state:match("^%d") then
        s:figures(state, 42, x - n(1), low, w)
    else
        s:text(state, 26, x, low, { title = true, max_w = w, sizes = { 24, 22, 20, 18, 16, 14 } })
    end
    if o.next_title then      -- (finished, and the series goes on: a tap opens that one)
        s:text(_("Up next"), 12, x, s.h - n(33), { max_w = w })
        s:text(o.next_title, 14, x, s.h - n(16), { bold = true, max_w = w, sizes = { 13, 12 } })
    else
        s:bar(x, s.h - n(39), w, part)
        if right then s:text(right, 13, x, s.h - n(16), { max_w = w, sizes = { 12, 11 } }) end
    end
    return s:done(), hits
end

function Fresh.book(o)
    local HomeCurrent = require("lumina.ui.home_current")
    local part = o.done and 1 or max(0, min(1, tonumber(o.pct) or 0))
    local reading = not (o.done or o.onhold)
    local right = reading and o.seconds_left and string.format(_("%s left"), Kit.duration(o.seconds_left))
        or HomeCurrent.pageText(o, _("page %d of %d"))
    if o.size then
        local card, cw, ch, at, spots = (o.size == "small" and bookSmall or bookTall)(o, HomeCurrent.state(o, part), part, reading, right)
        at = at or 0
        return card, {
            cover = Geom:new{ x = o.x - o.edge.x + at, y = o.y - o.edge.y + at, w = cw, h = ch }, whole = true,
            others = spots and Recent.hits(spots, o.x - o.edge.x, o.y - o.edge.y),
        }
    end
    if o.others or not Card.wide(o) then return bookHalf(o, part, reading, right) end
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
