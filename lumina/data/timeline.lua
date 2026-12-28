-- lumina/data/timeline.lua — Lumina
-- When each book was read, and the order of the timeline of the folders (ui/grid_timeline.lua): the last first. Draws nothing.
--
-- The date of a book is the first one there is:
--   marked as read:  the day it was marked (KOReader keeps it with the status), the last time it was opened (History), the
--                    last time its data changed, the date of its file
--   begun, on hold:  the last time it was opened (History), the last time its data changed, the day it got its status, the
--                    date of its file
-- KOReader's History can be cleared, and keeps 500 books: that is why it is not the only one. The date of the file is not when it
-- was read, so the screen says that it is that one.
-- A book that was never opened has no date of reading, and is not given another one: it goes after the months, in a part of its
-- own, the last added first. What has no date at all (an empty folder, a file with a broken date) is in the last part.
-- A folder is where the last of its books is, whatever folder inside it that book is in.
--
--   Timeline.arrange(items, about, added)   a new list, the mark of each item, and how many each part has
--       about(item)   the file of a book; or nil and the files of a folder
--       added(file)   the date of the file, or nil
--       mark          { part = "2026-12" | "todo" | "none", time, from = "read" | "opened" | "file", count = how many are in the
--                     part }. time and from are nil out of the months
--   Timeline.under(dirs, books)             { [dir] = the files in it, at any depth }

local LuminaLibrary     = require("lumina.data.library")
local LuminaMyBooksData = require("lumina.data.mybooks")
local Review            = require("lumina.data.review")

local Timeline = {}

local OLDEST = 946684800      -- the year 2000: an e-reader that lost its clock writes dates before it
local function good(time)
    time = tonumber(time)
    return time and time >= OLDEST and time or nil
end

-- "2026-12-08", as KOReader writes it. With the hour, when the book was opened for the last time on that same day.
local function dayTime(day, opened)
    local year, month, date = tostring(day or ""):match("^(%d%d%d%d)%-(%d%d)%-(%d%d)")
    if not year then return nil end
    if opened and os.date("%Y-%m-%d", opened) == table.concat({ year, month, date }, "-") then return opened end
    return good(os.time{ year = tonumber(year), month = tonumber(month), day = tonumber(date), hour = 12 })
end

local BEGUN = { complete = true, abandoned = true, reading = true }

-- The date and where it is from; without one, whether the book was opened at all.
local function ofBook(file, opened, added)
    local info = LuminaLibrary.getDocInfoCached(file) or {}
    opened = good(opened)
    if not (opened or BEGUN[info.status] or (tonumber(info.percent) or 0) > 0 or Review.isRead(info)) then return nil, nil, false end
    local day = dayTime(info.modified, opened)
    if info.status == "complete" and day then return day, "read" end
    local time = opened or good(LuminaLibrary.sidecarStamp(file)) or day
    if time then return time, "opened" end
    time = good(added)
    return time, time and "file", true
end

local function markOf(files, opened, added)
    local time, from, begun, newest = nil, nil, false, nil
    for _i, file in ipairs(files) do
        local file_date = good(added(file))
        local t, source, was_begun = ofBook(file, opened[file], file_date)
        if t and (not time or t > time) then time, from = t, source end
        begun = begun or was_begun
        if file_date and (not newest or file_date > newest) then newest = file_date end
    end
    if time then return { part = os.date("%Y-%m", time), time = time, from = from }, 1, time end
    if #files > 0 and not begun then return { part = "todo" }, 2, newest or 0 end
    return { part = "none" }, 3, 0
end

function Timeline.arrange(items, about, added)
    local opened = LuminaMyBooksData.openedTimes()
    local list, marks, counts, order = {}, {}, {}, {}
    for i, item in ipairs(items) do
        local file, files = about(item)
        local mark, group, time = markOf(file and { file } or files or {}, opened, added)
        list[i], marks[item], order[item] = item, mark, { group = group, time = time, at = i }
        counts[mark.part] = (counts[mark.part] or 0) + 1
    end
    for _item, mark in pairs(marks) do mark.count = counts[mark.part] end
    table.sort(list, function(a, b)
        local x, y = order[a], order[b]
        if x.group ~= y.group then return x.group < y.group end
        if x.time ~= y.time then return x.time > y.time end
        return x.at < y.at
    end)
    return list, marks, counts
end

local function clean(path) return (path:gsub("//+", "/")) end

function Timeline.under(dirs, books)
    local out, by_path = {}, {}
    for _i, dir in ipairs(dirs) do
        out[dir] = {}
        by_path[clean(dir)] = out[dir]
    end
    for _i, book in ipairs(books) do
        local dir = clean(book.file):match("^(.*)/[^/]*$")
        while dir and dir ~= "" do
            local files = by_path[dir]
            if files then files[#files + 1] = book.file end
            dir = dir:match("^(.*)/[^/]*$")
        end
    end
    return out
end

return Timeline
