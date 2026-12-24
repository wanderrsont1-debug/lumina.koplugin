-- tests/calendar_test.lua — every calendar starts on the same day (LuminaDates.weekStart): Sunday in Brazil.
-- Run from the plugin folder: luajit tests/calendar_test.lua
package.path = "./?.lua;" .. package.path
package.preload["lumina.i18n"] = function() return function(s) return s end end
local lang
G_reader_settings = { readSetting = function() return lang end }
local Dates = require("lumina.data.dates")

local function row() local out = {} for wday = 1, 7 do out[wday] = Dates.weekColumn(wday) end return table.concat(out) end
for _i, l in ipairs({ "pt_BR", "en", "C" }) do
    lang = l
    assert(row() == "1234567", l .. ": from Sunday to Saturday, got " .. row())
end
lang = nil
assert(row() == "1234567", "no language set is English")
for _i, l in ipairs({ "es", "pt_PT", "de" }) do
    lang = l
    assert(row() == "7123456", l .. ": from Monday to Sunday, got " .. row())
end

-- No screen works the first day out by itself any more.
for _i, path in ipairs({ "lumina/data/stats.lua", "lumina/ui/general_stats.lua", "lumina/ui/home_calendar.lua" }) do
    local f = assert(io.open(path)) local code = f:read("*a") f:close()
    for line in code:gmatch("[^\n]+") do
        assert(not line:find("wday + 5) % 7", 1, true) or line:find("local idx", 1, true), path .. ": " .. line)
    end
end
print("ok")
