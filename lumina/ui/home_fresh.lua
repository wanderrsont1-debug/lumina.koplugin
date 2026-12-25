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

function Fresh.goal(o, g)
    local p = Card.page(o)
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
    p:put(Charts.goalRing(size, g.seconds, g.goal), 0, y)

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

    local items = {}
    for i, d in ipairs(wk.buckets) do items[i] = { seconds = d.seconds, label = d.label, strong = d.current } end
    p:put(Charts.bars(p.w, p.bottom + (foot and U(4) or 0) - p.top, { items = items, goal = goal }), 0, p.top)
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
    local read, days = 0, {}
    for d = 1, count do
        local key = string.format("%04d-%02d-%02d", t.year, t.month, d)
        days[d] = { seconds = by_day[key] or 0, future = key > today, today = key == today }
        if days[d].seconds > 0 then read = read + 1 end
    end
    q:head(LuminaDates.format("%B", first):gsub("^%l", string.upper), string.format(read == 1 and _("%d day read") or _("%d days read"), read))

    local col = q.w / 7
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
    q:put(Charts.month(q.w, q.h - y, { days = days, shift = shift, goal = goal }), 0, y)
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
