-- Run from the plugin folder: luajit tests/stats_records_test.lua
-- The records of Statistics (data/stats.lua): the best day, the best month, the longest streak and the month with the most
-- books finished. And who pays for the finished books: only the year and the screen of Statistics, not the week of Home.
package.path = "./?.lua;" .. package.path
local rows, asked, library = {}, {}, 0
package.preload["libs/libkoreader-lfs"] = function()
    return { attributes = function(_, what) if what == "mode" then return "file" end return { mode = "file", size = 1, modification = 1 } end }
end
package.preload["datastorage"] = function() return { getSettingsDir = function() return "/nowhere" end } end
package.preload["lumina.i18n"] = function() return function(s) return s end end
package.preload["lumina.data.perf"] = function() return { start = function() end, log = function() end } end
package.preload["lumina.data.mybooks"] = function() return { getBooks = function() library = library + 1 return {} end } end
package.preload["lumina.data.library"] = function() return {} end
G_reader_settings = { readSetting = function() return "en" end }
package.preload["lua-ljsqlite3/init"] = function()
    return { open = function()
        return { close = function() end, exec = function(_, sql)
            asked[#asked + 1] = sql
            if sql:find("sqlite_master", 1, true) then return nil end      -- (an old database: one pass, no file)
            if sql:find("GROUP BY d ORDER BY d", 1, true) then
                local days, secs = {}, {}
                for i, r in ipairs(rows) do days[i], secs[i] = r[1], r[2] end
                return #rows > 0 and { days, secs } or nil
            end
            if sql:find("COUNT(DISTINCT id_book) FROM (SELECT DISTINCT", 1, true) then return { { 640 }, { 9 } } end
        end }
    end }
end

local function stats(...)
    rows, asked, library = { ... }, {}, 0
    package.loaded["lumina.data.stats"] = nil
    return require("lumina.data.stats")
end
local function day(ts) return os.date("%Y-%m-%d", ts) end
local function at(y, m, d) return os.time{ year = y, month = m, day = d, hour = 20 } end

assert(stats().records({}) == nil, "no reading, no records")

local S = stats({ "2025-10-30", 600 }, { "2025-10-31", 1200 }, { "2025-11-01", 1200 }, { "2025-11-04", 7200 }, { "2026-02-28", 4000 },
    { "2026-03-01", 4000 }, { "2026-03-02", 4500 })
local r = S.records({ { last = at(2025, 11, 4) }, { last = at(2026, 3, 1) }, { last = at(2026, 3, 31) }, { last = at(2025, 10, 31) } })
assert(day(r.day.ts) == "2025-11-04" and r.day.seconds == 7200, "the day with the most reading")
assert(os.date("%Y-%m", r.month.ts) == "2026-03" and r.month.seconds == 8500, "the days of a month are added")
assert(r.streak.days == 3 and day(r.streak.from) == "2025-10-30" and day(r.streak.to) == "2025-11-01", "the first of two streaks of three days")
assert(os.date("%Y-%m", r.books.ts) == "2026-03" and r.books.n == 2, "the last day of a month is in it")
assert(S.records({}).books == nil and S.records(nil).books == nil, "none finished")
r = stats({ "2026-02-28", 60 }, { "2026-03-01", 60 }).records()
assert(day(r.day.ts) == "2026-03-01" and os.date("%Y-%m", r.month.ts) == "2026-03", "of two that are the same, the last one")
assert(day(r.streak.from) == "2026-02-28" and r.streak.days == 2, "a streak goes over the end of a month")
r = stats({ "2026-03-01", 60 }).records()
assert(r.streak.days == 1 and r.streak.from == r.streak.to, "one day of reading")

-- finishedIn: from the first second to the one before the last
local list = { { last = 30 }, { last = 20 }, { last = 10 } }
local n, some = S.finishedIn(list, 10, 30)
assert(n == 2 and some[1] == list[2] and some[2] == list[3])
assert(S.finishedIn(nil, 0, 1) == nil, "not known is not zero")

-- what Home asks for on every visit does not go over the library; the year does, and asks for no pages by itself
S = stats({ os.date("%Y-%m-%d"), 1800 })
local week = S.general("week", true, 0)
assert(week.seconds == 1800 and week.finished == nil and library == 0, "the week of Home is not to go over the library")
assert(week.from < os.time() and week.to > os.time())
asked = {}
local year = S.general("year", nil, 0)
assert(library == 1 and year.pages == nil)
for _i, sql in ipairs(asked) do assert(not sql:find("DISTINCT id_book, page", 1, true), "the pages of a year are asked for apart: " .. sql) end
local totals = S.yearTotals(0)
assert(totals.pages == 640 and totals.books == 9)
for _i, sql in ipairs(asked) do assert(not sql:find("%H", 1, true), "the hours of the day are not read any more") end

-- A month or a year that is not over is compared with the one before only up to the same day, and says which day that was
-- (prev_last); one that is over is compared whole, and there is no such day
local time, date, now = os.time, os.date, nil
os.time = function(t) return t and time(t) or now end
os.date = function(f, t) return date(f, t or now) end
local function general(y, m, d, range, back)
    now = time{ year = y, month = m, day = d, hour = 20 }
    return S.general(range, true, back)
end
S = stats({ "2025-12-15", 100 }, { "2025-12-16", 9000 }, { "2026-11-15", 600 }, { "2026-11-16", 9000 }, { "2026-12-15", 1200 })
local g = general(2026, 12, 15, "month", 0)
assert(g.seconds == 1200 and g.prev_seconds == 600 and day(g.prev_last) == "2026-11-15", "up to the same day of the month before")
g = general(2026, 12, 15, "month", 1)
assert(g.seconds == 9600 and g.prev_last == nil, "a month that is over")
g = general(2026, 12, 15, "year", 0)
assert(g.prev_seconds == 100 and day(g.prev_last) == "2025-12-15", "up to the same day of the year before")
assert(general(2026, 12, 15, "year", 1).prev_last == nil and general(2026, 12, 15, "week", 0).prev_last == nil)
assert(day(general(2027, 3, 31, "month", 0).prev_last) == "2027-02-28", "a shorter month: its last day")
assert(day(general(2027, 1, 1, "month", 0).prev_last) == "2026-12-01", "the month before is of another year")
assert(day(general(2028, 2, 29, "year", 0).prev_last) == "2027-02-28", "a leap year")
os.time, os.date = time, date
print("ok")
