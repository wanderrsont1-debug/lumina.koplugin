-- lumina/ui/home_calendar.lua — Lumina
-- The "Reading calendar" card: a view of the top of Home (Settings > Home > Top of Home), off by
-- default. A square for each day of the last weeks, a column a week (LuminaDates.weekStart), darker the
-- closer the day came to the daily goal (black: reached), with the months over them; beside it how
-- many of those days had reading and the longest streak. A tap opens the Year tab of the
-- statistics. Settings > Home > Top of Home > Reading calendar can show something else ("calendar_look"):
-- only this "month", with the number of each day, or the time of each of the last "weeks" as a bar.
--
-- HomeCalendar.build{ w, h, clear } returns the widget (w x h).

local Blitbuffer    = require("ffi/blitbuffer")
local Geom          = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local Widget        = require("ui/widget/widget")
local _             = require("lumina.i18n")
local LuminaDates   = require("lumina.data.dates")
local LuminaPrefs   = require("lumina.data.prefs")
local LuminaStats   = require("lumina.data.stats")
local Kit           = require("lumina.ui.home_kit")
local Fresh         = require("lumina.ui.home_fresh")

local U = Kit.U
local EDGE = Blitbuffer.Color8(0xC4)      -- a day that has not come yet, the dot of a week without reading
local BAR  = Blitbuffer.Color8(0xAA)      -- the weeks before this one
local LEVELS = {
    [0] = Blitbuffer.COLOR_WHITE,
    Blitbuffer.Color8(0xBB), Blitbuffer.Color8(0x77), Blitbuffer.COLOR_BLACK,
}

local HomeCalendar = {}

HomeCalendar.signature = Kit.statsSignature

local function goalSeconds() return (tonumber(LuminaPrefs.get("goal_daily_min")) or 30) * 60 end

-- 0 nothing, 1 some reading, 2 half of the goal, 3 the goal.
local function levelOf(seconds, goal)
    if seconds <= 0 then return 0 end
    if seconds >= goal then return 3 end
    return seconds >= goal / 2 and 2 or 1
end

-- One day, `w` x `h`: as dark as its level. A day still to come is only an edge; today, until it reaches the
-- goal, has a black one, so it is found.
local function paintDay(bb, x, y, w, h, day)
    local radius = math.max(2, math.floor(math.min(w, h) / 5))
    local edge = not day and EDGE or (day.today and day.level < 3 and LEVELS[3]) or nil
    bb:paintRoundedRect(x, y, w, h, edge or LEVELS[day.level], radius)
    if edge then
        local line = math.max(2, U(1.5))
        bb:paintRoundedRect(x + line, y + line, w - 2 * line, h - 2 * line,
            day and LEVELS[day.level] or Kit.PANEL, math.max(1, radius - line))
    end
end

local Grid = Widget:extend{ width = 0, height = 0, weeks = nil, cell = 0, gap = 0, top = 0 }

function Grid:getSize() return self.dimen end

function Grid:init() self.dimen = Geom:new{ w = self.width, h = self.height } end

function Grid:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    local step = self.cell + self.gap
    local free_x = x
    for c, week in ipairs(self.weeks) do
        local left = x + (c - 1) * step
        if self.top > 0 and week.month and left >= free_x then
            local label = Kit.grey(week.month, 12)
            local w = label:getSize().w
            if left + w <= x + self.width then
                label:paintTo(bb, left, y)
                free_x = left + w + U(6)
            end
            label:free()
        end
        for r, day in ipairs(week) do
            paintDay(bb, left, y + self.top + (r - 1) * step, self.cell, self.cell, day)
        end
    end
end

-- The weeks, oldest first: each a list of days { level, today } (this week ends today) and the `seconds` read
-- in it, with `month` (its short name) on the one a month starts in. And how many days had reading.
local function weeksData(count, goal)
    local map = LuminaStats.heatmap(count)
    if not map then return nil end
    local first = os.date("*t", map.first)
    local today = os.date("%Y-%m-%d")
    local weeks, read_days, last_month = {}, 0, nil
    for w = 1, count do
        local week = { seconds = 0 }
        for d = 1, 7 do
            local ts = os.time{ year = first.year, month = first.month, day = first.day + (w - 1) * 7 + d - 1, hour = 12 }
            local key = os.date("%Y-%m-%d", ts)
            if key > today then break end
            local seconds = map.by_day[key] or 0
            if seconds > 0 then read_days = read_days + 1 end
            week.seconds = week.seconds + seconds
            week[d] = { level = levelOf(seconds, goal), today = key == today }
            local month = key:sub(1, 7)
            if month ~= last_month then
                -- (the first column only when the month starts in it: a name for a few days that are
                -- left of a month would push away the next one)
                if last_month or tonumber(key:sub(9)) <= 14 then
                    week.month = LuminaDates.format("%b", ts):gsub("%.$", "")
                end
                last_month = month
            end
        end
        weeks[w] = week
    end
    return weeks, read_days
end

-- The seven days of this week side by side: what is still to come, only its edge.
local Days = Widget:extend{ cell = 0, gap = 0, days = nil }

function Days:getSize() return Geom:new{ w = 7 * self.cell + 6 * self.gap, h = self.cell } end

function Days:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = 7 * self.cell + 6 * self.gap, h = self.cell }
    for i = 1, 7 do
        paintDay(bb, x + (i - 1) * (self.cell + self.gap), y, self.cell, self.cell, self.days[i])
    end
end

-- This week and how many of its days had reading, for the top of Home in one line (home_strip.lua).
function HomeCalendar.line(_h)
    local weeks, read_days
    if LuminaStats.exists() then weeks, read_days = weeksData(1, goalSeconds()) end
    return HorizontalGroup:new{
        align = "center", Days:new{ cell = U(16), gap = U(4), days = weeks and weeks[1] or {} },
        HorizontalSpan:new{ width = U(10) }, Kit.text(Kit.days(read_days or 0), 14, { bold = true }),
    }
end

-- ── This month ──

-- A box for each day with its number, where the numbers fit, and the letters of the week over them.
local Month = Widget:extend{ cell_w = 0, cell_h = 0, gap = 0, head = 0, first = 1, count = 0, days = nil }

function Month:getSize() return self.dimen end

function Month:init()
    local rows = math.ceil((self.first - 1 + self.count) / 7)
    self.dimen = Geom:new{ w = 7 * self.cell_w + 6 * self.gap, h = self.head + rows * self.cell_h + (rows - 1) * self.gap }
end

function Month:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    local function centred(text, left, top, h)
        text:paintTo(bb, left + math.floor((self.cell_w - text:getSize().w) / 2), top + math.floor((h - text:getSize().h) / 2))
        text:free()
    end
    for i = 1, self.head > 0 and 7 or 0 do
        -- (1 November 2026 was a Sunday)
        local name = LuminaDates.format("%a", os.time{ year = 2026, month = 11, day = LuminaDates.weekStart() + i - 1, hour = 12 })
        local letter = name:match("^[%z\1-\127\194-\244][\128-\191]*") or ""
        centred(Kit.grey(letter:upper(), 12), x + (i - 1) * (self.cell_w + self.gap), y, self.head - U(4))
    end
    local size = self.cell_h >= U(32) and 16 or self.cell_h >= U(19) and 13 or self.cell_h >= U(14) and 11 or nil
    for n = 1, self.count do
        local day, at = self.days[n], self.first + n - 2
        local left, top = x + (at % 7) * (self.cell_w + self.gap), y + self.head + math.floor(at / 7) * (self.cell_h + self.gap)
        paintDay(bb, left, top, self.cell_w, self.cell_h, day)
        if size then
            centred(Kit.text(tostring(n), size, {
                bold = day and day.today,
                color = not day and Blitbuffer.COLOR_DARK_GRAY or day.level >= 2 and Blitbuffer.COLOR_WHITE or nil,
            }), left, top, self.cell_h)
        end
    end
end

local function monthCard(o, goal)
    local now = os.date("*t")
    local function at(day) return os.time{ year = now.year, month = now.month, day = day, hour = 12 } end
    local count = os.date("*t", os.time{ year = now.year, month = now.month + 1, day = 0, hour = 12 }).day
    local first = LuminaDates.weekColumn(os.date("*t", at(1)).wday)
    local map = LuminaStats.heatmap(6)
    local days, read_days, total, reached = {}, 0, 0, 0
    for d = 1, now.day do
        local seconds = map and map.by_day[os.date("%Y-%m-%d", at(d))] or 0
        days[d] = { level = levelOf(seconds, goal), today = d == now.day }
        if seconds > 0 then read_days, total = read_days + 1, total + seconds end
        if seconds >= goal then reached = reached + 1 end
    end
    return Kit.split(o, function(w, h)
        local rows, gap = math.ceil((first - 1 + count) / 7), U(4)
        -- the letters only where there is room for them and for the numbers
        local head = h >= U(17) + rows * U(19) + (rows - 1) * gap and U(17) or 0
        local cell_w = math.floor((w - 6 * gap) / 7)
        local cell_h = math.floor((h - head - (rows - 1) * gap) / rows)
        return Month:new{
            cell_w = cell_w, cell_h = math.max(U(5), math.min(cell_h, cell_w)), gap = gap, head = head,
            first = first, count = count, days = days,
        }
    end, function(w)
        local name = LuminaDates.format("%B")
        return {
            Kit.grey(name:sub(1, 1):upper() .. name:sub(2), 15, w),
            Kit.big(Kit.days(read_days), w),
            Kit.grey(Kit.duration(total), 15, w),
            Kit.grey(string.format(reached == 1 and _("%d day at the goal") or _("%d days at the goal"), reached), 15, w),
        }
    end)
end

-- ── The time of each week ──

-- A bar a week, this one in black, with seven days of the goal as a dotted line and the months under them.
local WeekBars = Widget:extend{ width = 0, height = 0, weeks = nil, goal = 0, foot = 0 }

function WeekBars:init() self.dimen = Geom:new{ w = self.width, h = self.height } end

function WeekBars:getSize() return self.dimen end

function WeekBars:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    local n = #self.weeks
    local col = self.width / n
    local bar_w = math.min(U(20), math.floor(col * 0.66))
    local base = y + self.height - self.foot
    local max_v = self.goal * 1.15
    for _i, week in ipairs(self.weeks) do max_v = math.max(max_v, week.seconds) end
    local free_x = x
    for i, week in ipairs(self.weeks) do
        local left = x + math.floor((i - 0.5) * col - bar_w / 2)
        if week.seconds > 0 then
            local h = math.max(bar_w, math.floor((base - y) * week.seconds / max_v))
            bb:paintRoundedRect(left, base - h, bar_w, h, i == n and LEVELS[3] or BAR, math.floor(bar_w / 2))
        else
            local dot = math.min(U(6), bar_w)
            bb:paintRoundedRect(left + math.floor((bar_w - dot) / 2), base - dot, dot, dot, EDGE, math.floor(dot / 2))
        end
        if week.month and left >= free_x then
            local label = Kit.grey(week.month, 12)
            local size = label:getSize()
            if left + size.w <= x + self.width then
                label:paintTo(bb, left, y + self.height - size.h)
                free_x = left + size.w + U(6)
            end
            label:free()
        end
    end
    Kit.dotted(bb, x, base - math.floor((base - y) * self.goal / max_v), self.width)
end

local function weeksCard(o, goal)
    local count, total = 0, 0
    return Kit.split(o, function(w, h)
        count = math.max(8, math.min(26, math.floor(w / U(17.5))))
        local weeks = weeksData(count, goal) or {}
        for _i, week in ipairs(weeks) do total = total + week.seconds end
        return WeekBars:new{ width = w, height = h, weeks = weeks, goal = 7 * goal, foot = U(20) }
    end, function(w)
        return {
            Kit.grey(string.format(_("Last %d weeks"), count), 15, w),
            Kit.big(Kit.duration(total), w),
            Kit.grey(string.format(_("%s / week"), Kit.duration(total / count)), 15, w),
            Kit.grey(string.format(_("Goal: %s"), Kit.duration(7 * goal)), 15, w),
        }
    end)
end

function HomeCalendar.build(o)
    if Fresh.on() then return Fresh.calendar(o, goalSeconds()) end
    if not (LuminaStats.exists() and LuminaStats.hasData()) then
        return Kit.message(o.w, o.h, _("Nothing to show yet."))
    end
    local goal = goalSeconds()
    local look = LuminaPrefs.choice("calendar_look")
    if look == "month" then return monthCard(o, goal) end
    if look == "weeks" then return weeksCard(o, goal) end
    local count, read_days
    return (Kit.split(o, function(w, h)
        local probe = Kit.grey("Ag", 12)
        local top = probe:getSize().h + U(3)
        probe:free()
        local gap = U(4)
        local cell = math.floor((h - top - 6 * gap) / 7)
        if cell < U(11) then     -- a short card (sideways): the squares take the room of the months
            top, gap = 0, U(3)
            cell = math.floor((h - 6 * gap) / 7)
        end
        count = math.max(4, math.min(26, math.floor((w + gap) / (cell + gap))))
        local weeks
        weeks, read_days = weeksData(count, goal)
        return Grid:new{
            width = count * (cell + gap) - gap, height = top + 7 * cell + 6 * gap,
            weeks = weeks or {}, cell = cell, gap = gap, top = top,
        }
    end, function(w)
        local streaks = LuminaStats.streaks() or {}
        return {
            Kit.grey(_("Days read"), 15, w),
            Kit.big(Kit.days(read_days or 0), w),
            Kit.grey(string.format(_("in %d weeks"), count), 15, w),
            Kit.grey(_("Longest streak") .. ": " .. Kit.days(tonumber(streaks.longest) or 0), 15, w),
        }
    end))
end

return HomeCalendar
