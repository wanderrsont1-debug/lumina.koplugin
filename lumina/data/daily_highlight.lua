-- lumina/data/daily_highlight.lua — Lumina
-- One of the reader's own highlights for the day, for the Highlight card at the top of Home
-- (ui/home_quote.lua). Builds no widgets.
--
--   DailyHighlight.pick()   -> { file, text, page, date } or nil when no book of the history has a
--                              highlight that reads as a sentence. The same one all day.
--
-- The books come from KOReader's history, in an order that changes every day, and are opened one
-- at a time until one has a highlight that can be used: never the whole library. What was picked
-- is kept in the settings file, so it is the same after a restart, and it is picked again when it
-- was deleted from its book.

local lfs = require("libs/libkoreader-lfs")

local Annotations = require("lumina.data.annotations")

local DailyHighlight = {}

local KEY = "lumina_daily_highlight"
local MAX_BOOKS = 60                    -- how many books are opened at most, looking for one
local MIN_CHARS, MAX_CHARS = 20, 320    -- shorter is a word that was looked up; longer does not fit

local memo              -- { day, stamp, value }
local without = {}      -- [file] = the change time of its sidecar when it had nothing to show

local function stampOf(file)
    local ok, stamp = pcall(function() return require("lumina.data.library").sidecarStamp(file) end)
    return ok and stamp or nil
end

local function historyFiles()
    local ok, ReadHistory = pcall(require, "readhistory")
    local out = {}
    for _i, item in ipairs(ok and ReadHistory and ReadHistory.hist or {}) do
        if type(item.file) == "string" then out[#out + 1] = item.file end
    end
    return out
end

-- A number for `s` that looks random but is always the same.
local function hash(s)
    local h = 5381
    for i = 1, #s do h = (h * 33 + s:byte(i)) % 4294967291 end
    -- mixed once more: names that only differ in their last letters would stay in order
    return (h * 48271) % 2147483647
end

local function clean(text)
    return (tostring(text):gsub("%s+", " "):match("^ ?(.-) ?$"))
end

local function charCount(s)
    return select(2, s:gsub("[^\128-\191]", ""))
end

-- A highlight worth showing: a sentence, not a word or two.
local function usable(text)
    local n = charCount(text)
    if n < MIN_CHARS or n > MAX_CHARS then return false end
    local words = select(2, text:gsub("%S+", ""))
    return words >= 4 or #text > 2 * n      -- (Chinese or Japanese has no spaces between words)
end

local function highlightsOf(file)
    local ok, list = pcall(Annotations.load, file)
    local out = {}
    for _i, e in ipairs(ok and list or {}) do
        if e.kind == "highlight" and e.text then
            local text = clean(e.text)
            if usable(text) then out[#out + 1] = { file = file, text = text, page = e.page, date = e.date } end
        end
    end
    return out
end

local function search(day)
    local files = historyFiles()
    local order = {}
    for _i, file in ipairs(files) do order[#order + 1] = { file = file, n = hash(day .. file) } end
    table.sort(order, function(a, b)
        if a.n ~= b.n then return a.n < b.n end
        return a.file < b.file
    end)
    local opened = 0
    for _i, o in ipairs(order) do
        local stamp = stampOf(o.file)
        if stamp and without[o.file] ~= stamp and lfs.attributes(o.file, "mode") == "file" then
            if opened >= MAX_BOOKS then break end
            opened = opened + 1
            local list = highlightsOf(o.file)
            if #list > 0 then return list[hash(o.file .. day) % #list + 1] end
            without[o.file] = stamp
        end
    end
end

-- The one kept in `saved`, when its book still has it.
local function stillThere(saved)
    if type(saved.file) ~= "string" or type(saved.text) ~= "string" then return nil end
    if lfs.attributes(saved.file, "mode") ~= "file" then return nil end
    for _i, h in ipairs(highlightsOf(saved.file)) do
        if h.text == saved.text then return h end
    end
end

-- What says the memo is still good: the sidecar of its book or, with none picked, the one of the
-- book read last (a highlight may have been made in it).
local function memoStamp(value)
    local file = value and value.file or historyFiles()[1]
    return file and (file .. "|" .. tostring(stampOf(file))) or ""
end

function DailyHighlight.pick()
    local day = os.date("%Y-%m-%d")
    if memo and memo.day == day and memo.stamp == memoStamp(memo.value) then return memo.value end
    local saved = G_reader_settings:readSetting(KEY)
    local value = type(saved) == "table" and saved.day == day and stillThere(saved) or nil
    if not value then
        value = search(day)
        if value then
            G_reader_settings:saveSetting(KEY, { day = day, file = value.file, text = value.text })
        end
    end
    memo = { day = day, stamp = memoStamp(value), value = value }
    return value
end

return DailyHighlight
