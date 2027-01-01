-- lumina/ui/stats_cards.lua — Lumina
-- What each tab of Statistics shows (general_stats.lua is the screen around it: tabs, reading the numbers, taps).
-- Every tab is told in the same order and in the same places, so the grey blocks do not move from one tab to another:
--
--   summary    what period it is, the time read, how it compares, and four numbers: a day, pages, days, books finished
--   drawing    the time of the period; its first line says the best of it, or what was tapped; its last one, three details
--   books      the ones read the most
--
-- All time has the records in the place of the drawing, and Goals the books of the year and their covers.
--
--   StatsCards.build(screen, w, h, x, y)   -> a widget w x h px, that will stand at x, y. It fills in, on the screen:
--        marks[i]                  the days of the week or of the month, or the months of the year, that can be tapped
--        prev_rect, next_rect, review_rect, goal_day_rect, goal_books_rect      where each button is (nil: there is none)
--        shelf                     { page, pages, rect } of the finished books of Goals
--        zones[name] = { rect, key }      the parts of the page: one whose key is the same did not change
--   StatsCards.forget(screen)              takes all that away
--   StatsCards.changed(before, after)      the places that are not the same any more in two lots of zones; nil: all of it
--
-- From the screen (general_stats.lua) it takes the numbers: rangeData, books, records, life, library, authors, goalData,
-- cover; and `sel` (the mark that was tapped), month_back, year_back and shelf_page.

local Blitbuffer    = require("ffi/blitbuffer")
local Geom          = require("ui/geometry")
local _             = require("lumina.i18n")
local Canvas        = require("lumina.ui.canvas")
local Card          = require("lumina.ui.home_card")
local Charts        = require("lumina.ui.charts")
local Kit           = require("lumina.ui.home_kit")
local LuminaDates   = require("lumina.data.dates")
local LuminaPrefs   = require("lumina.data.prefs")
local LuminaStats   = require("lumina.data.stats")
local LuminaWidgets = require("lumina.ui.widgets")
local Smooth        = require("lumina.ui.smooth")
local VolumeTitle   = require("lumina.ui.volume_title")

local U = Kit.U
local floor, max, min, ceil = math.floor, math.max, math.min, math.ceil
local duration = LuminaDates.duration

local PANEL, LINE = 0xEE, 0xC8
local PAD, GAP = 16, 12                         -- dp
local SUMMARY, LIST, REVIEW = 150, 158, 44      -- dp: the heights that are the same in every tab
local LIBRARY, YEAR_GOAL, MOST = 92, 142, 188
local QUIET = Blitbuffer.Color8(0x44)

local StatsCards = {}

-- ── Words ──

local function capital(str)
    local first = str:match("^[%z\1-\127\194-\244][\128-\191]*") or ""
    return first:upper() .. str:sub(#first + 1)
end

-- "10,645": with the mark of the thousands of the language.
local function count(n)
    if n == nil then return "–" end
    local s = tostring(floor(n + 0.5))
    if #s < 5 then return s end
    return (s:reverse():gsub("(%d%d%d)", "%1" .. _(",")):reverse():gsub("^%D", ""))
end

local inline, shortDay = LuminaDates.inline, LuminaDates.short

-- "Tuesday, October 7"
local function longDay(ts) return capital(inline((LuminaDates.format(_("%A, %B %e"), ts):gsub("%s+", " ")))) end

-- From a hundred hours on the minutes say nothing.
local function long(seconds) return duration(seconds >= 360000 and floor(seconds / 3600 + 0.5) * 3600 or seconds) end

local function books(n) return n == 1 and _("1 book") or string.format(_("%d books"), n) end
local function pages(n) return string.format(n == 1 and _("%d page") or _("%d pages"), n) end
local function of(a, b) return string.format(_("%s of %s"), a, b) end

local function goalSeconds() return (tonumber(LuminaPrefs.get("goal_daily_min")) or 0) * 60 end

local function perHour(n, seconds)
    if not n or seconds < 600 then return nil end
    return floor(n / (seconds / 3600) + 0.5)
end

-- ── A block ──

local Block = {}
Block.__index = Block

-- A grey block w x h that will stand at x, y of the screen.
local function block(screen, name, w, h, x, y)
    local canvas = Canvas.of(w, h)
    canvas:box(0, 0, w, h, PANEL, U(16))
    return setmetatable({ screen = screen, name = name, canvas = canvas, w = w, h = h, x = x, y = y, l = U(PAD), r = w - U(PAD) }, Block)
end

function Block:put(widget, x, y) return self.canvas:put(widget, x, y) end
function Block:right(widget, x, y) return self.canvas:put(widget, x - widget:getSize().w, y) end
function Block:line(x, y, w) self.canvas:box(x, y, w, max(1, U(1)), LINE) end

function Block:area(x, y, w, h) return Geom:new{ x = floor(self.x + x), y = floor(self.y + y), w = ceil(w), h = ceil(h) } end

-- A part of the block that is sent to the panel by itself when `key` changes.
function Block:zone(part, x, y, w, h, ...)
    local key = {}
    for i = 1, select("#", ...) do key[i] = tostring((select(i, ...))) end
    self.screen.zones[self.name .. part] = { rect = self:area(x, y, w, h), key = table.concat(key, "|") }
end

local function height(widget) return widget:getSize().h end

-- What the block is about and, at the right, the best of it or what was tapped. -> where what follows may start
function Block:head(left, right, key)
    local y = U(13)
    local r = type(right) == "string" and Kit.fit(right, { 15, 14, 13 }, (self.r - self.l) * 0.72, { bold = true }) or right
    local rw = r and r:getSize().w + U(12) or 0
    local l = Card.quiet(left, 14, self.r - self.l - rw)
    local h = max(height(l), r and height(r) or 0)
    self:put(l, self.l, y + (h - height(l)) / 2)
    if r then self:right(r, self.r, y + (h - height(r)) / 2) end
    -- (a "J" goes a little to the left of where it starts)
    self:zone(".head", self.l - U(2), y - U(2), self.r - self.l + U(4), h + U(4), left, type(right) == "string" and right or key)
    return y + h
end

-- The details under a line at the bottom of the block: { { label, value, dot = grey } }, spread over the width; the last ones
-- are left out when they do not fit. -> where what is over it has to end
function Block:foot(items)
    local w, air, made, total, key = self.r - self.l, U(16), {}, 0, {}
    for _i, it in ipairs(items) do
        if it[2] then
            local a, b = it[1] ~= "" and Card.quiet(it[1], 13) or nil, Card.strong(it[2], 13)
            local iw = (it.dot and U(14) or 0) + (a and a:getSize().w + U(5) or 0) + b:getSize().w
            if total + iw + (#made > 0 and air or 0) <= w then
                total = total + iw + (#made > 0 and air or 0)
                made[#made + 1] = { a = a, b = b, w = iw, dot = it.dot }
                key[#key + 1] = it[1] .. it[2]
            end
        end
    end
    if #made == 0 then return self.h - U(PAD) end
    local th = height(made[1].b)
    local y = self.h - U(11) - th
    local step = #made > 1 and (w - total) / (#made - 1) + air or 0
    local x = self.l
    self:line(self.l, y - U(9), w)
    for _i, m in ipairs(made) do
        local at = x
        if m.dot then
            local size = U(9)
            self:put(Smooth.picture(size, size, function(ink) ink:disc(size / 2, size / 2, size / 2, m.dot) end), at, y + (th - size) / 2)
            at = at + U(14)
        end
        if m.a then at = at + self:put(m.a, at, y) + U(5) end
        self:put(m.b, at, y)
        x = x + m.w + step
    end
    self:zone(".foot", self.l, y - U(2), w, th + U(4), unpack(key))
    return y - U(9)
end

function Block:done() return self.canvas end

-- ── The summary ──

-- The texts of a row, all of them at the biggest size that fits every one in its column.
local function alike(texts, sizes, cols, opts)
    local out = {}
    for k, size in ipairs(sizes) do
        local fits = true
        for i, str in ipairs(texts) do
            out[i] = k == #sizes and Kit.fit(str, { size }, cols[i] - U(6), opts) or Kit.text(str, size, opts)
            if out[i]:getSize().w > cols[i] - U(6) then fits = false end
        end
        if fits or k == #sizes then return out end
        for _i, t in ipairs(out) do t:free() end
    end
end

-- o: caption, big, note, figures = { { value, label } x 4 }, prev and next (true: there is one, false: the arrow is grey, nil: no
-- arrows), icon (at the right corner), side(size) -> a drawing for the left
-- note: the words, or a list of ways to say them, the best one first: the first that fits is shown
local function summary(screen, w, h, x, y, o)
    local b = block(screen, "summary", w, h, x, y)
    local left = b.l
    if o.side then
        local size = floor(min(h - 2 * U(PAD), w * 0.24))
        b:put(o.side(size), b.l, (h - size) / 2)
        left = b.l + size + U(20)
    end
    local iw = b.r - left
    local top = U(11)
    local corner = 0
    if o.prev ~= nil or o.next ~= nil then
        local size, step = U(22), U(44)
        for i, on in ipairs({ o.next, o.prev }) do
            local icon = LuminaWidgets[i == 1 and "chevronRight" or "chevronLeft"](size)
            local at = b.r - size + U(5) - (i - 1) * step
            b:put(on and icon or LuminaWidgets.faded(icon, 0), at, top)
            if on then
                screen[i == 1 and "next_rect" or "prev_rect"] = b:area(at - (step - size) / 2, 0, i == 1 and step + U(8) or step, U(46))
            end
        end
        corner = size + step
    elseif o.icon then
        b:put(Kit.icon(o.icon, U(18)), b.r - U(18), top + U(1))
        corner = U(24)
    end
    local cap = Card.quiet(o.caption, 14, iw - corner)
    b:put(cap, left, top)
    local big = Kit.fit(o.big, { 30, 27, 24, 21, 18 }, iw, { bold = true })
    local by = top + height(cap) - U(3)
    b:put(big, left, by)
    local room = iw - big:getSize().w - U(18)
    if o.note then
        local dim = { secondary = true, color = QUIET }
        local note
        local notes = type(o.note) == "table" and o.note or { o.note }
        for _i, words in ipairs(notes) do
            local t = Kit.text(words, 11, dim)
            local fits = t:getSize().w <= room
            t:free()
            if fits then
                note = Kit.fit(words, { 14, 13, 12, 11 }, room, dim)
                break
            end
        end
        -- (no room for the words: only the number)
        note = note or Kit.fit(notes[1]:match("^%S+%%") or notes[1], { 14, 13, 12 }, max(U(60), room), dim)
        b:right(note, b.r, by + big:getBaseline() - note:getBaseline())
    end
    -- the four numbers, always the same ones at the same places
    local label_h = Canvas.lineHeight(LuminaWidgets.secondaryFace(13))
    local value_h = Canvas.lineHeight(LuminaWidgets.face(18), true)
    local fy = h - U(11) - label_h - value_h + U(3)
    b:line(left, fy - U(5), iw)
    -- (a column is as wide as its words ask for, and what is left over is shared: the words are the same in every tab, so
    -- the numbers stay where they were)
    local key, cols, values, labels, whole, fx = {}, {}, {}, {}, 0, left
    for i, f in ipairs(o.figures) do
        local t = Kit.text(f[2], 13, { secondary = true })
        cols[i], values[i], labels[i] = max(U(60), t:getSize().w), f[1], f[2]
        t:free()
        whole = whole + cols[i]
        key[i] = f[1] .. f[2]
    end
    for i, col in ipairs(cols) do cols[i] = whole < iw and col + (iw - whole) / #cols or col * iw / whole end
    values = alike(values, { 18, 17, 16, 15, 14, 13, 12 }, cols, { bold = true })
    labels = alike(labels, { 13, 12, 11 }, cols, { secondary = true, color = QUIET })
    for i in ipairs(o.figures) do
        b:put(values[i], fx, fy)
        b:put(labels[i], fx, fy + value_h - U(3))
        fx = fx + cols[i]
    end
    b:zone("", 0, 0, w, h, o.caption, o.big, type(o.note) == "table" and o.note[1] or o.note, o.prev, o.next, unpack(key))
    return b:done()
end

-- The note that compares (see `summary`): "+12% vs the previous month", or nil when one of the two has no reading: there is
-- nothing to compare, as in the card of the month on Home. A month or a year that is not over is compared only up to the
-- same day, and the words say which: "+12% vs November, up to day 15", "+12% vs 2025, up to December 15". Where that is too
-- long, the short words are better than a number alone.
local function compared(d, words)
    if (d.seconds or 0) <= 0 or (d.prev_seconds or 0) <= 0 then return nil end
    local day
    if d.prev_last and d.month_ts then
        day = string.format(_("vs %s, up to day %d"), LuminaDates.inline(LuminaDates.format("%B", d.prev_last)), tonumber(os.date("%d", d.prev_last)))
    elseif d.prev_last then
        day = string.format(_("vs %s, up to %s"), os.date("%Y", d.prev_last), require("lumina.ui.home_clock").dateText(_("%B %e"), d.prev_last))
    end
    local pct = floor((d.seconds - d.prev_seconds) / d.prev_seconds * 100 + 0.5)
    local change = (pct >= 0 and "+" or "−") .. math.abs(pct) .. "% "
    return day and { change .. day, change .. words } or { change .. words }
end

-- ── The drawings ──

-- Bars, or a line, with a mark for each column, so a tap on one sends only two of them to the panel.
local function bars(b, items, top, bottom, o)
    local w = b.r - b.l
    local tag, tag_w = nil, 0
    if (o.goal or 0) > 0 then
        local a, v = Card.quiet(_("Goal"), 12), Card.strong(duration(o.goal), 12)
        tag = { a, v }
        tag_w = max(a:getSize().w, v:getSize().w) + U(10)
    end
    local chart, col, line = Charts[o.look == "line" and "line" or "bars"](w - tag_w, bottom - top, { items = items, goal = o.goal, unit = o.unit })
    b:put(chart, b.l, top)
    if tag and line then
        local th = height(tag[1])
        local ty = max(top - U(4), top + line - th)
        b:right(tag[1], b.r, ty)
        b:right(tag[2], b.r, ty + th - U(2))
    end
    for i, it in ipairs(items) do
        local cx = b.l + (i - 1) * col
        b.screen.marks[i] = not it.future and b:area(cx, top - U(8), col, bottom - top + U(14)) or nil
        b:zone(".col" .. i, cx, top, col, bottom - top, it.seconds, it.strong, it.label, o.unit)
    end
end

local function calendar(b, d, sel, top, bottom, look)
    local w = b.r - b.l
    local shift, today = (d.first_wday or 1) - 1, os.date("%Y-%m-%d")
    local days = {}
    for i, bk in ipairs(d.buckets) do days[i] = { seconds = bk.seconds or 0, future = bk.future, today = bk.key == today } end
    local col, letters = w / 7, Canvas.lineHeight(LuminaWidgets.secondaryFace(13))
    local chart, off = Charts[look == "growing" and "growing" or "month"](w, bottom - top - letters - U(3),
        { days = days, shift = shift, goal = goalSeconds(), sel = sel, minutes = look == "minutes" })
    for wday = 1, 7 do      -- (2026-12-06 was a Sunday)
        local name = LuminaDates.format("%a", os.time{ year = 2026, month = 12, day = 5 + wday, hour = 12 })
        local t = Card.quiet((name:match("^[%z\1-\127\194-\244][\128-\191]*") or ""):upper(), 13)
        b:put(t, max(b.l, b.l + (LuminaDates.weekColumn(wday) - 0.5) * col + (off or 0) - t:getSize().w / 2), top)
    end
    top = top + letters + U(3)
    local rows = ceil((shift + #days) / 7)
    b:put(chart, b.l, top)
    local rh = (bottom - top) / rows
    for i, bk in ipairs(d.buckets) do
        local n = shift + i - 1
        local cx, cy = b.l + (n % 7) * col, top + floor(n / 7) * rh
        if not bk.future then b.screen.marks[i] = b:area(cx, cy, col, rh) end
        b:zone(".day" .. i, cx, cy, col, rh, d.month_ym, days[i].seconds, sel == i)
    end
end

-- The twelve months of a year, day by day.
local function everyDay(b, d, by_day, sel, top, bottom)
    local months = {}
    for i, bk in ipairs(d.buckets) do
        months[i] = { seconds = bk.seconds, strong = sel == i or not sel and bk.current,
            name = capital((LuminaDates.format("%b", bk.ts):gsub("%.$", ""))) }
    end
    local chart, place = Charts.year(b.r - b.l, bottom - top,
        { months = months, year = d.year, goal = goalSeconds(), by_day = by_day, today = os.date("%Y-%m-%d") })
    b:put(chart, b.l, top)
    for i, bk in ipairs(d.buckets) do
        local x, y, w, h = place(i)
        if not bk.future then b.screen.marks[i] = b:area(b.l + x, top + y, w, h) end
        b:zone(".month" .. i, b.l + x, top + y, w, h, d.year, bk.seconds, months[i].strong)
    end
end

-- ── The books ──

local function info(file)
    local ok, got = pcall(function() return require("lumina.data.library").getDocInfoCached(file) end)
    return ok and got or nil
end

local function readText(i)
    if not i then return nil end
    if i.status == "complete" then return _("Finished") end
    local pct = tonumber(i.percent)
    return pct and string.format(_("%d%% read"), floor(pct * 100 + 0.5)) or nil
end

-- Who wrote it, and the same with the pages that were read.
local function authorOf(it, about)
    local author = about and type(about.authors) == "string" and about.authors:gsub("\n", ", ") or it.authors or ""
    return author, it.pages and (author ~= "" and author .. "  ·  " or "") .. pages(it.pages) or author
end

-- Rows of books between x and r: cover, title and author; time and how far the book is. They are beside the title, or under the
-- author in a tall row, where the title has the whole width.
local TALL = 90
local function bookRows(b, list, x, r, top, row_h, n)
    local ch = row_h - U(9)
    local cw = floor(ch / 1.5)
    local tx, tall = x + cw + U(12), row_h >= U(TALL)
    for i = 1, min(n, #list) do
        local it, y = list[i], top + (i - 1) * row_h
        local about = it.file and info(it.file) or nil
        local cover, bw, bh = b.screen:cover(it, cw, ch)
        b:put(cover, x + (cw - bw) / 2, y + (row_h - bh) / 2)
        local time = Card.strong(duration(it.seconds), 14)
        local far = readText(about)
        local under = far and Card.quiet(far, 13) or nil
        local author, whole = authorOf(it, about)
        if tall then
            local title, second = Card.serif(it.title or "", 16, r - tx), Card.quiet(whole, 13, r - tx)
            local ty = y + (row_h - height(title) - height(second) - U(5) - height(time)) / 2
            b:put(title, tx, ty)
            b:put(second, tx, ty + height(title))
            ty = ty + height(title) + height(second) + U(5)
            b:put(time, tx, ty)
            if under then b:right(under, r, ty + time:getBaseline() - under:getBaseline()) end
        else
            local title = Card.serif(it.title or "", 15, r - tx - time:getSize().w - U(12))
            local sub_w = r - tx - (under and under:getSize().w or 0) - U(12)
            local second = Card.quiet(whole, 13)
            if second:getSize().w > sub_w then
                second:free()
                second = Card.quiet(author, 13, sub_w)
            end
            local th, sh = height(title), height(second)
            local ty = y + (row_h - th - sh + U(1)) / 2
            b:put(title, tx, ty)
            b:right(time, r, ty + title:getBaseline() - time:getBaseline())
            b:put(second, tx, ty + th - U(1))
            if under then b:right(under, r, ty + th - U(1)) end
        end
        if i > 1 then b:line(tx, y, r - tx) end
    end
end

-- The same in two columns, for three and four of them: the time goes under the title.
local function bookCells(b, list, x, r, top, row_h)
    local air = U(24)
    local col = (r - x - air) / 2
    local ch = row_h - U(9)
    local cw = floor(ch / 1.5)
    for i = 1, min(4, #list) do
        local it, cx, y = list[i], x + ((i - 1) % 2) * (col + air), top + floor((i - 1) / 2) * row_h
        local cover, bw, bh = b.screen:cover(it, cw, ch)
        b:put(cover, cx + (cw - bw) / 2, y + (row_h - bh) / 2)
        local tx = cx + cw + U(12)
        local title = Card.serif(it.title or "", 15, cx + col - tx)
        local time = Card.strong(duration(it.seconds), 13)
        local far = readText(it.file and info(it.file) or nil)
        local ty = y + (row_h - height(title) - height(time) + U(1)) / 2
        b:put(title, tx, ty)
        ty = ty + height(title) - U(1)
        local tw = b:put(time, tx, ty)
        if far then b:put(Card.quiet("  ·  " .. far, 13, cx + col - tx - tw), tx + tw, ty) end
        if i > 2 then b:line(tx, y, cx + col - tx) end
    end
end

-- A book that is alone in its block is large: the cover beside its text, or over it when the block is taller than wide.
local function oneBook(b, it, x, r, top, room)
    local about = it.file and info(it.file) or nil
    local far, pct = readText(about), about and (about.status == "complete" and 1 or tonumber(about.percent)) or nil
    local over = room > (r - x) * 0.8
    local ch = floor(over and min(room * 0.6, U(236)) or room - U(6))
    local cw = floor(ch / 1.5)
    local tx, tr = x + cw + U(18), r
    if over then tx, tr = x + U(12), r - U(12) end
    local w = tr - tx
    local title = Card.serif(VolumeTitle.line(it.title or "", LuminaWidgets.titleFace(19), w, true), 19, w)
    local second, time = Card.quiet(select(2, authorOf(it, about)), 14, w), Card.strong(duration(it.seconds), 15)
    local bar = pct and U(13) + U(6) or 0      -- (with the air over it)
    local text_h = height(title) + height(second) + bar + U(5) + height(time)
    local y = top + (room - (over and ch + U(16) or 0) - text_h) / 2
    local cover, bw, bh = b.screen:cover(it, cw, ch)
    if over then
        b:put(cover, (x + r - bw) / 2, y + (ch - bh) / 2)
        y = y + ch + U(16)
    else
        b:put(cover, x + (cw - bw) / 2, top + (room - bh) / 2)
    end
    for _i, line in ipairs({ title, second }) do
        b:put(line, over and tx + (w - line:getSize().w) / 2 or tx, y)
        y = y + height(line)
    end
    if pct then b:put(Charts.bar(floor(w), U(6), pct), tx, y + U(13)) end
    y = y + bar + U(5)
    b:put(time, tx, y)
    if far then
        local how = Card.quiet(far, 14)
        b:right(how, tr, y + time:getBaseline() - how:getBaseline())
    end
end

local function listKey(list)
    local key = {}
    for i, it in ipairs(list or {}) do key[i] = tostring(it.title) .. ":" .. tostring(it.seconds) end
    return table.concat(key, "|")
end

local function booksBlock(screen, w, h, x, y, list, o)
    local b = block(screen, "books", w, h, x, y)
    local top = b:head(o.caption or _("Most read"), o.right) + U(5)
    list = list or {}
    if #list == 0 then
        local t = Card.quiet(o.empty or _("No reading in this period."), 14, b.r - b.l)
        b:put(t, (w - t:getSize().w) / 2, top + (h - top - U(PAD) - height(t)) / 2)
    else
        local room = h - top - U(8)
        if #list == 1 then
            oneBook(b, list[1], b.l, b.r, top, room)
        elseif #list > 2 and w >= U(420) then
            bookCells(b, list, b.l, b.r, top, floor(room / 2))
        else
            -- (a few of them share a tall block, as high rows)
            local n, most = max(1, floor(room / U(50))), #list <= 3 and room > U(240) and U(112) or U(62)
            bookRows(b, list, b.l, b.r, top, min(most, floor(room / max(2, min(n, #list)))), n)
        end
    end
    b:zone(".list", b.l, top, b.r - b.l, h - top - U(6), listKey(list))
    return b:done()
end

-- The books and the authors read the most, side by side (one under the other in a narrow block).
local function mostBlock(screen, w, h, x, y, list, authors)
    local b = block(screen, "books", w, h, x, y)
    local wide = w >= U(480)
    local split = wide and floor(b.l + (b.r - b.l) * 0.56) or b.r
    local top = b:head(_("Most read"), nil) + U(5)
    local room = (wide and h or h * 0.56) - top - U(8)
    local row_h = floor(room / 3)
    if list and #list == 1 then
        oneBook(b, list[1], b.l, split, top, room)
    else
        bookRows(b, list or {}, b.l, split, top, row_h, 3)
    end
    local ax, ay = wide and split + U(28) or b.l, wide and U(13) or h * 0.56 + U(6)
    if wide then
        b.canvas:box(split + U(14), top + U(4), max(1, U(1)), room - U(8), LINE)
    else
        b:line(b.l, ay - U(4), b.r - b.l)
        row_h = floor((h - ay - U(30)) / 3)
    end
    local cap = Card.quiet(_("Authors"), 14)
    b:put(cap, ax, ay)
    ay = ay + height(cap) + U(5)
    for i, a in ipairs(authors or {}) do
        if i > 3 then break end
        local ry = ay + (i - 1) * row_h
        local time = Card.strong(duration(a.seconds), 14)
        if wide then
            local name = Card.strong(a.name, 14, b.r - ax)
            local sub = Card.quiet(duration(a.seconds) .. "  ·  " .. books(a.books), 13, b.r - ax)
            local ty = ry + (row_h - height(name) - height(sub)) / 2
            b:put(name, ax, ty)
            b:put(sub, ax, ty + height(name) - U(1))
            time:free()
        else
            local ty = ry + (row_h - height(time)) / 2
            b:right(time, b.r, ty)
            b:put(Card.quiet(a.name, 14, b.r - ax - time:getSize().w - U(12)), ax, ty)
        end
        if i > 1 then b:line(ax, ry, b.r - ax) end
    end
    b:zone(".list", b.l, top, b.r - b.l, h - top - U(6), listKey(list))
    return b:done()
end

-- ── The tabs ──
-- Each one gives its blocks: { { name, least height (dp), draw(w, h, x, y), grow } }; the one with `grow` takes what is left.

local function figures(seconds, days_gone, n_pages, days, finished)
    return {
        { duration(seconds / max(1, days_gone)), _("Per day") },
        { count(n_pages), _("Pages") },
        { days, _("Days with reading") },
        { finished ~= nil and tostring(finished) or "–", _("Books finished") },
    }
end

-- In how many of the days the goal was reached.
local function reached(buckets)
    local goal, n = goalSeconds(), 0
    if goal <= 0 then return nil end
    for _i, bk in ipairs(buckets) do if bk.seconds >= goal then n = n + 1 end end
    return n
end

local function best(buckets)
    local top
    for _i, bk in ipairs(buckets) do if bk.seconds > 0 and (not top or bk.seconds > top.seconds) then top = bk end end
    return top
end

local TABS = {}

function TABS.week(s)
    local d = s:rangeData("week", 0)
    if not d then return nil end
    local sel = s.sel and d.buckets[s.sel]
    local streak = LuminaStats.streaks() or { current = 0, longest = 0 }
    local met, top_day = reached(d.buckets), best(d.buckets)
    local speed = perHour(d.pages, d.seconds)
    local top = s:books("week", 0) or {}
    local list = top.list
    if sel then list = top.by and top.by[sel.key] end
    return {
        { dp = SUMMARY, draw = function(w, h, x, y)
            return summary(s, w, h, x, y, {
                caption = _("Last 7 days"), big = duration(d.seconds), note = compared(d, _("vs the previous 7 days")),
                figures = figures(d.seconds, 7, d.pages, of(d.days, 7), d.finished),
            })
        end },
        { dp = 200, grow = true, draw = function(w, h, x, y)
            local b = block(s, "chart", w, h, x, y)
            local left, right = _("Reading time"), nil
            if sel then
                left = longDay(sel.ts)
                right = duration(sel.seconds) .. (sel.pages and "  ·  " .. pages(sel.pages) or "")
            elseif top_day then
                right = string.format(_("Best: %s, %s"), inline(LuminaDates.format("%A", top_day.ts)), duration(top_day.seconds))
            end
            local top = b:head(left, right) + U(9)
            local bottom = b:foot({
                { _("Streak"), Kit.days(streak.current) },
                { _("Goal reached"), met and string.format(_("%d of %d days"), met, 7) or nil },
                { _("Pace"), speed and string.format(_("%d pages / h"), speed) or nil },
            }) - U(8)
            local items = {}
            for i, bk in ipairs(d.buckets) do
                items[i] = { seconds = bk.seconds, label = bk.label, strong = (sel == bk) or (not sel and bk.current) }
            end
            bars(b, items, top, bottom, { goal = goalSeconds(), look = LuminaPrefs.choice("stats_week") })
            return b:done()
        end },
        { dp = LIST, side = true, draw = function(w, h, x, y)
            return booksBlock(s, w, h, x, y, list, {
                right = books(sel and #(list or {}) or d.books or #(list or {})), empty = sel and _("No reading on this day.") or nil })
        end },
    }
end

function TABS.month(s)
    local back = s.month_back or 0
    local d = s:rangeData("month", back)
    if not d then return nil end
    local sel = s.sel and d.buckets[s.sel]
    local met, top_day = reached(d.buckets), best(d.buckets)
    local list, speed = (s:books("month", back) or {}).list, perHour(d.pages, d.seconds)
    return {
        { dp = SUMMARY, draw = function(w, h, x, y)
            local fmt = d.month_year ~= d.current_year and "%B %Y" or "%B"
            return summary(s, w, h, x, y, {
                caption = capital(LuminaDates.format(fmt, d.month_ts)), big = duration(d.seconds),
                note = compared(d, _("vs the previous month")),
                prev = (d.min_month_ym or "") ~= "" and d.month_ym > d.min_month_ym or false, next = back > 0,
                figures = figures(d.seconds, d.elapsed_days, d.pages, of(d.days, d.elapsed_days), d.finished),
            })
        end },
        { dp = 200, grow = true, draw = function(w, h, x, y)
            local b = block(s, "chart", w, h, x, y)
            local look = LuminaPrefs.choice("stats_month")
            local left, right = look == "minutes" and _("Minutes of each day") or _("Reading days"), nil
            if sel then
                left, right = longDay(sel.ts), duration(sel.seconds)
            elseif top_day then
                right = string.format(_("Best: %s, %s"), string.format(_("day %d"), top_day.day), duration(top_day.seconds))
            end
            local top = b:head(left, right) + U(7)
            local bottom = b:foot({
                { _("Goal reached"), met and Kit.days(met) or nil, dot = 0x00 },
                { _("Read a little"), met and Kit.days(d.days - met) or nil, dot = look == "growing" and Card.BAR or Card.SOFT },
                { _("Longest streak"), Kit.days(d.best_streak or 0) },
                { _("Pace"), speed and string.format(_("%d pages / h"), speed) or nil },
            }) - U(7)
            calendar(b, d, s.sel, top, bottom, look)
            return b:done()
        end },
        { dp = LIST, side = true, draw = function(w, h, x, y)
            return booksBlock(s, w, h, x, y, list, { right = books(d.books or #(list or {})) })
        end },
    }
end

function TABS.year(s)
    local back = s.year_back or 0
    local d = s:rangeData("year", back)
    if not d then return nil end
    local sel = s.sel and d.buckets[s.sel]
    local top = s:books("year", back) or {}
    local list = top.list
    if sel then list = top.by and top.by[sel.key] end
    local finished = {}
    for _i, it in ipairs(d.finished_books or {}) do
        local key = os.date("%Y-%m", it.last)
        finished[key] = (finished[key] or 0) + 1
    end
    local now = os.date("*t")
    local top_month, speed = best(d.buckets), perHour(d.pages, d.seconds)
    local days_gone = back == 0 and now.yday or os.date("*t", os.time{ year = d.year, month = 12, day = 31, hour = 12 }).yday
    if d.year == d.min_year then
        local life = s:life()
        if life and life.first then days_gone = max(1, days_gone - os.date("*t", life.first).yday + 1) end
    end
    return {
        { dp = SUMMARY, draw = function(w, h, x, y)
            return summary(s, w, h, x, y, {
                caption = tostring(d.year), big = long(d.seconds), note = compared(d, _("vs last year")),
                prev = d.year > d.min_year, next = back > 0,
                figures = figures(d.seconds, days_gone, d.pages, of(d.days, days_gone), d.finished),
            })
        end },
        { dp = 170, grow = true, draw = function(w, h, x, y)
            local b = block(s, "chart", w, h, x, y)
            local left, right = _("Hours per month"), nil
            if sel then
                local n = finished[sel.key] or 0
                left = capital(LuminaDates.format("%B", sel.ts))
                right = duration(sel.seconds) .. (n > 0 and "  ·  " .. (n == 1 and _("1 finished") or string.format(_("%d finished"), n)) or "")
            elseif top_month then
                right = string.format(_("Best: %s, %s"), inline(LuminaDates.format("%B", top_month.ts)), duration(top_month.seconds))
            end
            local look = LuminaPrefs.choice("stats_year")
            local by_day, goal, met = look == "days" and (LuminaStats.heatmap(1) or {}).by_day or nil, goalSeconds(), nil
            if by_day and goal > 0 then
                met = 0
                for day, seconds in pairs(by_day) do if seconds >= goal and day:sub(1, 4) == tostring(d.year) then met = met + 1 end end
            end
            local top = b:head(left, right) + U(9)
            local bottom = b:foot({
                { _("Goal reached"), met and Kit.days(met) or nil, dot = 0x00 },
                { _("Longest streak"), Kit.days(d.best_streak or 0) },
                { _("Best day"), d.best_day_ts and shortDay(d.best_day_ts) .. ", " .. duration(d.best_day_secs) or nil },
                { _("Pace"), speed and string.format(_("%d pages / h"), speed) or nil },
            }) - U(8)
            if by_day then
                everyDay(b, d, by_day, s.sel, top, bottom)
                return b:done()
            end
            local items = {}
            for i, bk in ipairs(d.buckets) do
                items[i] = { seconds = bk.seconds, future = bk.future,
                    label = (LuminaDates.format("%b", bk.ts):match("^[%z\1-\127\194-\244][\128-\191]*") or ""):upper(),
                    strong = (sel == bk) or (not sel and bk.current) }
            end
            bars(b, items, top, bottom, { unit = 3600, look = look })
            return b:done()
        end },
        { dp = LIST, side = true, draw = function(w, h, x, y)
            return booksBlock(s, w, h, x, y, list, { right = books(sel and #(list or {}) or d.books or #(list or {})),
                empty = sel and _("No reading in this month.") or nil })
        end },
        { dp = REVIEW, side = true, draw = function(w, h, x, y)
            s.review_rect = Geom:new{ x = x, y = y, w = w, h = h }
            local canvas = Canvas.of(w, h)
            canvas:box(0, 0, w, h, 0x00, U(16))
            local t = Kit.text(_("Your year of reading"), 16, { bold = true, color = Blitbuffer.COLOR_WHITE, max_width = w - U(60) })
            canvas:put(t, U(18), (h - height(t)) / 2)
            canvas:put(LuminaWidgets.inverted(LuminaWidgets.chevronRight(U(20))), w - U(34), (h - U(20)) / 2)
            return canvas
        end },
    }
end

-- The best of all the reading, two by two: how much and when, and under it what it is.
local function recordsBlock(screen, w, h, x, y, best)
    local b = block(screen, "chart", w, h, x, y)
    local top = b:head(_("Your records")) + U(5)
    local function month(ts) return inline(LuminaDates.format("%b %Y", ts)) end
    local run, days = best.streak, shortDay(best.streak.to) .. os.date(" %Y", best.streak.to)
    if run.days > 1 then
        local same = os.date("%Y-%m", run.from) == os.date("%Y-%m", run.to)
        days = (same and tostring(os.date("*t", run.from).day) or shortDay(run.from)) .. " – " .. days
    end
    local items = {
        { "trophy", duration(best.day.seconds), shortDay(best.day.ts) .. os.date(" %Y", best.day.ts), _("Best day") },
        { "calendar-days", long(best.month.seconds), month(best.month.ts), _("Best month") },
        { "flame", Kit.days(run.days), days, _("Longest streak") },
        { "book-check", best.books and books(best.books.n) or "–", best.books and month(best.books.ts) or "", _("Most books in a month") },
    }
    local air, size = U(28), U(22)
    local col, row = (b.r - b.l - air) / 2, (h - top - U(8)) / 2
    local high = row >= U(84)      -- (there is room for the date on a line of its own)
    for i, it in ipairs(items) do
        local cx, cy = b.l + ((i - 1) % 2) * (col + air), top + floor((i - 1) / 2) * row
        local tx, r = cx + size + U(14), cx + col
        local when = Kit.fit(it[3], { 13, 12, 11 }, (r - tx) * (high and 1 or 0.62), { secondary = true, color = QUIET })
        local much = Kit.fit(it[2], { 18, 17, 16, 15, 14 }, r - tx - (high and 0 or when:getSize().w + U(8)), { bold = true })
        local what = Kit.fit(it[4], { 13, 12, 11 }, r - tx, { secondary = true, color = QUIET })
        local mh, wh = height(much) - U(3), height(what)
        local ty = cy + (row - mh - wh - (high and wh or 0)) / 2
        b:put(Kit.icon(it[1], size), cx, cy + (row - size) / 2)
        b:put(much, tx, ty)
        b:put(what, tx, ty + mh)
        if high then b:put(when, tx, ty + mh + wh) else b:right(when, r, ty + much:getBaseline() - when:getBaseline()) end
        if i > 2 then b:line(tx, cy, r - tx) end
    end
    b:zone("", 0, 0, w, h, "records")
    return b:done()
end

function TABS.all(s)
    local life, lib, best_of = s:life(), s:library(), s:records()
    if not life or not best_of then return nil end
    local days_gone = life.first and floor((os.time() - life.first) / 86400 + 0.5) + 1 or 1
    return {
        { dp = SUMMARY, draw = function(w, h, x, y)
            return summary(s, w, h, x, y, {
                caption = _("All your reading"), big = long(life.seconds),
                note = life.first and string.format(_("Since %s"), inline(LuminaDates.format(_("%B %Y"), life.first))) or nil,
                figures = figures(life.seconds, days_gone, life.pages, of(life.days, days_gone), lib and lib.finished or nil),
            })
        end },
        { dp = 172, grow = true, draw = function(w, h, x, y) return recordsBlock(s, w, h, x, y, best_of) end },
        { dp = MOST, side = true, side_grow = true, draw = function(w, h, x, y) return mostBlock(s, w, h, x, y, (s:books("all", 0) or {}).list, s:authors()) end },
        lib and { dp = LIBRARY, side = true, draw = function(w, h, x, y)
            local b = block(s, "library", w, h, x, y)
            local top = b:head(_("Your library"), books(lib.total)) + U(9)
            local parts = { { _("Finished books"), lib.finished, 0x00 }, { _("Reading"), lib.reading, 0x70 },
                { _("On hold"), lib.onhold, 0xA4 }, { _("Not started"), lib.unread, 0xD0 } }
            local bw = b.r - b.l
            b:put(Smooth.picture(bw, U(10), function(ink)
                local n, x0, air = 0, 0, U(2)
                for _i, p in ipairs(parts) do if p[2] > 0 then n = n + 1 end end
                local room = ink.w - (n - 1) * air - n * U(5)
                for _i, p in ipairs(parts) do
                    if p[2] > 0 then
                        local pw = U(5) + room * p[2] / lib.total
                        ink:rect(x0, 0, pw, ink.h, p[3], U(3))
                        x0 = x0 + pw + air
                    end
                end
            end), b.l, top)
            -- what each colour is, in one line; two by two in a narrow block
            local y0, made, total_w = top + U(10) + U(8), {}, 0
            for size = 13, 11, -1 do
                for i, m in ipairs(made) do m[1]:free() m[2]:free() made[i] = nil end
                total_w = 0
                for i, p in ipairs(parts) do
                    local a, v = Card.quiet(p[1], size), Card.strong(tostring(p[2]), size)
                    made[i] = { a, v, p[3], U(14) + a:getSize().w + U(5) + v:getSize().w }
                    total_w = total_w + made[i][4]
                end
                if total_w + 3 * U(7) <= bw then break end
            end
            local pairs_of = total_w + 3 * U(4) > bw
            local step, x0 = max(U(4), (bw - total_w) / (#made - 1)), b.l
            for i, m in ipairs(made) do
                local size, th = U(9), height(m[1])
                if pairs_of then
                    x0 = b.l + (i - 1) % 2 * bw / 2
                    y0 = top + U(10) + (i > 2 and U(15) or 0)      -- (a line of letters has its own air over it)
                end
                b:put(Smooth.picture(size, size, function(ink) ink:disc(size / 2, size / 2, size / 2, m[3]) end), x0, y0 + (th - size) / 2)
                b:put(m[1], x0 + U(14), y0)
                b:put(m[2], x0 + U(14) + m[1]:getSize().w + U(5), y0)
                x0 = x0 + m[4] + step
            end
            b:zone("", 0, 0, w, h, "library")
            return b:done()
        end } or nil,
    }
end

-- The covers of the books finished in the year and an empty place for each one that is missing to reach the goal.
local function shelf(s, w, h, x, y, list, goal, year)
    local b = block(s, "books", w, h, x, y)
    local places = max(goal, #list)
    local bw, air, board = b.r - b.l, U(12), U(8)
    local head_h = U(13) + Canvas.lineHeight(LuminaWidgets.secondaryFace(14)) + U(8)
    local room = h - head_h - U(PAD)
    -- as many boards as show all the places with the biggest covers; when they would be too small, pages of two boards
    local function widthFor(rows, cols)
        return floor(min((bw + air) / cols - air, ((room - (rows - 1) * U(12)) / rows - board) / 1.5))
    end
    local rows, cols, cw = 1, 1, 0
    for n = 1, 3 do
        local c = max(4, ceil(places / n))
        local wide = widthFor(n, c)
        if wide > cw then rows, cols, cw = n, c, wide end
    end
    if cw < U(44) then
        rows, cols = room >= U(210) and 2 or 1, 6
        cw = widthFor(rows, cols)
    end
    cw = min(cw, U(100))
    local ch = floor(cw * 1.5)
    local per = rows * cols
    local n_pages = max(1, ceil(places / per))
    s.shelf_page = max(1, min(s.shelf_page or 1, n_pages))
    local page = s.shelf_page
    b:head(string.format(_("Finished in %d"), year), n_pages > 1 and of(page, n_pages) or nil)
    local step = (bw - cols * cw) / max(1, cols - 1)
    local v_air = rows > 1 and min(U(20), (room - rows * (ch + board)) / (rows - 1)) or 0
    for r = 1, rows do
        local cy = head_h + (r - 1) * (ch + board + max(U(8), v_air))
        for c = 1, cols do
            local i = (page - 1) * per + (r - 1) * cols + c
            local cx = b.l + (c - 1) * (cw + step)
            if list[i] then
                local cover, gw, gh = s:cover(list[i], cw, ch)
                b:put(cover, cx + (cw - gw) / 2, cy + ch - gh)
            elseif i <= places then
                b.canvas:box(cx, cy, cw, ch, 0xDA, U(4))
                b.canvas:box(cx + U(1), cy + U(1), cw - 2 * U(1), ch - 2 * U(1), 0xE8, U(4))
            end
        end
        b.canvas:box(b.l, cy + ch, bw, floor(board * 0.4), 0xC4)
        b.canvas:box(b.l, cy + ch + floor(board * 0.4), bw, board - floor(board * 0.4), 0xA8)
    end
    s.shelf = { pages = n_pages, page = page, rect = b:area(0, 0, w, h) }
    b:zone(".list", b.l, head_h, bw, h - head_h - U(6), #list, goal, page)
    return b:done()
end

function TABS.goals(s)
    local g = s:goalData()
    local wk, yr = g and g.week, g and g.year
    if not wk or not yr then return nil end
    local goal_s, today_s = max(60, goalSeconds()), 0
    for _i, bk in ipairs(wk.buckets) do if bk.current then today_s = bk.seconds end end
    local streak = LuminaStats.streaks() or { current = 0, longest = 0 }
    local mo = s:rangeData("month", 0)
    local goal, done, now = tonumber(LuminaPrefs.get("goal_year_books")) or 12, yr.finished or 0, os.date("*t")
    local ydays = os.date("*t", os.time{ year = now.year, month = 12, day = 31, hour = 12 }).yday
    local diff = done - floor(goal * now.yday / ydays + 0.5)
    local pace = done >= goal and _("Goal reached") or diff > 0 and string.format(_("%d ahead of pace"), diff)
        or diff < 0 and string.format(_("%d behind pace"), -diff) or _("On pace")
    return {
        { dp = SUMMARY, draw = function(w, h, x, y)
            s.goal_day_rect = Geom:new{ x = x, y = y, w = w, h = h }
            local over = floor((today_s - goal_s) / 60 + 0.5)
            return summary(s, w, h, x, y, {
                caption = _("Daily goal"), icon = "pencil",
                big = today_s >= goal_s and _("Goal reached") or string.format(_("%s to go"), duration(goal_s - today_s)),
                note = today_s >= goal_s and over > 0 and "+" .. duration(over * 60) or nil,
                side = function(size) return Charts.dial(size, today_s, goal_s) end,
                figures = {
                    { Kit.days(streak.current), _("Streak") }, { Kit.days(streak.longest), _("Record") },
                    { of(reached(wk.buckets) or 0, 7), _("In the week") },
                    { mo and of(reached(mo.buckets) or 0, mo.elapsed_days) or "–", _("In the month") },
                },
            })
        end },
        { dp = YEAR_GOAL, draw = function(w, h, x, y)
            s.goal_books_rect = Geom:new{ x = x, y = y, w = w, h = h }
            local b = block(s, "chart", w, h, x, y)
            local top = b:head(string.format(_("Books in %d"), yr.year or now.year), Kit.icon("pencil", U(18)), "pencil")
            local big = Kit.fit(of(done, goal), { 30, 27, 24 }, (b.r - b.l) * 0.6, { bold = true })
            b:put(big, b.l, top - U(2))
            local note = Card.quiet(pace, 14)
            b:right(note, b.r, top - U(2) + big:getBaseline() - note:getBaseline())
            b:put(Charts.bar(b.r - b.l, U(8), done / max(1, goal)), b.l, top + height(big) + U(3))
            local each = done > 0 and floor(now.yday / done + 0.5) or nil
            b:foot({
                { _("Pace"), each and string.format(each == 1 and _("one book a day") or _("one book every %d days"), each) or nil },
                { _("At this pace"), done > 0 and string.format(_("%s by the end of the year"), books(floor(done * ydays / now.yday + 0.5))) or nil },
            })
            b:zone("", 0, 0, w, h, done, goal)
            return b:done()
        end },
        { dp = 250, side = true, grow = true, draw = function(w, h, x, y)
            return shelf(s, w, h, x, y, yr.finished_books or {}, goal, yr.year or now.year)
        end },
    }
end

-- ── The page ──

function StatsCards.forget(s)
    s.marks, s.zones, s.shelf = {}, nil, nil
    s.prev_rect, s.next_rect, s.review_rect, s.goal_day_rect, s.goal_books_rect = nil, nil, nil, nil, nil
end

function StatsCards.changed(before, after)
    if not before or not after then return nil end
    local out = {}
    for name, zone in pairs(after) do
        local old = before[name]
        if not old then return nil end
        if old.key ~= zone.key or old.rect ~= zone.rect then
            out[#out + 1] = zone.rect
            if old.rect ~= zone.rect then out[#out + 1] = old.rect end
        end
    end
    for name in pairs(before) do if not after[name] then return nil end end
    return out
end

function StatsCards.build(s, w, h, x, y)
    StatsCards.forget(s)
    s.zones = {}
    local list = TABS[s.tab](s)
    local canvas, gap = Canvas.of(w, h), U(GAP)
    if not list then
        local t = Card.quiet(_("Nothing to show yet."), 15)
        canvas:put(t, (w - t:getSize().w) / 2, h / 3)
        return canvas
    end
    -- one under the other; on a wide and low screen the books go beside the rest
    local columns = {}
    if w >= U(700) and s.tab == "goals" then
        local half, low = floor((w - gap) * 0.58), U(SUMMARY)
        canvas:put(list[1].draw(half, low, x, y), 0, 0)
        canvas:put(list[2].draw(w - gap - half, low, x + half + gap, y), half + gap, 0)
        canvas:put(list[3].draw(w, h - low - gap, x, y + low + gap), 0, low + gap)
        return canvas
    end
    if w >= U(700) then
        local lw = floor((w - gap) * 0.54)
        columns[1], columns[2] = { x = 0, w = lw }, { x = lw + gap, w = w - lw - gap }
        for _i, c in ipairs(list) do
            local to = columns[c.side and 2 or 1]
            to[#to + 1] = c
        end
    else
        columns[1] = { x = 0, w = w }
        for _i, c in ipairs(list) do columns[1][#columns[1] + 1] = c end
    end
    for _c, col in ipairs(columns) do
        local least, growing = (#col - 1) * gap, nil
        for _i, c in ipairs(col) do
            least = least + U(c.dp)
            if c.grow or c.side_grow and #columns > 1 then growing = c end
        end
        growing = growing or #columns > 1 and col[1] or nil
        local at, left = 0, h - least
        for _i, c in ipairs(col) do
            local ch = U(c.dp) + (c == growing and left or 0)
            canvas:put(c.draw(col.w, ch, x + col.x, y + at), col.x, at)
            at = at + ch + gap
        end
    end
    return canvas
end

return StatsCards
