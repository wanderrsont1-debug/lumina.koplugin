-- lumina/ui/home_finish.lua — Lumina
-- The "End of the book" card: a view of the top of Home (Settings > Home > Top of Home), off by default. The day the
-- current book ends at the pace of the last days (data/book_end.lua), and the way there: what was read, day by day, and
-- what is left.
--
--   You finish Emma on
--   January 3
--   Sunday, in 10 days
--        ___---···o
--   4 h 30 min left      27 min / day
--
-- Beside another card the drawing goes from one edge of the grey block to the other.
-- HomeFinish.build{ w, h, pager_w, edge, size, file } returns the widget; file: the current book. HomeFinish.line(o) is the one of the
-- top of Home in one line.

local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan  = require("ui/widget/horizontalspan")
local TextBoxWidget   = require("ui/widget/textboxwidget")
local Blitbuffer      = require("ffi/blitbuffer")
local _               = require("lumina.i18n")
local BookEnd         = require("lumina.data.book_end")
local CurrentBook     = require("lumina.data.current_book")
local LuminaClock     = require("lumina.data.clock")
local LuminaWidgets   = require("lumina.ui.widgets")
local Card            = require("lumina.ui.home_card")
local Kit             = require("lumina.ui.home_kit")

local U = Kit.U
local max, min = math.max, math.min

local HomeFinish = {}

HomeFinish.signature = Kit.statsSignature

function HomeFinish.load() end

local function dateOf(ts) return require("lumina.ui.home_clock").dateText(_("%B %e"), ts) end

-- "today", "tomorrow", "January 3", and with the year when it is far.
local function when(plan)
    if plan.days == 0 then return _("today") end
    if plan.days == 1 then return _("tomorrow") end
    local text = dateOf(plan.date)
    return plan.days > 300 and text .. " " .. os.date("%Y", plan.date) or text
end

-- With the title of the book in its place, or without it when it does not fit in `edge`.
local function heading(edge, pattern, title, plain)
    local text = string.format(pattern, title)
    for _i, size in ipairs({ 14, 13 }) do
        local t = Card.quiet(text, size)
        local fits = t:getSize().w <= edge
        t:free()
        if fits then return text end
    end
    return plain
end

-- What goes over the day, and the line under it.
local function texts(plan, edge)
    if plan.days < 2 then
        return heading(edge, _("You finish %s"), plan.title, _("You finish this book")),
            require("lumina.ui.home_clock").dateText(_("%A, %B %e"), plan.date)
    end
    return heading(edge, _("You finish %s on"), plan.title, _("You finish this book on")),
        string.format(_("%s, in %d days"), LuminaClock.expand("%A", plan.date), plan.days)
end

-- The part that was read, in grey under a line, and dots up to the end. `bleed`: the picture is as wide as the block, so
-- the line starts at its edge and the end is that far from the other one.
local function way(p, x, y, w, h, plan, bleed)
    local r, thin = U(5), max(1, U(1.5))
    p:picture(x, y, w, h, function(ink)
        local left = bleed and 0 or r
        local W, H = ink.w - left - r - (bleed or U(2)), ink.h - 2 * r
        local points = plan.points
        local function px(d) return left + W * d / plan.total end
        local function py(part) return r + H * (1 - part) end
        local bottom = ink.h - r
        for i = 1, #points - 1 do
            local a, b = points[i], points[i + 1]
            local xa, xb, ya, yb = px(a.day), px(b.day), py(a.part), py(b.part)
            if xb > xa then
                ink:columns(xa, xb - math.floor(xa), bottom, Card.SOFT, function(cx)
                    return ya + (yb - ya) * max(0, min(1, (cx - xa) / (xb - xa)))
                end)
            end
        end
        ink:rect(0, bottom, ink.w, max(2, U(1)), 0x9C)
        for i = 1, #points - 1 do
            local a, b = points[i], points[i + 1]
            ink:line(px(a.day), py(a.part), px(b.day), py(b.part), thin, Card.BLACK)
        end
        local last = points[#points]
        local x0, y0, x1, y1 = px(last.day), py(last.part), px(plan.total), py(1)
        local far = math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2)
        for d = r + U(6), far - r - U(3), U(7) do
            ink:disc(x0 + (x1 - x0) * d / far, y0 + (y1 - y0) * d / far, thin, 0x55)
        end
        ink:disc(x0, y0, r, Card.BLACK)
        ink:disc(x1, y1, r, Card.BLACK)
        ink:disc(x1, y1, r - max(2, U(1.8)), 0xEE)
    end)
end

-- Beside another card.
local function half(o, plan)
    local s = Card.sheet(o)
    local n, x = s.n, U(13)
    local right = s.w - x
    local first = right - x - (o.pager_w and o.pager_w + U(10) or 0)      -- (the marks of the views may be on that line)
    local over, under = texts(plan, first)
    s:text(over, 14, x, n(27), { max_w = first, sizes = { 13 } })
    s:text(when(plan), 31, x - n(1), n(60), { title = true, max_w = right - x, sizes = { 29, 27, 25, 23, 21, 19, 17 } })
    s:text(under, 14, x, n(81), { max_w = right - x, sizes = { 13, 12 } })
    local foot = s.h - n(14)
    local left = s:text(string.format(_("%s left"), Kit.duration(plan.left)), 14, x, foot, { max_w = right - x })
    local pace = string.format(_("%s / day"), Kit.duration(plan.pace))
    s:text(pace, 14, right, foot, { align = "right", max_w = right - x - left - n(8), sizes = { 13, 12 } })
    local top = n(90)
    way(s, 0, top, s.w, foot - n(17) - top, plan, U(13))
    return s:done()
end

-- With other two or three cards beside it.
local function little(o, plan)
    local s = Card.sheet(o)
    local n, x = s.n, U(13)
    local w, small = s.w - 2 * x, o.size == "small"
    local soon = plan.days < 2
    -- (the day of the week is only on the tall one; the other says in how many days, at the end of the first line)
    local days = small and not soon and s:text(string.format(_("in %d days"), plan.days), 12, s.w - x, n(20), { align = "right", sizes = { 11 } }) + n(10) or 0
    local over = heading(w - days, soon and _("You finish %s") or _("You finish %s on"), plan.title, soon and _("You finish this book") or _("You finish on"))
    if small then way(s, 0, n(48), s.w, s.h - n(48) - n(7), plan, x) end
    s:text(over, 13, x, n(small and 20 or 24), { max_w = w - days, sizes = { 12, 11 } })
    s:text(when(plan), 23, x - n(1), n(small and 45 or 51), { title = true, max_w = w, sizes = { 21, 19, 18, 17, 16, 15, 14, 13, 12 } })
    if small then return s:done() end
    local _over, under = texts(plan, w)
    if s:text(soon and dateOf(plan.date) or under, 12, x, n(70), { max_w = w, sizes = { 11, 10 }, whole = true }) == 0 then
        s:text(string.format(_("in %d days"), plan.days), 12, x, n(70), { max_w = w, sizes = { 11, 10 } })      -- (no room for the day of the week)
    end
    local top, foot = n(80), s.h - n(13)
    way(s, 0, top, s.w, foot - n(17) - top, plan, x)
    s:text(string.format(_("%s left"), Kit.duration(plan.left)), 12, x, foot, { max_w = w, sizes = { 11 } })
    return s:done()
end

-- The same for a book that is finished or on hold: there is no way to draw.
local function littleStill(o, plan)
    local s = Card.sheet(o)
    local n, x = s.n, s.n(13)
    local w, small, ended = s.w - 2 * x, o.size == "small", plan.state == "done" and plan.date
    local over = ended and heading(w, _("You finished %s on"), plan.title, _("You finished this book on")) or plan.title
    local under
    if ended then under = LuminaClock.expand("%A", plan.date)
    elseif plan.date then under = string.format(_("Last read on %s"), dateOf(plan.date)) end
    local big = ended and dateOf(plan.date) or plan.state == "onhold" and _("On hold") or _("Finished")
    local y = small and s.y(54) or 0
    if small then
        s:text(over, 13, x, s.y(24), { max_w = w, sizes = { 12, 11 } })
    else
        y = n(12) + s:lines(over, 13, x, n(12), w) + n(29)
    end
    s:text(big, 26, x - n(1), y, { title = true, max_w = w, sizes = { 24, 22, 20, 18, 16, 14 } })
    if under and small then s:text(under, 13, x, s.y(79), { max_w = w, sizes = { 12, 11 } }) end
    if small then return s:done() end
    if under then s:lines(under, 13, x, y + n(8), w) end
    local foot = s.h - n(13)
    if ended then
        local taken = s:text(string.format(_("%s of reading"), Kit.duration(plan.spent)), 12, x, foot, { max_w = w, sizes = { 11 } })
        s:text(Kit.days(plan.days), 12, x + w, foot, { align = "right", max_w = w - taken - n(8), sizes = { 11 }, whole = true })
    elseif plan.left then
        s:text(string.format(_("%s left"), Kit.duration(plan.left)), 12, x, foot, { max_w = w, sizes = { 11 } })
    end
    return s:done()
end

function HomeFinish.build(o)
    local book = CurrentBook.get(o.file)
    local plan = BookEnd.plan(book)
    if o.size and plan.state == "going" then return little(o, plan) end
    if o.size and (plan.state == "done" or plan.state == "onhold") then return littleStill(o, plan) end
    if plan.state == "going" and not Card.wide(o) then return half(o, plan) end
    local p = Card.page(o)
    local function room(q) return q.w - (q.marks and q.marks + U(10) or 0) end
    local beside = o.w >= U(420)      -- (a low card beside another one has no room for the texts and the drawing side by side)
    local q = beside and plan.state == "going" and p:part(0, math.floor(o.w * 0.46)) or p
    local SIZES = beside and { 38, 36, 34, 32, 30, 28, 26, 24, 22, 20, 18 } or { 32, 30, 28, 26, 24, 22, 20, 18 }
    local under
    if plan.state == "going" then
        local over
        over, under = texts(plan, room(q))
        q:head(over)
        q:foot(string.format(_("%s left"), Kit.duration(plan.left)), string.format(_("%s / day"), Kit.duration(plan.pace)))
    elseif plan.state == "done" and plan.date then
        q:head(heading(room(q), _("You finished %s on"), plan.title, _("You finished this book on")))
        under = LuminaClock.expand("%A", plan.date)
        q:foot(string.format(_("%s of reading"), Kit.duration(plan.spent)), Kit.days(plan.days))
    else
        q:head(plan.title)
        if plan.state == "done" then
            under = nil      -- (the statistics know nothing of it)
        elseif plan.state == "onhold" then
            under = plan.date and string.format(_("Last read on %s"), dateOf(plan.date)) or nil
            q:foot(plan.left and string.format(_("%s left"), Kit.duration(plan.left)))
        else
            local text = TextBoxWidget:new{
                text = _("Read a little more to see when you finish it."), face = LuminaWidgets.secondaryFace(16),
                width = math.min(q.w, U(300)), bgcolor = Kit.PANEL,
            }
            q:put(text, 0, q.top + max(0, (q.h - q.top - text:getSize().h) / 2 - U(6)))
            return p:done()
        end
    end

    local text = plan.state == "going" and when(plan) or plan.state == "onhold" and _("On hold")
        or plan.date and dateOf(plan.date) or _("Finished")
    local big
    for _i, size in ipairs(SIZES) do
        if big then big:free() end
        big = Card.serif(text, size, size == SIZES[#SIZES] and q.w or nil)
        if big:getSize().w <= q.w then break end
    end
    local small = under and Card.quiet(under, 14, q.w)
    local bh, sh = big:getSize().h, small and small:getSize().h or 0
    local draws = plan.state == "going" and not beside and q.bottom - q.top - bh - sh >= U(24)
    -- (with nothing under them, the two lines are in the middle)
    local y = draws and q.top - U(5) or q.top + max(-U(5), (q.bottom - q.top - bh - sh) / 2 - U(3))
    q:put(big, 0, y)
    y = y + bh - U(5)
    if small then q:put(small, 0, y) end
    y = y + sh
    if draws then
        way(q, 0, y + U(5), q.w, q.bottom - U(1) - y - U(5), plan)
    elseif beside and plan.state == "going" then
        local x = q.w + U(20)
        way(p, x, p.marks and U(26) or 0, o.w - x, o.h - (p.marks and U(26) or 0), plan)
    end
    return p:done()
end

function HomeFinish.line(o)
    local plan = BookEnd.plan(CurrentBook.get(o.file))
    local text, label = "—", _("end of the book")
    if plan.state == "going" then
        text = when(plan)
    elseif plan.state == "onhold" then
        text = _("On hold")
    elseif plan.state == "done" then
        text, label = plan.date and dateOf(plan.date) or _("Finished"), plan.date and _("Finished") or label
    end
    return HorizontalGroup:new{
        align = "center", Kit.text(text, 16, { bold = true }), HorizontalSpan:new{ width = U(8) },
        Kit.text(label, 14, { secondary = true, color = Blitbuffer.Color8(0x44) }),
    }
end

return HomeFinish
