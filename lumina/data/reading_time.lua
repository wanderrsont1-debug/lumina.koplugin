-- lumina/data/reading_time.lua — Lumina
-- About how long a book that was not begun takes to read: its length (see booklen.lua) times the pace of the reader,
-- which comes from the books read already (KOReader's statistics). Pages of the screen change with the size of the
-- letters, so the pace is counted in the same pages as the length. Builds no widgets.
--
--   ReadingTime.fill(entries, books, room)
--                                       sets e.seconds on list entries (nil when it cannot be told: comics and
--                                      documents are not read at the pace of a book). books: the whole library,
--                                      resolved, to work out the pace (or a function that gives it, for when it is
--                                      known already); without it, only a pace that is known already is used;
--                                      room: the seconds BookLen may spend
--   ReadingTime.text(seconds)          "7 h", "40 min": it is an estimate, so with no minutes after the hours
--   ReadingTime.days(seconds)          in how many days, reading as in the last four weeks; nil when that says nothing

local BookLen     = require("lumina.data.booklen")
local BookType    = require("lumina.data.booktype")
local LuminaDates = require("lumina.data.dates")
local LuminaStats = require("lumina.data.stats")

local ReadingTime = {}

local USUAL = 75                 -- seconds a page, until there is something to tell it from
local LEAST, MOST = 20, 300      -- a pace out of this is not one of reading
local BOOKS = 8                  -- the pace comes from so many books: each one has to be measured
local ENOUGH = 0.05              -- a book read less than this says nothing
local WEEKS = 28                 -- days

local known                      -- { fp, pace }

local function pace(books)
    local fp = LuminaStats.fingerprint() or ""
    if known and known.fp == fp then return known.pace end
    if not books then return nil end
    if type(books) == "function" then books = books() end
    local list, md5s = {}, {}
    for _i, b in ipairs(books or {}) do
        if b.md5 and (tonumber(b.pages) or 0) > 0 and (tonumber(b.percent) or 0) >= ENOUGH and BookType.of(b.file) == "book" then
            list[#list + 1] = b
            md5s[#md5s + 1] = b.md5
        end
    end
    local rates = LuminaStats.secondsPerPage(md5s)
    local read = {}
    for _i, b in ipairs(list) do if rates[b.md5] then read[#read + 1] = b end end
    table.sort(read, function(a, b)
        if a.percent ~= b.percent then return a.percent > b.percent end
        return a.file < b.file
    end)
    for i = #read, BOOKS + 1, -1 do read[i] = nil end
    BookLen.fill(read)
    local paces = {}
    for _i, b in ipairs(read) do
        local p = b.length and b.length > 0 and rates[b.md5] * b.pages / b.length
        if p and p >= LEAST and p <= MOST then paces[#paces + 1] = p end
    end
    table.sort(paces)
    known = { fp = fp, pace = paces[math.ceil(#paces / 2)] or USUAL }      -- (the one in the middle: a strange one does not count)
    return known.pace
end

function ReadingTime.fill(entries, books, room)
    if #entries == 0 then return entries end
    BookLen.fill(entries, room)
    local p = pace(books)
    for _i, e in ipairs(entries) do
        e.seconds = p and e.length and BookType.of(e.file) == "book" and e.length * p or nil
    end
    return entries
end

function ReadingTime.text(seconds)
    if not seconds then return nil end
    if seconds < 57 * 60 then return LuminaDates.duration(math.max(1, math.floor(seconds / 600 + 0.5)) * 600) end
    return LuminaDates.duration(math.floor(seconds / 3600 + 0.5) * 3600)
end

function ReadingTime.days(seconds)
    local read = seconds and LuminaStats.secondsSince(WEEKS)
    if not read or read / WEEKS < 5 * 60 then return nil end
    local days = math.ceil(seconds / (read / WEEKS))
    return days > 1 and days <= 90 and days or nil
end

return ReadingTime
