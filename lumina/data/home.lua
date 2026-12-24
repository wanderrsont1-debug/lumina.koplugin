-- lumina/data/home.lua — Lumina
-- Assembles the data the home screen needs. Builds no widgets.

local lfs             = require("libs/libkoreader-lfs")
local Finished        = require("lumina.data.finished")
local LuminaLibrary   = require("lumina.data.library")
local LuminaPerf      = require("lumina.data.perf")
local LuminaStats     = require("lumina.data.stats")

local LuminaHomeData = {}

-- The last opened books, exactly as KOReader's history has them (most recent
-- first). No filter: finished and never-read books are included too.
-- Progress comes from each book's sidecar, remembered until its stamp
-- changes (see getDocInfoCached), so it is never stale. hours_left is estimated from the book's own reading stats (pages
-- left times average seconds per page), or nil when there are none.
function LuminaHomeData.getCurrentlyReading(n)
    local ok, RH = pcall(require, "readhistory")
    if not ok or not RH or not RH.hist then return {} end

    local entries = {}
    for _i, entry in ipairs(RH.hist) do entries[#entries + 1] = entry end
    table.sort(entries, function(a, b) return (a.time or 0) > (b.time or 0) end)

    local picked = {}
    for _i, entry in ipairs(entries) do
        if #picked >= n then break end
        local file = entry.file
        if file and lfs.attributes(file, "mode") == "file" then
            -- Read again only when the sidecar changed (its stamp), so a
            -- return from a book parses the one book that changed, not 12.
            local info = LuminaLibrary.getDocInfoCached(file) or {}
            Finished.note(file, info)   -- before it can be deleted from a computer
            picked[#picked + 1] = {
                file = file, percent = info.percent or 0,
                pages = info.pages, md5 = info.md5,
            }
        end
    end

    local md5s = {}
    for _i, b in ipairs(picked) do
        if b.md5 then md5s[#md5s + 1] = b.md5 end
    end
    local rates = LuminaStats.secondsPerPage(md5s)

    for _i, b in ipairs(picked) do
        local rate = b.md5 and rates[b.md5]
        if rate and b.pages and b.percent > 0 and b.percent < 1 then
            b.hours_left = b.pages * (1 - b.percent) * rate / 3600
        end
    end
    return picked
end

-- When the book read last is finished and its series goes on: the next volume, which is
-- put right after it in `reading` (marked `next`) and returned. Else nil.
local function findNext(reading)
    local last = reading[1]
    if not last then return nil end
    local MyBooksData = require("lumina.data.mybooks")
    if MyBooksData.statusOf(last.file) ~= "finished" and (tonumber(last.percent) or 0) < 1 then return nil end
    local b = MyBooksData.nextInSeries(last.file)
    if not b then return nil end
    local entry
    for i = 2, #reading do
        if reading[i].file == b.file then entry = table.remove(reading, i) break end
    end
    entry = entry or { file = b.file, percent = b.percent or 0, pages = b.pages, md5 = b.md5 }
    entry.next = true
    table.insert(reading, 2, entry)
    return entry
end

-- Sets data.next_book. (Also called when the cover browser has read new books: their
-- series is not known before that.)
function LuminaHomeData.addNextInSeries(data)
    local ok, book = pcall(findNext, data.reading)
    data.next_book = ok and book or nil
end

-- What there is to go on with, for "Continue and folders" (see ui/home_folders.lua). `recent`: files, the last one
-- opened first. At most `room` of { file, status = "reading" | "next" | "onhold", percent }: the ones being read, with
-- one place kept for the next volume of a series whose last one was finished, then more of these, then the ones on hold.
function LuminaHomeData.toContinue(recent, room)
    local MyBooksData = require("lumina.data.mybooks")
    local entries = {}
    for i, file in ipairs(recent) do entries[i] = { file = file } end
    MyBooksData.resolve(entries)
    local by = { reading = {}, onhold = {}, finished = {} }
    for _i, e in ipairs(entries) do
        if by[e.status] then table.insert(by[e.status], e) end
    end
    local nexts, seen = {}, {}
    for _i, e in ipairs(by.finished) do
        if #nexts >= room then break end
        local b = MyBooksData.nextInSeries(e.file)
        if b and not seen[b.file] and b.status == "unread" then
            seen[b.file] = true
            nexts[#nexts + 1] = { file = b.file, status = "next" }
        end
    end
    local out = {}
    local function take(list, most)
        for _i, e in ipairs(list) do
            if #out >= most then return end
            out[#out + 1] = { file = e.file, status = e.status, percent = e.percent }
        end
    end
    take(by.reading, #nexts > 0 and room - 1 or room)
    take(nexts, room)
    take(by.onhold, room)
    return out
end

-- Everything the home screen needs in one call:
--   reading  = { { file, percent }, ... }   (up to 12, newest first)
--   next_book = the next volume when the first of `reading` is finished (it is in
--              `reading` too, after it), or nil
function LuminaHomeData.getHomeData()
    local t = LuminaPerf.start()
    -- First, so what is known of the sidecars is up to date: a book opened for the first
    -- time has a new one (see sidecarStamp in library.lua). Remembered: Home asks for it again.
    LuminaLibrary.scan()
    local data = { reading = LuminaHomeData.getCurrentlyReading(12) }
    LuminaHomeData.addNextInSeries(data)
    LuminaPerf.log("home data", t, "books=%d", #data.reading)
    return data
end

return LuminaHomeData
