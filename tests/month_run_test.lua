-- Run from the plugin folder: luajit tests/month_run_test.lua
-- The month added up day by day, beside the one before (lumina/data/month_run.lua).
package.path = "./?.lua;" .. package.path
local MonthRun = require("lumina.data.month_run")

local function at(y, m, d, h) return os.time{ year = y, month = m, day = d, hour = h or 20 } end
local function check(want, got, what) assert(want == got, (what or "") .. ": " .. tostring(want) .. " and not " .. tostring(got)) end
local function day(ts) return os.date("%Y-%m-%d", ts) end

-- Both months with reading
local by = { ["2026-11-01"] = 600, ["2026-11-20"] = 1200, ["2026-11-30"] = 3000, ["2026-12-01"] = 60, ["2026-12-03"] = 1800, ["2025-12-02"] = 9999 }
local m = MonthRun.of(by, at(2026, 12, 20))
check(20, m.today) check(31, m.days) check(30, m.before_days)
check(1860, m.seconds, "this month") check(2, m.read, "days with reading") check(20, #m.run, "only as far as today")
check(60, m.run[1]) check(60, m.run[2]) check(1860, m.run[3]) check(0, m.run[0])
check(4800, m.whole, "the whole month before") check(30, #m.before) check(1800, m.before[20])
check(60, m.change, "against the same day of it") check(20, m.same)
check("2026-12-20", day(m.ts)) check("2026-11-20", day(m.same_ts)) check("2026-11", os.date("%Y-%m", m.before_ts))

-- The first day of a year: the month before is of another one
m = MonthRun.of({ ["2026-12-01"] = 300, ["2026-12-31"] = 300, ["2027-01-01"] = 900 }, at(2027, 1, 1, 0))
check(1, m.today) check(900, m.seconds) check(600, m.whole) check(600, m.change) check(31, m.before_days) check("2026-12-01", day(m.same_ts))

-- A month before that is shorter: its last day is the one that is compared
m = MonthRun.of({ ["2027-02-28"] = 500, ["2027-03-02"] = 200 }, at(2027, 3, 31))
check(28, m.before_days) check(28, m.same) check(-300, m.change) check("2027-02-28", day(m.same_ts))
m = MonthRun.of({}, at(2028, 3, 31)) check(29, m.before_days, "a leap year")

-- Something is missing: no difference is told, and nothing is made up
m = MonthRun.of({ ["2026-12-05"] = 700 }, at(2026, 12, 9)) check(700, m.seconds) check(0, m.whole) check(nil, m.change, "nothing the month before")
m = MonthRun.of({ ["2026-11-05"] = 700 }, at(2026, 12, 9)) check(0, m.seconds) check(700, m.whole) check(nil, m.change, "nothing this month")
m = MonthRun.of({ ["2026-11-25"] = 700, ["2026-12-05"] = 60 }, at(2026, 12, 9)) check(60, m.change, "it had begun later")
for _i, none in ipairs({ {}, false }) do
    m = MonthRun.of(none or nil, at(2026, 12, 9))
    check(0, m.seconds) check(0, m.whole) check(0, m.read) check(nil, m.change) check(9, #m.run)
end
-- (a day the statistics have wrong does not take anything away)
m = MonthRun.of({ ["2026-12-01"] = -500, ["2026-12-02"] = "x", ["2026-12-03"] = "90" }, at(2026, 12, 9)) check(90, m.seconds) check(1, m.read)
for d = 2, #m.run do assert(m.run[d] >= m.run[d - 1], "it never goes down") end
print("ok")
