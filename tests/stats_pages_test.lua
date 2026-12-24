-- Run from the plugin folder: luajit tests/stats_pages_test.lua
-- The pages of the week and of the month (data/stats.lua): they are asked of the readings of those days, not of
-- KOReader's `page_stat` view, which takes half a second on a Kindle; and of the view when there is nothing else.
package.path = "./?.lua;" .. package.path
local tables, asked = {}, {}
package.preload["libs/libkoreader-lfs"] = function()
    return { attributes = function(_, what) if what == "mode" then return "file" end return { mode = "file", size = 1, modification = 1 } end }
end
package.preload["datastorage"] = function() return { getSettingsDir = function() return "." end } end
package.preload["lumina.i18n"] = function() return function(s) return s end end
package.preload["lumina.data.dates"] = function() return { format = function() return "X" end } end
package.preload["lumina.data.perf"] = function() return { start = function() end, log = function() end } end
package.preload["lua-ljsqlite3/init"] = function()
    return { open = function()
        return { close = function() end, exec = function(_, sql)
            local name = sql:match("sqlite_master.*name = '([%w_]+)'")
            if name then return tables[name] and { { name } } or nil end
            asked[#asked + 1] = sql
            if sql:find("p.d, b.title", 1, true) then return { { "2026-12-24" }, { "Emma" }, { 4 } } end
            if sql:find("b.title, COUNT", 1, true) then return { { "Emma" }, { 7 } } end
        end }
    end }
end

local function run(with)
    tables, asked = with, {}
    package.loaded["lumina.data.stats"] = nil
    local res = require("lumina.data.stats").weekBookPages()
    assert(res.week.Emma == 7 and res.days["2026-12-24"].Emma == 4, "the numbers of the database")
    assert(#asked == 2, "two questions")
    return asked
end

for _i, sql in ipairs(run({ page_stat_data = true, numbers = true })) do
    assert(not sql:find("page_stat ", 1, true), "never the view: " .. sql)
    local days, pages = sql:find("s.start_time >= %d+"), sql:find("CROSS JOIN numbers", 1, true)
    assert(days and pages and days < pages, "first the days, then their pages: " .. sql)
    assert(select(2, sql:gsub("%(", "")) == select(2, sql:gsub("%)", "")), "the brackets match")
end
-- An old database has no page_stat_data (page_stat is a table there); and the numbers could go away one day.
for _i, with in ipairs({ {}, { page_stat_data = true }, { numbers = true } }) do
    for _j, sql in ipairs(run(with)) do
        assert(sql:find("FROM page_stat WHERE start_time >= %d+"), "the way it always was: " .. sql)
        assert(not sql:find("page_stat_data", 1, true) and not sql:find("numbers", 1, true))
    end
end
print("ok")
