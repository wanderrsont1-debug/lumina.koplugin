-- lumina/data/clock.lua — Lumina
-- What the status bar shows where the time used to be: the time alone, the date, or the two, as chosen in Settings >
-- Bars and fonts > Time and date. Builds no widgets: it only returns text.
--
-- There are three choices: what is shown (LAYOUTS), how the time is written (HOURS) and how the date is (DATES).
--
-- Every layout is a pattern, and the preset layouts are patterns too, so the custom pattern and the presets go through
-- the same code. A pattern is strftime-like (os.date), with a few additions:
--
--   %K   the time, written as chosen
--   %e   day of the month without a leading zero (5, not 05)
--   %n   a line break (the status bar shows two lines at most)
--   %a %A %b %B   weekday and month names, short / long, from KOReader's own
--                 translated names (datetime.lua), so the plugin has nothing
--                 of its own to translate
--
-- Anything else after a % goes to os.date (%H %M %I %p %d %m %y %Y %j ...).

local LuminaDates = require("lumina.data.dates")
local LuminaPrefs = require("lumina.data.prefs")
local _ = require("lumina.i18n")

local LuminaClock = {}

-- What is shown, in the order the Settings page lists it.
LuminaClock.LAYOUTS = { "time", "day_time", "time_date", "date_time", "date", "two_lines", "custom" }

-- How the time is written: as KOReader is set to show it, 20:27, 20h27, 8:27 PM and 8:27.
LuminaClock.HOURS = { "auto", "24", "24h", "12", "12s" }

-- How the date is written: 5 Nov, Thu 5 Nov, November 5, Thursday, November 5...
LuminaClock.DATES = { "dm", "wdm", "dlong", "wlong", "dmy", "n1", "n2", "n3", "dot", "iso", "md", "mdn" }

-- Pattern of the custom layout until the user writes their own.
LuminaClock.DEFAULT_PATTERN = "%K, %a %e %b"

---------------------------------------------------------------------------
-- Time and names
---------------------------------------------------------------------------

-- True when the clock shows 24-hour time: KOReader's own clock setting.
function LuminaClock.clock24()
    return not (G_reader_settings and G_reader_settings:isTrue("twelve_hour_clock"))
end

-- The way of writing the time that is chosen, one of HOURS.
function LuminaClock.hour()
    local id = tostring(LuminaPrefs.get("clock_hour"))
    for _i, h in ipairs(LuminaClock.HOURS) do
        if h == id then return id end
    end
    return "auto"
end

-- "22:42" or "10:42 PM". `id`: written in that way (nil: the one chosen).
function LuminaClock.timeText(t, id)
    id = id or LuminaClock.hour()
    if id == "auto" then id = LuminaClock.clock24() and "24" or "12" end
    if id == "24" then return os.date("%H:%M", t) end
    return (os.date(id == "24h" and "%Hh%M" or id == "12s" and "%I:%M" or "%I:%M %p", t):gsub("^0", ""))
end

-- Weekday and month names, translated by dates.lua.
local NAMES = { a = true, A = true, b = true, B = true }

---------------------------------------------------------------------------
-- Patterns
---------------------------------------------------------------------------

-- The text of `pattern` for time `t` (now when nil).
function LuminaClock.expand(pattern, t)
    t = t or os.time()
    local out, i, n = {}, 1, #pattern
    while i <= n do
        local c = pattern:sub(i, i)
        if c == "%" and i < n then
            local k = pattern:sub(i + 1, i + 1)
            i = i + 2
            local v
            if k == "%" then
                v = "%"
            elseif k == "K" then
                v = LuminaClock.timeText(t)
            elseif k == "n" then
                v = "\n"
            elseif k == "e" then
                v = tostring(tonumber(os.date("%d", t)) or "")
            elseif NAMES[k] then
                v = LuminaDates.format("%" .. k, t)
            else
                local ok, r = pcall(os.date, "%" .. k, t)
                v = (ok and type(r) == "string") and r or ("%" .. k)
            end
            out[#out + 1] = v
        else
            out[#out + 1] = c
            i = i + 1
        end
    end
    return table.concat(out)
end

-- The same for a date: the month has no capital inside one in Portuguese and Spanish ("23 de dezembro"), and KOReader has it
-- with one.
function LuminaClock.dated(pattern, t)
    return (LuminaClock.expand(pattern, t):gsub(" de (%u)", function(c) return " de " .. c:lower() end))
end

local function datePattern(id)
    if id == "dlong" then return _("%B %e") end
    if id == "wlong" then return _("%A, %B %e") end
    return ({
        dm = "%e %b", wdm = "%a %e %b", dmy = "%e %b %Y", n1 = "%d/%m", n2 = "%d/%m/%y", n3 = "%d/%m/%Y", dot = "%d.%m.%Y",
        iso = "%Y-%m-%d", md = "%b %e", mdn = "%m/%d/%Y",
    })[id]
end

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------

local function isLayout(id)
    for _i, l in ipairs(LuminaClock.LAYOUTS) do
        if l == id then return true end
    end
    return false
end

function LuminaClock.layout()
    local id = LuminaPrefs.get("clock_layout")
    return isLayout(id) and id or "time"
end

-- The way of writing the date that is chosen, one of DATES.
function LuminaClock.dateId()
    local id = LuminaPrefs.get("clock_date")
    return datePattern(id) and id or "wdm"
end

function LuminaClock.dateText(id, t) return LuminaClock.dated(datePattern(id or LuminaClock.dateId()), t) end

function LuminaClock.customPattern()
    local p = LuminaPrefs.get("clock_pattern")
    if type(p) == "string" and p ~= "" then return p end
    return LuminaClock.DEFAULT_PATTERN
end

-- The pattern of `layout` (the chosen one when nil).
function LuminaClock.pattern(layout)
    layout = layout or LuminaClock.layout()
    local date = datePattern(LuminaClock.dateId())
    if layout == "custom" then return LuminaClock.customPattern() end
    if layout == "day_time" then return "%a %K" end
    if layout == "time_date" then return "%K · " .. date end
    if layout == "date_time" then return date .. " · %K" end
    if layout == "date" then return date end
    if layout == "two_lines" then return "%K%n" .. date end
    return "%K"
end

-- What `layout` shows on the bar, now or at `t`.
local function textOf(layout, t)
    local pattern = LuminaClock.pattern(layout)
    return layout == "custom" and LuminaClock.expand(pattern, t) or LuminaClock.dated(pattern, t)
end

---------------------------------------------------------------------------
-- What the status bar and Settings show
---------------------------------------------------------------------------

-- The lines to draw, one or two: a third line and empty lines are dropped. A
-- pattern that comes out empty falls back to the time.
function LuminaClock.lines(t)
    local text = textOf(LuminaClock.layout(), t)
    local lines = {}
    for line in (text .. "\n"):gmatch("(.-)\n") do
        line = line:match("^%s*(.-)%s*$")
        if line ~= "" then lines[#lines + 1] = line end
        if #lines == 2 then break end
    end
    if #lines == 0 then lines[1] = LuminaClock.timeText(t) end
    return lines
end

-- A preview of `layout` (the chosen one when nil) for the Settings page, on one line: how it looks now.
function LuminaClock.preview(layout)
    local text = textOf(layout or LuminaClock.layout())
    return (text:gsub("%s*\n%s*", " / "))
end

-- Whether the chosen layout has a date or a time in it, so that the way of writing it matters.
function LuminaClock.hasDate()
    local layout = LuminaClock.layout()
    return layout ~= "time" and layout ~= "day_time" and layout ~= "custom"
end

function LuminaClock.hasTime() return LuminaClock.layout() ~= "date" end

-- For the popup opened by tapping the clock: the time and the full date.
function LuminaClock.popupLines(t)
    local id = LuminaClock.dateId()
    local date = LuminaClock.expand((id == "md" or id == "mdn") and "%B %e, %Y" or _("%e %B %Y"), t):gsub("^ ", "")
    -- ("24 de dezembro de 2026": the name of the month is not a capital there)
    if date:match("^%d+ de ") then date = date:gsub("%u", string.lower) end
    return LuminaClock.timeText(t), LuminaClock.expand("%A", t), date
end

return LuminaClock
