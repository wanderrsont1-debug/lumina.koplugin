-- lumina/data/dates.lua — Lumina
-- Dates and times as text, in the language of KOReader. Builds no widgets.
--
-- os.date writes the names of days and months in English on most e-readers
-- (they have no other language installed), so the names go through KOReader's
-- own translations. A name that is not in English already is left as it is.

local _ = require("lumina.i18n")

local LuminaDates = {}

local ok_dt, datetime = pcall(require, "datetime")
if not ok_dt or type(datetime) ~= "table" then datetime = {} end

local function translated(map, name)
    local v = type(map) == "table" and map[name] or nil
    return type(v) == "string" and v ~= "" and v or name
end

local NAMES = {
    a = function(ts) return translated(datetime.shortDayOfWeekTranslation, os.date("%a", ts)) end,
    A = function(ts)
        local v = type(datetime.shortDayOfWeekToLongTranslation) == "table"
            and datetime.shortDayOfWeekToLongTranslation[os.date("%a", ts)]
        return v or os.date("%A", ts)
    end,
    b = function(ts) return translated(datetime.shortMonthTranslation, os.date("%b", ts)) end,
    B = function(ts) return translated(datetime.longMonthTranslation, os.date("%B", ts)) end,
}

-- os.date(fmt, ts) with the names of days and months translated.
function LuminaDates.format(fmt, ts)
    ts = ts or os.time()
    fmt = fmt:gsub("%%([aAbB])", function(c)
        return (NAMES[c](ts):gsub("%%", "%%%%"))
    end)
    return os.date(fmt, ts)
end

-- The day a calendar starts on, as os.date("*t").wday has it: Sunday (1) where calendars are printed
-- that way (Brazil, the United States), Monday (2) elsewhere.
function LuminaDates.weekStart()
    local lang = G_reader_settings and G_reader_settings:readSetting("language")
    if type(lang) ~= "string" or lang == "" or lang == "C" then lang = "en" end
    return (lang:match("^pt_BR") or lang == "en" or lang:match("^en_US")) and 1 or 2
end

-- The column (1 to 7) of a day in a calendar: `wday` as os.date("*t") has it (1 = Sunday).
function LuminaDates.weekColumn(wday)
    return (wday - LuminaDates.weekStart()) % 7 + 1
end

-- "5 h 12 min", "42 min", "3 h", "< 1 min"
function LuminaDates.duration(seconds)
    seconds = math.floor((tonumber(seconds) or 0) + 0.5)
    if seconds <= 0 then return string.format(_("%d min"), 0) end
    if seconds < 60 then return _("< 1 min") end
    local h = math.floor(seconds / 3600)
    local m = math.floor((seconds % 3600) / 60 + 0.5)
    if m == 60 then h, m = h + 1, 0 end
    if h == 0 then return string.format(_("%d min"), m) end
    if m == 0 then return string.format(_("%d h"), h) end
    return string.format(_("%d h %d min"), h, m)
end

return LuminaDates
