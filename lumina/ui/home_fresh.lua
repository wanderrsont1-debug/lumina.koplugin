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
-- o: { w, h, pager_w, edge }. Beside another card they are drawn on the whole grey block (Card.sheet)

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
        local tick = n(28)
        s:picture(x, mid - n(21), tick, n(22), function(ink)
            ink:line(n(3), n(10), n(9), n(16), n(1.9), Card.BLACK)
            ink:line(n(9), n(16), n(23), n(3), n(1.9), Card.BLACK)
        end)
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

function Fresh.week(o, wk, goal)
    local s = Card.sheet(o)
    local n, left = s.n, U(13)
    local right = s.w - left
    -- what changed since the 7 days before; the pages, when there is nothing to compare with
    local change = (tonumber(wk.prev_seconds) or 0) > 0 and wk.seconds - wk.prev_seconds or nil
    local detail
    if change and math.abs(change) >= 30 then
        detail = (change > 0 and "+" or "\u{2212}\u{200A}") .. Kit.duration(math.abs(change))
    elseif not change and wk.pages then
        detail = string.format(wk.pages == 1 and _("%d page") or _("%d pages"), wk.pages)
    end
    local half = (right - left) / 2
    local taken = s:text(_("Last 7 days"), 13, right, n(27), { align = "right", max_w = half })
    if detail then taken = max(taken, s:text(detail, 14, right, n(45), { bold = true, align = "right", max_w = half })) end
    s:figures(Kit.duration(wk.seconds), 34, left, n(45), right - left - taken - n(10))

    local items, top = {}, n(62)
    for i, d in ipairs(wk.buckets) do items[i] = { seconds = d.seconds, label = d.label, strong = d.current } end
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

-- Beside another card: how many days at the left, the month at the right.
local function calendarHalf(o, month)
    local s = Card.sheet(o)
    local n = s.n
    local x, right = n(106), s.w - n(12)
    local col, room = (right - x) / 7, x - n(20)
    s:text(tostring(month.read), 54, n(12), n(66), { title = true, max_w = room })
    s:text(month.read == 1 and _("day read") or _("days read"), 12, n(14), n(85), { max_w = room, sizes = { 11, 10 } })
    -- (the names of the months come with a capital letter)
    local name = LuminaClock.expand(_("in %B"), os.time(month.first)):gsub("^(e[mn] )(%u)", function(a, b) return a .. b:lower() end)
    s:text(name, 12, n(14), n(101), { max_w = room, sizes = { 11, 10 } })
    local y = s.h - n(26)
    s:picture(n(13), y - n(5), n(10), n(10), function(ink) ink:disc(ink.w / 2, ink.h / 2, ink.w / 2 - 0.5, Card.BLACK) end)
    s:text(string.format(_("%d at goal"), month.full), 12, n(27), y + n(4.3), { bold = true, max_w = x - n(33), sizes = { 11, 10 } })
    for i = 0, 6 do s:text(letter(month, i), 11, x + (i + 0.5) * col, n(28), { align = "middle" }) end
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

-- Beside another card: the cover fills the left of the block; how much was read, big.
local function bookHalf(o, part, reading, right)
    local HomeCurrent = require("lumina.ui.home_current")
    local s = Card.sheet(o)
    local n = s.n
    local cw = floor(min(s.h * 0.615, s.w * 0.48))
    s:put(LuminaWidgets.makeCover(o.file, cw, s.h, { fill = true, outline = false }), 0, 0)
    local line = LuminaWidgets.outlineWidth()
    if line > 0 then s:put(Kit.edge(line, s.h), cw - line, 0) end
    local x = cw + n(14)
    local w = s.w - x - n(12)
    local low = s.h - n(50)      -- where the big text stands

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
        s:picture(x, s.h - n(39), w, n(4), function(ink)
            ink:rect(0, 0, ink.w, ink.h, Card.TRACK, ink.h / 2)
            if part > 0 then ink:rect(0, 0, max(ink.h, ink.w * part), ink.h, Card.BLACK, ink.h / 2) end
        end)
        if right then s:text(right, 13, x, s.h - n(16), { max_w = w, sizes = { 12, 11 } }) end
    end
    return s:done(), { cover = Geom:new{ x = o.x - s.edge.x, y = o.y - s.edge.y, w = cw, h = s.h }, whole = true }
end

function Fresh.book(o)
    local HomeCurrent = require("lumina.ui.home_current")
    local part = o.done and 1 or max(0, min(1, tonumber(o.pct) or 0))
    local reading = not (o.done or o.onhold)
    local right = reading and o.seconds_left and string.format(_("%s left"), Kit.duration(o.seconds_left))
        or HomeCurrent.pageText(o, _("page %d of %d"))
    if not Card.wide(o) then return bookHalf(o, part, reading, right) end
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
