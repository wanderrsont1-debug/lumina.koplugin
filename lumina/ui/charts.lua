-- lumina/ui/charts.lua — Lumina
-- The drawings of the reading time, the same ones wherever they are: the cards at the top of Home, Statistics and Book Details.
-- Black is what matters (today, a day that reached the goal), grey is the rest.
--
--   Charts.bars(w, h, o)               a bar for each of o.items = { { seconds, label, strong } }, its minutes over it and
--                                      `label` under it. o.goal: seconds, a dotted line; o.numbers = false: no minutes.
--                                      Returns the widget, the width of a column and the height of the line (or nil)
--   Charts.goalRing(size, seconds, goal)   how much of the goal of the day was read, with the minutes inside
--   Charts.dial(size, seconds, goal)   the same with a mark for each minute of the goal (more minutes in each when it is over an
--                                      hour), black when it was read: the card of Home
--   Charts.month(w, h, o)              the days of a month, o.days = { { seconds, future, today } }; o.shift: empty places
--                                      before the 1st; o.goal; o.sel: the day that was tapped; o.minutes = true: the minutes
--                                      of each day in place of its number
--   Charts.days(w, h, o)               the same days, each one in a circle of its own, darker the more was read: under half of the
--                                      goal, over it, and black when it was reached. o: days, shift, goal; the card of Home
--   Charts.hours(w, h, o)              a line over the 24 values of o.values, o.most the highest; o.focus: the hour marked
--   Charts.bar(w, h, part)             how far something is
-- They stand on the grey of the cards (see smooth.lua).

local Blitbuffer = require("ffi/blitbuffer")
local _          = require("lumina.i18n")
local Canvas     = require("lumina.ui.canvas")
local Card       = require("lumina.ui.home_card")
local Kit        = require("lumina.ui.home_kit")
local Smooth     = require("lumina.ui.smooth")

local U = Kit.U
local floor, max, min = math.floor, math.max, math.min
local PANEL = 0xEE
local LITTLE, HALF = 0xCC, 0x99      -- a day with reading that did not reach the goal: under the half of it, and over

local Charts = {}

local function middle(page, widget, cx, cy)
    local s = widget:getSize()
    page:put(widget, cx - s.w / 2, cy - s.h / 2)
end

function Charts.bars(w, h, o)
    local items, goal, best = o.items, o.goal or 0, 0
    for _i, d in ipairs(items) do best = max(best, d.seconds) end
    local line = goal > 0 and best >= goal * 0.4      -- (too far over the bars it says nothing)
    local whole = max(best, line and goal or 0, 1)
    local letter = Card.quiet("S", 13)
    local letters, col = letter:getSize().h, w / #items
    letter:free()
    local base = h - letters - U(2)
    local number_h = o.numbers == false and 0 or U(15)
    local room = max(U(8), base - number_h)
    local bar_w = min(U(38), max(col * 0.5, col - U(8)))
    local radius = min(U(6), bar_w * 0.28)
    local function height(d) return d.seconds > 0 and max(U(5), room * d.seconds / whole) or 0 end
    local page = Canvas.of(w, h)
    page:put(Smooth.picture(w, room + number_h, function(ink)
        for i, d in ipairs(items) do
            local cx, tall = (i - 0.5) * col, height(d)
            if tall > 0 then
                ink:rect(cx - bar_w / 2, ink.h - tall, bar_w, tall, d.strong and Card.BLACK or Card.BAR, min(radius, tall / 2))
            else
                ink:disc(cx, ink.h - U(3), U(2.5), d.strong and Card.BLACK or Card.BAR)
            end
        end
        if not line then return end
        local y = number_h + room - room * goal / whole
        local dash = U(3)
        for x = 0, ink.w - dash, 2 * dash do      -- (it stops at the numbers it would cross)
            local i = min(#items, floor((x + dash / 2) / col) + 1)
            local tall = height(items[i])
            local crossed = number_h > 0 and tall > 0 and math.abs(ink.h - tall - U(8) - y) < U(8)
                and math.abs(x + dash / 2 - (i - 0.5) * col) < U(11)
            if not crossed then ink:rect(x, y, dash, max(2, U(1)), 0x55) end
        end
    end), 0, base - room - number_h)
    for i, d in ipairs(items) do
        local cx = (i - 0.5) * col
        if d.seconds > 0 and number_h > 0 then
            local text = tostring(max(1, floor(d.seconds / 60 + 0.5)))
            middle(page, d.strong and Card.strong(text, 12) or Card.quiet(text, 12), cx, base - height(d) - U(8))
        end
        middle(page, d.strong and Card.strong(d.label, 13) or Card.quiet(d.label, 13), cx, base + U(3) + letters / 2)
    end
    return page, col, line and base - room * goal / whole or nil
end

function Charts.goalRing(size, seconds, goal)
    local page = Canvas.of(size, size)
    local thick = max(U(5), floor(size * 0.09))
    page:put(Smooth.picture(size, size, function(ink)
        ink:ring(size / 2, size / 2, size / 2 - 1, thick, goal > 0 and min(1, seconds / goal) or 0, Card.BLACK, Card.TRACK)
    end), 0, 0)
    local room = size - 2 * thick - U(8)
    local minutes = floor(seconds / 60 + 0.5)
    -- (only the number, when the goal under it says it is minutes)
    local text = goal < 3600 and minutes < 100 and tostring(minutes) or Kit.duration(seconds)
    local mid = size / 2
    local big = floor(size / U(1) * 0.3)
    local sizes = {}
    for s = big, 12, -2 do sizes[#sizes + 1] = s end
    if size < U(84) then
        middle(page, Kit.fit(text, #sizes > 0 and sizes or { 12 }, room, { bold = true }), mid, mid)
        return page
    end
    local number = Kit.fit(text, sizes, room, { bold = true })
    local of = Kit.fit(string.format(_("of %s"), Kit.duration(goal)), { 14, 13, 12, 11 }, room * 0.94, { secondary = true, color = Blitbuffer.Color8(0x44) })
    middle(page, number, mid, mid - U(7))
    middle(page, of, mid, mid - U(7) + number:getSize().h * 0.34 + U(11))
    return page
end

function Charts.dial(size, seconds, goal)
    local page = Canvas.of(size, size)
    local whole, minutes = max(1, floor(goal / 60 + 0.5)), floor(seconds / 60 + 0.5)
    local each = max(1, math.ceil(whole / 60))
    local count = whole < 20 and whole * math.ceil(20 / whole) or math.ceil(whole / each)
    local on = min(count, floor(count * seconds / max(1, goal) + 0.5))
    if seconds < goal then on = min(on, count - 1) end      -- (all of them only when it was reached)
    local mid, unit = size / 2, size / 146      -- (drawn on a dial of 146)
    page:put(Smooth.picture(size, size, function(ink)
        local thick = (count <= 30 and 5.5 or 3.9) * unit
        for i = 0, count - 1 do
            local turn = 2 * math.pi * (i + 0.5) / count
            local s, c, r = math.sin(turn), -math.cos(turn), (i < on and thick or thick - 1.4 * unit) / 2
            local from, to = 59 * unit, mid - thick / 2 - 0.5
            ink:line(mid + s * from, mid + c * from, mid + s * to, mid + c * to, r, i < on and Card.BLACK or Card.SOFT)
        end
    end), 0, 0)
    local scale = size / U(1460) * 10
    local function stand(text, big, y, room, title)
        local t
        for s = max(9, floor(big * scale + 0.5)), 9, -1 do
            if t then t:free() end
            t = title and Card.serif(text, s) or Card.quiet(text, s)
            if t:getSize().w <= room then break end
        end
        page:put(t, mid - t:getSize().w / 2, y - t:getBaseline())
    end
    if size < U(84) then
        stand(tostring(minutes), 60, mid + 21 * unit, 100 * unit, true)
        return page
    end
    stand(tostring(minutes), 54, mid + 12 * unit, 100 * unit, true)
    local of = string.format(_("%d min"), whole)      -- (in minutes too when it is over an hour: the number over it is)
    stand(string.format(_("of %s"), of), 13, mid + 33 * unit, 90 * unit)
    return page
end

function Charts.month(w, h, o)
    local days, shift, goal = o.days, o.shift, o.goal or 0
    local col = w / 7
    local rh = h / math.ceil((shift + #days) / 7)
    local size = max(U(5), min(rh - U(3), col - U(2)))
    local function at(d)
        local n = shift + d - 1
        return (n % 7 + 0.5) * col, (floor(n / 7) + 0.5) * rh, n % 7
    end
    local page = Canvas.of(w, h)
    page:put(Smooth.picture(w, h, function(ink)
        for d, day in ipairs(days) do
            local cx, cy, c = at(d)
            if day.seconds > 0 then
                if c > 0 and d > 1 and days[d - 1].seconds > 0 then ink:rect(cx - col, cy - size / 2, col, size, Card.SOFT) end
            elseif size < U(15) then
                ink:disc(cx, cy, max(1, U(1.5)), day.future and Card.TRACK or Card.BAR)
            end
        end
        for d, day in ipairs(days) do
            local cx, cy = at(d)
            if day.seconds > 0 then ink:disc(cx, cy, size / 2, Card.SOFT) end
        end
        for d, day in ipairs(days) do
            local cx, cy = at(d)
            local full = goal > 0 and day.seconds >= goal
            if o.sel == d then      -- (a ring around it, off it when it is black)
                ink:disc(cx, cy, size / 2 + U(1), Card.BLACK)
                ink:disc(cx, cy, size / 2 - U(1), full and PANEL or day.seconds > 0 and Card.SOFT or PANEL)
                if full then ink:disc(cx, cy, size / 2 - U(2.5), Card.BLACK) end
            elseif full then
                ink:disc(cx, cy, size / 2, Card.BLACK)
            elseif day.today then
                ink:disc(cx, cy, size / 2, Card.BLACK)
                ink:disc(cx, cy, size / 2 - max(2, U(2)), day.seconds > 0 and Card.SOFT or PANEL)
            end
        end
    end), 0, 0)
    if size < U(15) then return page end      -- too small for the numbers
    local font = max(9, min(16, floor(size / U(1) * 0.58)))
    for d, day in ipairs(days) do
        local cx, cy = at(d)
        local full, now = goal > 0 and day.seconds >= goal, day.today
        local text = o.minutes and (day.seconds > 0 and max(1, floor(day.seconds / 60 + 0.5)) or "") or d
        local color = full and Blitbuffer.COLOR_WHITE or (day.seconds > 0 or now) and Blitbuffer.COLOR_BLACK
            or Blitbuffer.Color8(day.future and 0xA0 or 0x66)
        middle(page, Kit.text(tostring(text), font, { bold = full or now, secondary = not (full or now), color = color }), cx, cy)
    end
    return page
end

function Charts.days(w, h, o)
    local days, shift, goal = o.days, o.shift, o.goal or 0
    local col, rh = w / 7, h / math.ceil((shift + #days) / 7)
    local r = min(col * 0.46, rh / 2 - 1)
    local line, thin = max(1.5, r * 0.17), max(1, r * 0.1)
    local function at(d)
        local n = shift + d - 1
        return (n % 7 + 0.5) * col, (floor(n / 7) + 0.5) * rh
    end
    local function full(day) return goal > 0 and day.seconds >= goal end
    local page = Canvas.of(w, h)
    page:put(Smooth.picture(w, h, function(ink)
        for d, day in ipairs(days) do
            local cx, cy = at(d)
            local tone = full(day) and Card.BLACK or day.seconds <= 0 and PANEL or day.seconds * 2 >= goal and HALF or LITTLE
            if day.today then      -- (a ring around it, off it when it is black)
                ink:disc(cx, cy, r + 0.5, Card.BLACK)
                if full(day) then
                    ink:disc(cx, cy, r + 0.5 - thin, PANEL)
                    ink:disc(cx, cy, r + 0.5 - 2 * thin, Card.BLACK)
                else
                    ink:disc(cx, cy, r + 0.5 - line, tone)
                end
            elseif day.seconds > 0 then
                ink:disc(cx, cy, r, tone)
            elseif r < U(6) then      -- (too small for the numbers)
                ink:disc(cx, cy, max(1, U(1.5)), day.future and Card.TRACK or Card.BAR)
            end
        end
    end), 0, 0)
    if r < U(6) then return page end
    local font = max(9, min(15, floor(r / U(100) * 115 + 0.5)))
    for d, day in ipairs(days) do
        local cx, cy = at(d)
        local bold = full(day) or day.today
        local color = full(day) and Blitbuffer.COLOR_WHITE or (day.seconds > 0 or day.today) and Blitbuffer.COLOR_BLACK
            or Blitbuffer.Color8(day.future and 0x90 or 0x66)
        middle(page, Kit.text(tostring(d), font, { bold = bold, secondary = not bold, color = color }), cx, cy)
    end
    return page
end

function Charts.hours(w, h, o)
    local values, most, r = o.values, o.most or 0, U(5)
    return Smooth.picture(w, h, function(ink)
        local W, H, n = ink.w - 2 * r, ink.h - 2 * r, #values
        local bottom = r + H
        local function px(i) return r + W * (i - 1) / (n - 1) end
        local function py(i) return r + H * (1 - (most > 0 and values[i] / most or 0)) end
        for _i, y in ipairs({ r, r + H / 2 }) do
            for x = r, r + W - U(3), U(6) do ink:rect(x, y, U(3), max(1, U(1)), Card.TRACK) end
        end
        for i = 1, n - 1 do
            local xa, xb, ya, yb = px(i), px(i + 1), py(i), py(i + 1)
            ink:columns(xa, xb - floor(xa), bottom, Card.SOFT, function(cx) return ya + (yb - ya) * max(0, min(1, (cx - xa) / (xb - xa))) end)
        end
        ink:rect(r, bottom, W, max(2, U(1)), 0x9C)
        for i = 1, n - 1 do ink:line(px(i), py(i), px(i + 1), py(i + 1), max(1, U(1.2)), Card.BLACK) end
        local f = o.focus
        if not f or most <= 0 then return end
        for y = py(f) + r + U(3), bottom - U(3), U(6) do ink:rect(px(f), y, max(1, U(1)), U(3), 0x55) end
        ink:disc(px(f), py(f), r, Card.BLACK)
        ink:disc(px(f), py(f), r - max(2, U(1.8)), PANEL)
    end)
end

function Charts.bar(w, h, part)
    return Smooth.picture(w, h, function(ink)
        ink:rect(0, 0, w, h, Card.TRACK, h / 2)
        if part > 0 then ink:rect(0, 0, max(h, w * min(1, part)), h, Card.BLACK, h / 2) end
    end)
end

return Charts
