-- Run from the plugin folder: luajit tests/clock_test.lua
-- What the status bar shows where the time is (data/clock.lua): each layout, each way of writing the time and the date.
package.path = "./?.lua;" .. package.path
local twelve, words = false, {}
package.preload["lumina.i18n"] = function() return function(s) return words[s] or s end end
package.preload["lumina.data.dates"] = function()
    local PT = { ["%a"] = "Qui", ["%A"] = "Quinta-feira", ["%b"] = "Nov", ["%B"] = "Novembro" }
    return { format = function(code, t) return next(words) and PT[code] or os.date(code, t) end }
end
G_reader_settings = { isTrue = function(_, k) return k == "twelve_hour_clock" and twelve end }
local chosen = {}
package.preload["lumina.data.prefs"] = function() return { get = function(k) return chosen[k] end } end
local Clock = require("lumina.data.clock")

local T = os.time{ year = 2026, month = 11, day = 5, hour = 20, min = 7 }
local MORNING = os.time{ year = 2026, month = 11, day = 5, hour = 8, min = 7 }
local function is(want, got) assert(got == want, tostring(got) .. ", not " .. want) end

-- The time: KOReader's own way until another one is chosen.
is("20:07", Clock.timeText(T))
twelve = true
is("8:07 PM", Clock.timeText(T))
for id, want in pairs({ ["24"] = "20:07 08:07", ["24h"] = "20h07 8h07", ["12"] = "8:07 PM 8:07 AM", ["12s"] = "8:07 8:07" }) do
    chosen.clock_hour = id
    is(want, Clock.timeText(T) .. " " .. Clock.timeText(MORNING))
end
chosen.clock_hour, twelve = "sundial", false
is("20:07", Clock.timeText(T))
chosen.clock_hour = nil

-- The date, in English and in Portuguese (the month with no capital inside one).
local EN = { dm = "5 Nov", wdm = "Thu 5 Nov", dlong = "November 5", wlong = "Thursday, November 5", dmy = "5 Nov 2026", n1 = "05/11", n2 = "05/11/26",
    n3 = "05/11/2026", dot = "05.11.2026", iso = "2026-11-05", md = "Nov 5", mdn = "11/05/2026" }
local n = 0
for _i, id in ipairs(Clock.DATES) do is(EN[id] or id, Clock.dateText(id, T)) n = n + 1 end
for id in pairs(EN) do n = n - 1 assert(Clock.dateText(id, T)) end
assert(n == 0, "every way is here")
words = { ["%B %e"] = "%e de %B", ["%A, %B %e"] = "%A, %e de %B", ["%e %B %Y"] = "%e de %B de %Y" }
is("5 de novembro", Clock.dateText("dlong", T))
is("Quinta-feira, 5 de novembro", Clock.dateText("wlong", T))
is("Qui 5 Nov", Clock.dateText("wdm", T))
local time, day, date = Clock.popupLines(T)
is("20:07 Quinta-feira 5 de novembro de 2026", time .. " " .. day .. " " .. date)
words = {}
chosen.clock_date = "mdn"
is("November 5, 2026", (select(3, Clock.popupLines(T))))

-- What is shown.
chosen.clock_date = "n1"
for layout, want in pairs({ time = "20:07", day_time = "Thu 20:07", time_date = "20:07 \u{00B7} 05/11", date_time = "05/11 \u{00B7} 20:07", date = "05/11",
    two_lines = "20:07|05/11", custom = "20:07, Thu 5 Nov", ["a clock"] = "20:07" }) do
    chosen.clock_layout = layout
    is(want, table.concat(Clock.lines(T), "|"))
    -- (its page offers only what the layout has)
    is(tostring(want:find("05/11") ~= nil), tostring(Clock.hasDate()))
    is(tostring(want:find("20:07") ~= nil), tostring(Clock.hasTime()))
end
for _i, layout in ipairs(Clock.LAYOUTS) do assert(Clock.preview(layout) ~= "" and not Clock.preview(layout):find("\n")) end
print("clock: ok")
