-- lumina/ui/charts.lua — Lumina
-- The drawings of the reading time, the same ones wherever they are: the cards at the top of Home, Statistics and Book Details.
-- Black is what matters (today, a day that reached the goal), grey is the rest.
--
--   Charts.bars(w, h, o)               a bar for each of o.items = { { seconds, label, strong } }, its minutes over it and
--                                      `label` under it. o.goal: seconds, a dotted line; o.numbers = false: no minutes;
--                                      o.unit = 3600: hours in their place. Returns the widget, the width of a column and the height of the line (or nil)
--   Charts.line(w, h, o)               the same, with a dot for each column and a line from one to the next; it returns the same
--   Charts.dial(size, seconds, goal)   how much of the goal of the day was read, with the minutes inside: a mark for each minute of
--                                      the goal (more minutes in each when it is over an hour), black when it was read
--   Charts.month(w, h, o)              the days of a month, o.days = { { seconds, future, today } }; o.shift: empty places
--                                      before the 1st; o.goal; o.sel: the day that was tapped; o.minutes = true: the minutes
--                                      of each day beside its number, when there is room for them
--   Charts.growing(w, h, o)            the same days, each one in a circle that grows with its reading
--   Charts.days(w, h, o)               the same days, each one in a circle of its own, darker the more was read: under half of the
--                                      goal, over it, and black when it was reached. o: days, shift, goal; the card of Home.
--                                      (a day of another month than the first has its `number`)
--   Charts.year(w, h, o)               a year in twelve small months, with a square for each day: darker the more was read, black
--                                      when the goal was reached. o.months = { { name, seconds, strong } x 12 }, o.year, o.goal,
--                                      o.by_day = { ["2026-12-07"] = seconds }, o.today = "2026-12-29". Returns the widget and
--                                      place(m) -> x, y, w, h, where the month m is
--   Charts.bar(w, h, part)             how far something is
-- They stand on the grey of the cards (see smooth.lua).

local Blitbuffer = require("ffi/blitbuffer")
local _          = require("lumina.i18n")
local LuminaDates = require("lumina.data.dates")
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

-- The number of a column: the minutes, or the hours with unit = 3600.
local function amount(seconds, unit)
    local n = floor(seconds / (unit or 60) + 0.5)
    return n > 0 and tostring(n) or unit and "<1" or "1"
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
            local text = amount(d.seconds, o.unit)
            middle(page, d.strong and Card.strong(text, 12) or Card.quiet(text, 12), cx, base - height(d) - U(8))
        end
        middle(page, d.strong and Card.strong(d.label, 13) or Card.quiet(d.label, 13), cx, base + U(3) + letters / 2)
    end
    return page, col, line and base - room * goal / whole or nil
end

-- Does the line from x1, y1 to x2, y2 go through the box, or pass closer to it than `air`?
local function crosses(x1, y1, x2, y2, box, air)
    local from, to = max(x1, box.x - air), min(x2, box.x + box.w + air)
    if from > to then return false end
    local function at(x) return y1 + (y2 - y1) * (x - x1) / (x2 - x1) end
    local a, b = at(from), at(to)
    return max(a, b) > box.y - air and min(a, b) < box.y + box.h + air
end

function Charts.line(w, h, o)
    local items, goal, best, last = o.items, o.goal or 0, 0, 0
    for i, d in ipairs(items) do
        best = max(best, d.seconds)
        if not d.future then last = i end
    end
    local goal_line = goal > 0 and best >= goal * 0.4      -- (as in the bars)
    local whole = max(best, goal_line and goal or 0, 1)
    local letter = Card.quiet("S", 13)
    local letters, col = letter:getSize().h, w / #items
    letter:free()
    local base, foot = h - letters - U(2), U(7)      -- (foot: a dot of nothing read stands on it)
    local room = max(U(8), base - foot - U(20))
    local function x(i) return (i - 0.5) * col end
    local function y(i) return base - foot - room * items[i].seconds / whole end
    -- Each number is over its dot; where the line goes up through it, at a side or under it.
    local numbers, high = {}, base - foot - U(20) >= U(16)      -- (too low a drawing has no room for them)
    for i = 1, last do
        local d = items[i]
        if high and d.seconds > 0 then
            local text = amount(d.seconds, o.unit)
            local t = d.strong and Card.strong(text, 12) or Card.quiet(text, 12)
            local s = t:getSize()
            local th = min(s.h, U(13))      -- (the letters are lower than their line)
            local side, over, under = s.w / 2 + U(4), y(i) - U(8) - th / 2, y(i) + U(9) + th / 2
            local found
            for _i, place in ipairs({ { 0, over }, { -side, over }, { side, over }, { 0, under }, { side, under }, { -side, under } }) do
                local cx, cy = x(i) + place[1], place[2]
                local box = { x = cx - s.w / 2, y = cy - th / 2, w = s.w, h = th }
                local clear = box.x >= (i - 1) * col - U(2) and box.x + box.w <= i * col + U(2) and box.y + box.h <= base
                for k = max(2, i - 1), min(last, i + 2) do
                    clear = clear and not crosses(x(k - 1), y(k - 1), x(k), y(k), box, U(1.5))
                end
                if clear then found = { t = t, cx = cx, cy = cy, box = box } break end
            end
            numbers[#numbers + 1] = found or { t = t, cx = x(i), cy = over, box = { x = x(i) - s.w / 2, y = over - th / 2, w = s.w, h = th } }
        end
    end
    local goal_y = base - foot - room * goal / whole
    local page = Canvas.of(w, h)
    page:put(Smooth.picture(w, base, function(ink)
        if last > 1 then
            ink:columns(x(1), x(last) - x(1), base, 0xD8, function(px)
                local i = max(1, min(last - 1, floor(px / col + 0.5)))
                return y(i) + (y(i + 1) - y(i)) * max(0, min(1, (px - x(i)) / col))
            end)
        end
        if goal_line then
            local dash = U(3)
            for at = 0, ink.w - dash, 2 * dash do      -- (it stops at the numbers it would cross)
                local crossed = false
                for _i, n in ipairs(numbers) do
                    local b = n.box
                    crossed = crossed or at + dash > b.x - U(2) and at < b.x + b.w + U(2) and goal_y > b.y - U(1) and goal_y < b.y + b.h + U(1)
                end
                if not crossed then ink:rect(at, goal_y, dash, max(2, U(1)), 0x55) end
            end
        end
        for i = 2, last do ink:line(x(i - 1), y(i - 1), x(i), y(i), U(1.6), 0x55) end
        for i = 1, last do
            local strong = items[i].strong
            ink:disc(x(i), y(i), U(strong and 7 or 5), PANEL)      -- (the line stops before the dot)
            ink:disc(x(i), y(i), U(strong and 5.5 or 3.5), strong and Card.BLACK or 0x55)
        end
    end), 0, 0)
    for _i, n in ipairs(numbers) do middle(page, n.t, n.cx, n.cy) end
    for i, d in ipairs(items) do
        middle(page, d.strong and Card.strong(d.label, 13) or Card.quiet(d.label, 13), x(i), base + U(3) + letters / 2)
    end
    return page, col, goal_line and goal_y or nil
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
    local off, beside = 0, {}      -- (off: how far to the left of its column a circle is, when its minutes are at the right)
    if o.minutes and size >= U(15) then
        local widest = 0
        for d, day in ipairs(days) do
            if day.seconds > 0 then
                beside[d] = Kit.text(amount(day.seconds), 13, { bold = goal > 0 and day.seconds >= goal })
                widest = max(widest, beside[d]:getSize().w)
            end
        end
        size = min(size, max(U(20), col - widest - U(9)))
        local air = (col - size - U(4) - widest) / 2
        if air >= U(2) then
            off = col / 2 - size / 2 - air
        else      -- no room for them
            for _d, t in pairs(beside) do t:free() end
            size, beside = max(U(5), min(rh - U(3), col - U(2))), {}
        end
    end
    local function at(d)
        local n = shift + d - 1
        return (n % 7 + 0.5) * col - off, (floor(n / 7) + 0.5) * rh, n % 7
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
        local color = full and Blitbuffer.COLOR_WHITE or (day.seconds > 0 or now) and Blitbuffer.COLOR_BLACK
            or Blitbuffer.Color8(day.future and 0xA0 or 0x66)
        middle(page, Kit.text(tostring(d), font, { bold = full or now, secondary = not (full or now), color = color }), cx, cy)
        if beside[d] then page:put(beside[d], cx + size / 2 + U(4), cy - beside[d]:getSize().h / 2) end
    end
    return page, -off      -- (how far the circles are from the middle of their columns)
end

function Charts.growing(w, h, o)
    local days, shift, goal, top = o.days, o.shift, o.goal or 0, max(1, o.goal or 0)
    local col, rh = w / 7, h / math.ceil((shift + #days) / 7)
    local most = max(U(2.5), min(rh - U(7), col - U(4)) / 2)      -- (with room for the ring of the one that was tapped)
    for _i, day in ipairs(days) do top = max(top, day.seconds) end
    local function at(d)
        local n = shift + d - 1
        return (n % 7 + 0.5) * col, (floor(n / 7) + 0.5) * rh
    end
    local function full(day) return goal > 0 and day.seconds >= goal end
    -- (the surface is what grows; one with a little reading can still be seen)
    local function radius(day) return day.seconds > 0 and max(min(most, U(3.5)), most * math.sqrt(day.seconds / top)) or 0 end
    local page = Canvas.of(w, h)
    page:put(Smooth.picture(w, h, function(ink)
        for d, day in ipairs(days) do
            local cx, cy = at(d)
            local r = radius(day)
            if o.sel == d then      -- (a ring around it)
                local out = min(max(r, most >= U(9) and U(8) or 0) + U(3), rh / 2, col / 2)
                ink:disc(cx, cy, out, Card.BLACK)
                ink:disc(cx, cy, out - U(1.5), PANEL)
            end
            if r > 0 then
                ink:disc(cx, cy, r, full(day) and Card.BLACK or Card.BAR)
            elseif most < U(7) then
                ink:disc(cx, cy, max(1, U(1.5)), day.future and Card.TRACK or Card.BAR)
            end
        end
    end), 0, 0)
    if most < U(7) then return page end      -- too small for the numbers
    for d, day in ipairs(days) do
        local cx, cy = at(d)
        local r, bold = radius(day), full(day) or day.today
        local inner = r == 0 or r >= U(8)
        local color = inner and full(day) and Blitbuffer.COLOR_WHITE or bold and Blitbuffer.COLOR_BLACK or r >= U(8) and Blitbuffer.COLOR_BLACK
            or Blitbuffer.Color8(day.future and 0xA0 or r > 0 and 0x44 or 0x66)
        local t = Kit.text(tostring(d), 12, { bold = bold, secondary = not bold, color = color })
        if inner then
            middle(page, t, cx, cy)
        else      -- beside a circle that is too small for it
            page:put(t, cx + max(r, o.sel == d and U(11) or 0) + U(3), cy - t:getSize().h / 2)
        end
    end
    return page
end

function Charts.year(w, h, o)
    local goal = o.goal or 0
    local letter = Card.strong("J", 12)
    local name_h = letter:getSize().h
    letter:free()
    -- as many months in a row as make the squares the biggest
    local cols, cell = 6, 0
    for _i, n in ipairs({ 6, 4, 12, 3 }) do
        local size = floor(min((w / n - U(8)) / 7, (h / math.ceil(12 / n) - name_h - U(3)) / 6))
        if size > cell then cols, cell = n, size end
    end
    cell = max(2, min(cell, U(20)))
    local cw, ch, gap = w / cols, h / math.ceil(12 / cols), max(1, U(1))
    local left = (w - ((cols - 1) * cw + 7 * cell)) / 2      -- (the first and the last are as far from the edges)
    local function place(m) return left + ((m - 1) % cols) * cw, floor((m - 1) / cols) * ch end
    local half = goal / 2      -- (without a goal, half of the best day: the days are told apart, and none is black)
    if goal <= 0 then
        for day, seconds in pairs(o.by_day) do if day:sub(1, 4) == tostring(o.year) then half = max(half, seconds / 2) end end
    end
    local page = Canvas.of(w, h)
    page:put(Smooth.picture(w, h, function(ink)
        for m = 1, 12 do
            local x0, y0 = place(m)
            local shift = LuminaDates.weekColumn(os.date("*t", os.time{ year = o.year, month = m, day = 1, hour = 12 }).wday) - 1
            for d = 1, os.date("*t", os.time{ year = o.year, month = m + 1, day = 0, hour = 12 }).day do
                local n, key = shift + d - 1, ("%04d-%02d-%02d"):format(o.year, m, d)
                local seconds, size = o.by_day[key] or 0, cell - gap
                local x, y = x0 + (n % 7) * cell, y0 + name_h + floor(n / 7) * cell
                if o.today and key > o.today then      -- (the days to come)
                    ink:disc(x + size / 2, y + size / 2, max(1, size / 6), Card.TRACK)
                else
                    local tone = seconds <= 0 and 0xDA or goal > 0 and seconds >= goal and Card.BLACK or seconds >= half and 0x77 or 0xAA
                    ink:rect(x, y, size, size, tone, size * 0.2)
                end
            end
        end
    end), 0, 0)
    local names, hours, fit = {}, {}, true      -- (the hours beside the names: of every month, or of none when one does not fit)
    for m, it in ipairs(o.months) do
        names[m] = it.strong and Card.strong(it.name, 12) or Card.quiet(it.name, 12)
        if it.seconds > 0 then
            hours[m] = Card.quiet(string.format(_("%d h"), max(1, floor(it.seconds / 3600 + 0.5))), 11)
            fit = fit and names[m]:getSize().w + hours[m]:getSize().w + U(4) <= 7 * cell
        end
    end
    for m, name in ipairs(names) do
        local x0, y0 = place(m)
        page:put(name, x0, y0)
        local t = hours[m]
        if t and fit then page:put(t, x0 + 7 * cell - gap - t:getSize().w, y0 + name:getBaseline() - t:getBaseline()) elseif t then t:free() end
    end
    return page, function(m)
        local x0, y0 = place(m)
        return x0 - min(left, (cw - 7 * cell) / 2), y0, cw, ch
    end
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
        middle(page, Kit.text(tostring(day.number or d), font, { bold = bold, secondary = not bold, color = color }), cx, cy)
    end
    return page
end

function Charts.bar(w, h, part)
    return Smooth.picture(w, h, function(ink)
        ink:rect(0, 0, w, h, Card.TRACK, h / 2)
        if part > 0 then ink:rect(0, 0, max(h, w * min(1, part)), h, Card.BLACK, h / 2) end
    end)
end

return Charts
