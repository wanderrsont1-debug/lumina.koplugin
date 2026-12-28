-- lumina/data/month_run.lua — Lumina
-- The reading of this month added up day by day, beside the one of the month before, for the "This month" card at the top of
-- Home (ui/home_month.lua). Builds no widgets.
--
--   MonthRun.of(by_day, now)   by_day: { ["2026-12-07"] = seconds }, as LuminaStats.heatmap gives it.
--     today, days              the day of the month, and how many it has
--     run                      { [0] = 0, seconds up to the 1st, up to the 2nd... } as far as today
--     seconds, read            up to now; in how many days there was reading
--     before, before_days      the same for the whole month before
--     whole                    its seconds
--     change                   how much more (or less) than up to the same day of that month (`same`, a day of it: its last one
--                              when it is shorter); nil when one of the two has no reading: there is nothing to compare
--     ts, before_ts, same_ts   a noon of this month, of the one before, and of the day that is compared

local MonthRun = {}

local function noon(year, month, day) return os.time{ year = year, month = month, day = day, hour = 12 } end

-- Adds up a month (0 is December of the year before) as far as `last`, or to its end.
local function add(by_day, year, month, last)
    local days = os.date("*t", noon(year, month + 1, 0)).day
    local sums, read = { [0] = 0 }, 0
    for d = 1, math.min(last or days, days) do
        local seconds = math.max(0, tonumber(by_day[os.date("%Y-%m-%d", noon(year, month, d))]) or 0)
        sums[d] = sums[d - 1] + seconds
        if seconds > 0 then read = read + 1 end
    end
    return sums, days, read
end

function MonthRun.of(by_day, now)
    now = now or os.time()
    local t = os.date("*t", now)
    local m = { today = t.day, ts = noon(t.year, t.month, t.day), before_ts = noon(t.year, t.month - 1, 15) }
    m.run, m.days, m.read = add(by_day or {}, t.year, t.month, t.day)
    m.before, m.before_days = add(by_day or {}, t.year, t.month - 1)
    m.seconds, m.whole = m.run[t.day], m.before[m.before_days]
    m.same = math.min(t.day, m.before_days)
    m.same_ts = noon(t.year, t.month - 1, m.same)
    if m.seconds > 0 and m.whole > 0 then m.change = m.seconds - m.before[m.same] end
    return m
end

return MonthRun
