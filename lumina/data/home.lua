-- lumina/data/home.lua — Lumina
-- Assembles the data the home screen needs. Builds no widgets.

local _ = require("lumina.i18n")
local lfs             = require("libs/libkoreader-lfs")
local Finished        = require("lumina.data.finished")
local LuminaLibrary   = require("lumina.data.library")
local LuminaPerf      = require("lumina.data.perf")
local LuminaPrefs     = require("lumina.data.prefs")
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

-- The most recently opened book from ReadHistory that still exists, or nil.
function LuminaHomeData.getLatestRead()
    local ok, RH = pcall(require, "readhistory")
    if not ok or not RH or not RH.hist then return nil end
    for _i, entry in ipairs(RH.hist) do
        if entry.file and lfs.attributes(entry.file, "mode") == "file" then
            local info = LuminaLibrary.getDocInfoCached(entry.file) or {}
            return { file = entry.file, title = LuminaLibrary.getTitle(entry.file, info) }
        end
    end
    return nil
end

-- A random KOReader collection (ReadCollection), or nil when none exist.
local right_pick = nil  -- { right = the right column data }, see getHomeData

-- True when every book in the kept pick still exists, and its collection
-- (if any) still holds them.
local function stillValid(pick, all_files)
    local right = pick.right
    if right.collection then
        local ok, RC = pcall(require, "readcollection")
        local coll = ok and RC and RC.coll and RC.coll[right.collection]
        if not coll then return false end
        for _i, f in ipairs(right.files) do
            if not coll[f] or lfs.attributes(f, "mode") ~= "file" then return false end
        end
        return #right.files > 0
    end
    local all = {}
    for _i, f in ipairs(all_files) do all[f] = true end
    for _i, f in ipairs(right.files) do
        if not all[f] then return false end
    end
    return true
end

local finishHomeData

local function getRandomCollection()
    local ok, RC = pcall(require, "readcollection")
    if not ok or not RC or not RC.coll then return nil end

    local names = {}
    for name, items in pairs(RC.coll) do
        if next(items) ~= nil then
            names[#names + 1] = name
        end
    end
    if #names == 0 then return nil end

    local name = names[math.random(#names)]
    local files = {}
    for _i, item in pairs(RC.coll[name]) do
        if item.file and lfs.attributes(item.file, "mode") == "file" then
            files[#files + 1] = item.file
        end
    end
    if #files == 0 then return nil end
    return { name = name, files = files }
end

-- Reading stats line `pref` ("stats_line1" or "stats_line2") as set in
-- Lumina Settings: { text, action }, or nil when it shows nothing (stat set
-- to Nothing or unavailable, or empty custom text).
function LuminaHomeData.statsLine(pref)
    local text
    if LuminaPrefs.get(pref .. "_kind") == "text" then
        text = LuminaPrefs.get(pref .. "_text")
        if type(text) ~= "string" or text:match("^%s*$") then text = nil end
    else
        local line = LuminaStats.line(LuminaPrefs.get(pref))
        text = line and line.text() or nil
    end
    if not text then return nil end
    return { text = text, action = LuminaPrefs.get(pref .. "_action") }
end

-- Everything the home screen needs in one call:
--   reading  = { { file, percent }, ... }   (up to 12, newest first)
--   next_book = the next volume when the first of `reading` is finished (it is in
--              `reading` too, after it), or nil
--   my_books = { file, ... }                (3 most recently modified)
--   right    = { title, subtitle, files, collection } (a random collection, with
--              its ReadCollection name; or More Books, with no collection)
--   total    = number of books found
--   stats    = { line1, line2 } for the reading stats block, each
--              { text, action } or nil (see statsLine)
function LuminaHomeData.getHomeData()
    local t = LuminaPerf.start()
    local books = LuminaLibrary.scan()

    local all_files = {}
    for i, b in ipairs(books) do all_files[i] = b.file end

    local my_books = {}
    for i = 1, math.min(3, #all_files) do my_books[i] = all_files[i] end

    local my_set = {}
    for _i, f in ipairs(my_books) do my_set[f] = true end

    -- The random pick is kept for the whole KOReader session, so Home does
    -- not change under the reader's eyes each time a book closes. It is
    -- picked again only when its collection or books are gone.
    if right_pick and stillValid(right_pick, all_files) then
        local data_right = right_pick.right
        if not data_right.collection then data_right.subtitle = string.format(_("%d BOOKS"), #all_files) end
        return finishHomeData(t, all_files, my_books, data_right)
    end

    local right
    local coll = getRandomCollection()
    if coll then
        right = {
            title = coll.name,
            subtitle = _("COLLECTION"),
            collection = coll.name,  -- its key in ReadCollection
            files = LuminaLibrary.pickRandom(coll.files, 3),
        }
    else
        right = {
            title = _("More Books"),
            subtitle = string.format(_("%d BOOKS"), #all_files),
            files = LuminaLibrary.pickRandom(all_files, 3, my_set),
        }
    end

    right_pick = { right = right }
    return finishHomeData(t, all_files, my_books, right)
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

-- The rest of the Home data around the right column `right`.
finishHomeData = function(t, all_files, my_books, right)
    local t_read = LuminaPerf.start()
    local reading = LuminaHomeData.getCurrentlyReading(12)
    LuminaPerf.log("home currently reading", t_read, "books=%d", #reading)
    local t_stats = LuminaPerf.start()
    local data = {
        reading = reading,
        latest = LuminaHomeData.getLatestRead(),
        stats = {
            line1 = LuminaHomeData.statsLine("stats_line1"),
            line2 = LuminaHomeData.statsLine("stats_line2"),
        },
        my_books = my_books,
        right = right,
        total = #all_files,
    }
    LuminaPerf.log("home stats lines", t_stats)
    LuminaHomeData.addNextInSeries(data)
    LuminaPerf.log("home data", t, "books=%d", #all_files)
    return data
end

return LuminaHomeData
