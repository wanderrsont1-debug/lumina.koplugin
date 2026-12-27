-- Run from the plugin folder: luajit tests/book_end_test.lua
-- The day a book ends, from what was read of it.
package.path = "./?.lua;" .. package.path
local days, usual
package.preload["lumina.data.stats"] = function() return { bookDays = function() return days end, usualDay = function() return usual end } end
local BookEnd = require("lumina.data.book_end")

local now = os.time{ year = 2026, month = 12, day = 24, hour = 20 }
local function read(...)      -- { days ago, minutes, part }
    days = {}
    for _i, d in ipairs({ ... }) do
        days[#days + 1] = { ts = os.time{ year = 2026, month = 12, day = 24 - d[1], hour = 12 }, seconds = d[2] * 60, part = d[3] }
    end
end
local function plan(left, more)
    local book = { title = "Emma", md5 = "ab", pct = 0.4, seconds_left = left and left * 60 }
    for k, v in pairs(more or {}) do book[k] = v end
    return BookEnd.plan(book, now)
end
local function check(want, got) assert(want == got, tostring(want) .. " and not " .. tostring(got)) end

-- 20 minutes a day for a week, and 200 left: in ten days
read({ 6, 20, 0.05 }, { 5, 20, 0.1 }, { 4, 20, 0.15 }, { 3, 20, 0.2 }, { 2, 20, 0.25 }, { 1, 20, 0.3 }, { 0, 20, 0.4 })
local p = plan(200)
check("going", p.state) check(1200, p.pace) check(10, p.days) check("2027-01-03 12", os.date("%Y-%m-%d %H", p.date))
check(0, p.points[1].day) check(0, p.points[1].part) check(1, p.points[2].day) check(0.05, p.points[2].part)
check(7, p.points[#p.points].day) check(0.4, p.points[#p.points].part) check(8, #p.points) check(17, p.total)
-- what is left of today's reading may be enough
check(1, plan(15).days)
read({ 1, 30, 0.8 }, { 0, 10, 0.9 })
check(1200, plan(15).pace) check(1, plan(15).days) check(0, plan(10).days)
-- nothing read today: today is not counted against the pace, and can still be the last day
read({ 2, 40, 0.5 }, { 1, 20, 0.6 })
check(1800, plan(30).pace) check(0, plan(30).days) check(1, plan(31).days)
-- begun long ago and left for ten days: the pace of the month
read({ 40, 60, 0.1 }, { 10, 54, 0.3 })
p = plan(100)
check("going", p.state) check(54 * 60 / 27, p.pace)
-- the drawing goes back two months at most, from where the book was then
read({ 100, 30, 0.1 }, { 80, 30, 0.2 }, { 2, 30, 0.35 })
p = plan(100)
check(0.2, p.points[1].part) check(0, p.points[1].day) check(60, p.points[#p.points].day)
-- read before, a year ago or last week, and pages turned ahead: only this reading, and it never goes down
read({ 30, 60, 0.9 }, { 28, 60, 1 }, { 3, 30, 0.1 }, { 2, 30, 0.8 }, { 1, 30, 0.25 })
p = plan(100)
check("0:0 1:0.1 2:0.25 3:0.25 4:0.4", (function()
    local out = {}
    for i, w in ipairs(p.points) do out[i] = w.day .. ":" .. w.part end
    return table.concat(out, " ")
end)())
-- begun today
read({ 0, 30, 0.1 })
p = plan(60) check(1800, p.pace) check(2, p.days) check(2, #p.points) check(1, p.points[2].day)
-- only opened, or read for a few minutes: the pace of the reader, and not 47 seconds a day
usual = { seconds = 1500, total = 28 * 1500 }
read({ 0, 47 / 60, 0.01 })
p = plan(140) check("going", p.state) check(1500, p.pace) check(5, p.days)
read({ 1, 47 / 60, 0.01 }) check(5, plan(140).days)
read({ 3, 5, 0.01 }, { 2, 5, 0.02 }, { 0, 1, 0.03 }) check(1500, plan(140).pace)
-- a minute after two weeks without it: the month tells more than the week
read({ 20, 60, 0.2 }, { 14, 60, 0.4 }, { 0, 1, 0.41 }) check(121 * 60 / 21, plan(140).pace)
-- (from half an hour on it has a pace of its own)
read({ 1, 20, 0.05 }, { 0, 10, 0.1 }) check(900, plan(140).pace)
-- too little of everything, or no statistics
read({ 0, 47 / 60, 0.01 })
usual = { seconds = 47, total = 47 } check("unknown", plan(140).state)
usual = nil check("unknown", plan(140).state)
-- nothing to tell it from
check("unknown", plan(nil).state) check("unknown", plan(0).state)
read({ 90, 30, 0.1 }) check("unknown", plan(60).state)
read() check("unknown", plan(60).state) check("done", plan(nil, { done = true }).state) check(nil, plan(nil, { done = true }).date)
-- over, or left for later
read({ 9, 30, 0.5 }, { 3, 45, 1 })
p = plan(nil, { done = true })
check("done", p.state) check(75 * 60, p.spent) check(2, p.days) check("2026-12-21", os.date("%Y-%m-%d", p.date))
p = plan(60, { onhold = true })
check("onhold", p.state) check(3600, p.left) check("2026-12-21", os.date("%Y-%m-%d", p.date))
print("ok")
