-- lumina/data/dates.lua — Lumina
-- Dates and times as text, in the language of KOReader. Builds no widgets.
--
-- os.date writes the names of days and months in English on most e-readers
-- (they have no other language installed), so the names go through KOReader's
-- own translations. A name that is not in English already is left as it is.

local _ = require("lumina.i18n")
local Names = require("lumina.data.names")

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

-- The name of a day or a month inside a sentence: with small letters, but in English.
function LuminaDates.inline(str)
    local lang = G_reader_settings and G_reader_settings:readSetting("language") or "en"
    return (lang == "C" or lang:match("^en")) and str or Names.lower(str)
end

-- "7 oct", or "7 oct 2026"
function LuminaDates.short(ts, year)
    return LuminaDates.inline((LuminaDates.format(year and "%d %b %Y" or "%d %b", ts):gsub("^0", "")))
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

-- "opened today", "opened 3 days ago"; after a month, the date.
function LuminaDates.opened(ts)
    local function noon(t)
        local d = os.date("*t", t)
        return os.time{ year = d.year, month = d.month, day = d.day, hour = 12 }
    end
    local now = os.time()
    local days = math.floor((noon(now) - noon(ts)) / 86400 + 0.5)
    if days <= 0 then return _("opened today") end
    if days == 1 then return _("opened yesterday") end
    if days <= 30 then return string.format(_("opened %d days ago"), days) end
    local this_year = os.date("%Y", ts) == os.date("%Y", now)
    return string.format(_("opened on %s"), LuminaDates.format(this_year and "%d %b" or "%b %Y", ts))
end

return LuminaDates
