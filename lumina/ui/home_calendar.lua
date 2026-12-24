-- lumina/ui/home_calendar.lua — Lumina
-- The "Reading calendar" card: a view of the top of Home (Settings > Home > Top of Home), off by
-- default. A square for each day of the last weeks, a column a week (LuminaDates.weekStart), darker the
-- closer the day came to the daily goal (black: reached), with the months over them; beside it how
-- many of those days had reading and the longest streak. A tap opens the Year tab of the
-- statistics.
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

local U = Kit.U
local EDGE = Blitbuffer.Color8(0xC4)      -- a day that has not come yet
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

local Grid = Widget:extend{ width = 0, height = 0, weeks = nil, cell = 0, gap = 0, top = 0 }

function Grid:getSize() return self.dimen end

function Grid:init() self.dimen = Geom:new{ w = self.width, h = self.height } end

function Grid:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    local step, radius = self.cell + self.gap, math.max(2, math.floor(self.cell / 5))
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
            local cy = y + self.top + (r - 1) * step
            if day.today and day.level < 3 then
                -- today is still going: a black edge, so it is found
                bb:paintRoundedRect(left, cy, self.cell, self.cell, LEVELS[3], radius)
                local line = math.max(2, U(1.5))
                bb:paintRoundedRect(left + line, cy + line, self.cell - 2 * line, self.cell - 2 * line,
                    LEVELS[day.level], math.max(1, radius - line))
            else
                bb:paintRoundedRect(left, cy, self.cell, self.cell, LEVELS[day.level], radius)
            end
        end
    end
end

-- The weeks, oldest first: each a list of days { level, today } (this week ends today),
-- with `month` (its short name) on the one a month starts in. And how many days had reading.
local function weeksData(count, goal)
    local map = LuminaStats.heatmap(count)
    if not map then return nil end
    local first = os.date("*t", map.first)
    local today = os.date("%Y-%m-%d")
    local weeks, read_days, last_month = {}, 0, nil
    for w = 1, count do
        local week = {}
        for d = 1, 7 do
            local ts = os.time{ year = first.year, month = first.month, day = first.day + (w - 1) * 7 + d - 1, hour = 12 }
            local key = os.date("%Y-%m-%d", ts)
            if key > today then break end
            local seconds = map.by_day[key] or 0
            if seconds > 0 then read_days = read_days + 1 end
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
    local radius, line = math.max(2, math.floor(self.cell / 5)), math.max(2, U(1.5))
    for i = 1, 7 do
        local day, left = self.days[i], x + (i - 1) * (self.cell + self.gap)
        local edge = not day and EDGE or (day.today and day.level < 3 and LEVELS[3]) or nil
        bb:paintRoundedRect(left, y, self.cell, self.cell, edge or LEVELS[day.level], radius)
        if edge then
            bb:paintRoundedRect(left + line, y + line, self.cell - 2 * line, self.cell - 2 * line,
                day and LEVELS[day.level] or Kit.PANEL, math.max(1, radius - line))
        end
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

function HomeCalendar.build(o)
    if not (LuminaStats.exists() and LuminaStats.hasData()) then
        return Kit.message(o.w, o.h, _("Nothing to show yet."))
    end
    local goal = goalSeconds()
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
