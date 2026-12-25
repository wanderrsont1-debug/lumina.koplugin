-- lumina/data/home_picks.lua — Lumina
-- What the Home tab offers over the folders, or on them (Settings > Home tab, see ui/home_folders.lua): which books, and
-- why. Builds no widgets.
--
-- Only a book that can be begun now is offered: of a series, the first volume that was not read, when nothing of it is
-- being read. Two files of the same book (an EPUB and its PDF) count as one.
--
--   HomePicks.open()               reads the library once: what the others are asked with (`lib`)
--   HomePicks.queue(lib, room)     -> list, how many are in the queue. list: { file, place, why, volume, seconds }, first
--                                  the reader's (with place: 1, 2...), then suggestions (without it) up to `room`
--   HomePicks.quick(lib)           -> { { file, pick = "next" | "shortest" | "waiting" | "random", since, seconds } }, one
--                                  for each reason that has a book
--   HomePicks.series(lib, room)    -> { { name, members, file, volume, status, percent, seconds } }: the series that are
--                                  not over, the ones with something read first. members: { file, status, percent, label }
--   HomePicks.folder(lib, files)   -> { file, title, status, percent, seconds }, the one to go on with in a folder, or nil
--                                  when all were read; and how many were read. files: by volume
--
-- why: "next" (the volume before it was read), "new" (it came in the last month), "later" (the volume before it is being
-- read) or "unread". seconds: about how long it takes (see reading_time.lua), or nil.

local MyBooksData = require("lumina.data.mybooks")
local Queue       = require("lumina.data.queue")
local ReadingTime = require("lumina.data.reading_time")

local HomePicks = {}

local DAY = 86400
local NEW = 30 * DAY
local MEASURING = 0.4            -- seconds to look for the shortest book, each time (what was measured is kept)

local BEST = { finished = 4, reading = 3, onhold = 2, unread = 1 }

local function label(n) return n and ("%g"):format(n) or nil end

-- What two files of the same book have in common.
local function sameBook(b)
    if b.series and b.series_index then return b.series:lower() .. " #" .. b.series_index end
    return b.sort_key .. " / " .. (b.authors or ""):lower()
end

local function byPath(a, b) return a.file < b.file end

local function openedTimes()
    local when = {}
    local ok, history = pcall(require, "readhistory")
    for _i, h in ipairs(ok and history.hist or {}) do
        if h.file and (h.time or 0) > (when[h.file] or 0) then when[h.file] = h.time end
    end
    return when
end

function HomePicks.open()
    local books = MyBooksData.resolve(MyBooksData.getBooks())
    local lib = { books = books, by_file = {}, series = {}, alone = {}, opened = openedTimes(), now = os.time() }
    local by_key = {}
    for _i, b in ipairs(books) do
        lib.by_file[b.file] = b
        -- (read to its last page: finished, also when nobody marked it)
        if (b.percent or 0) >= 1 and b.status ~= "onhold" then b.status = "finished" end
        if b.series and b.series_index then
            local key = b.series:lower()
            local s = by_key[key]
            if not s then
                s = { key = key, name = b.series, volumes = {}, opened = 0, begun = false }
                by_key[key] = s
                lib.series[#lib.series + 1] = s
            end
            -- one book for each volume: of two files, the one that says more
            local old = s.volumes[b.series_index]
            if not old or BEST[b.status] > BEST[old.status] or (b.status == old.status and byPath(b, old)) then
                s.volumes[b.series_index] = b
            end
            s.opened = math.max(s.opened, lib.opened[b.file] or 0)
            s.begun = s.begun or b.status ~= "unread"
        else
            lib.alone[#lib.alone + 1] = b
        end
    end
    for _i, s in ipairs(lib.series) do
        local list = {}
        for _n, b in pairs(s.volumes) do list[#list + 1] = b end
        table.sort(list, function(a, b) return a.series_index < b.series_index end)
        s.volumes = list
    end
    table.sort(lib.series, function(a, b)
        if a.begun ~= b.begun then return a.begun end
        if a.opened ~= b.opened then return a.opened > b.opened end
        return a.key < b.key
    end)
    return lib
end

-- The books that can be begun, by why (see the top): nexts and later as the series come, the last one opened first;
-- fresh, the ones with nothing before them, the last to come first.
local function ready(lib)
    local nexts, fresh, later = {}, {}, {}
    for _i, s in ipairs(lib.series) do
        local busy, first, from
        for i, b in ipairs(s.volumes) do
            if b.status == "reading" or b.status == "onhold" then busy = i end
            if b.status == "unread" and not first then first, from = b, i end
        end
        if first and busy then
            -- (what is being read may be ahead of a volume that was skipped)
            local after = s.volumes[busy + 1]
            if after and after.status == "unread" then later[#later + 1] = after end
        elseif first then
            local list = from > 1 and nexts or fresh
            list[#list + 1] = first
        end
    end
    local known = {}
    for _i, b in ipairs(lib.alone) do
        if b.status ~= "unread" then known[sameBook(b)] = true end
    end
    for _i, b in ipairs(lib.alone) do
        local key = sameBook(b)
        if b.status == "unread" and not known[key] then
            known[key] = true
            fresh[#fresh + 1] = b
        end
    end
    table.sort(fresh, function(a, b)
        if a.mtime ~= b.mtime then return a.mtime > b.mtime end
        return byPath(a, b)
    end)
    return nexts, fresh, later
end

local function bookOf(lib, file)
    if lib.by_file[file] then return lib.by_file[file] end
    if not lib.by_real then      -- (the collection has another path for the same file)
        lib.by_real = {}
        for _i, b in ipairs(lib.books) do lib.by_real[Queue.real(b.file)] = b end
    end
    return lib.by_real[file] or MyBooksData.entryOf(file)      -- (or it is of another folder)
end

function HomePicks.queue(lib, room)
    local nexts, fresh, later = ready(lib)
    local why = {}
    for _i, b in ipairs(nexts) do why[b.file] = "next" end
    for _i, b in ipairs(later) do why[b.file] = "later" end
    local out, books, seen, total = {}, {}, {}, 0
    local function add(b, place, reason)
        seen[b.file], seen[sameBook(b)] = true, true
        if b.series then seen[b.series:lower()] = true end
        if #out >= room then return end
        out[#out + 1] = { file = b.file, place = place, why = reason, volume = label(b.series_index) }
        books[#books + 1] = b
    end
    for _i, file in ipairs(Queue.waiting()) do
        local b = bookOf(lib, file)
        if not seen[b.file] then
            total = total + 1
            add(b, total, why[b.file] or (b.series_index and "later") or nil)
        end
    end
    local function suggest(list, reason)
        for _i, b in ipairs(list) do
            if not (seen[b.file] or seen[sameBook(b)] or b.series and seen[b.series:lower()]) then
                add(b, nil, reason or (lib.now - b.mtime < NEW and "new" or "unread"))
            end
        end
    end
    suggest(nexts, "next")
    suggest(fresh)
    suggest(later, "later")
    ReadingTime.fill(books, lib.books)
    for i, b in ipairs(books) do out[i].seconds = b.seconds end
    return out, total
end

-- The same number for the same book on the same day, and no other way to guess it: a book drawn from a hat a day.
local function drawn(file, day)
    local n = day % 65521
    for i = 1, #file do n = (n * 131 + file:byte(i)) % 1000003 end
    return (n * 7919) % 1000003
end

function HomePicks.quick(lib)
    local nexts, fresh = ready(lib)
    local all = {}
    for _i, b in ipairs(nexts) do all[#all + 1] = b end
    for _i, b in ipairs(fresh) do all[#all + 1] = b end
    local out, books, used = {}, {}, {}
    local function take(pick, b)
        if not b then return end
        used[b] = true
        out[#out + 1] = { file = b.file, pick = pick, since = pick == "waiting" and b.mtime or nil }
        books[#books + 1] = b
    end
    -- The one with the least of something, among those not taken yet.
    local function least(value)
        local best, best_value
        for _i, b in ipairs(all) do
            local v = not used[b] and value(b)
            if v and (not best or v < best_value or (v == best_value and byPath(b, best))) then best, best_value = b, v end
        end
        return best
    end
    take("next", nexts[1])
    ReadingTime.fill(all, lib.books, MEASURING)
    take("shortest", least(function(b) return b.seconds end))
    take("waiting", least(function(b) return b.mtime > 0 and b.mtime end))
    local today = os.date("*t", lib.now)
    today.hour = 12
    local day = math.floor(os.time(today) / DAY)
    take("random", least(function(b) return drawn(b.file, day) end))
    ReadingTime.fill(books, lib.books)
    for i, b in ipairs(books) do out[i].seconds = b.seconds end
    return out
end

-- Of books in order, the one to go on with: what is being read, then what was left, then the first not begun.
local function toOpen(list)
    for _i, want in ipairs({ "reading", "onhold", "unread" }) do
        for _j, b in ipairs(list) do if b.status == want then return b end end
    end
    return nil
end

function HomePicks.series(lib, room)
    local out, books, total = {}, {}, 0
    for _i, s in ipairs(lib.series) do
        local b = #s.volumes > 1 and toOpen(s.volumes)
        if b then total = total + 1 end
        if b and #out < room then
            local members = {}
            for i, m in ipairs(s.volumes) do
                members[i] = { file = m.file, status = m.status, percent = m.percent, label = label(m.series_index) }
            end
            out[#out + 1] = { name = s.name, members = members, file = b.file, volume = label(b.series_index),
                status = b.status, percent = b.percent }
            books[#books + 1] = b
        end
    end
    ReadingTime.fill(books, lib.books)
    for i, b in ipairs(books) do out[i].seconds = b.seconds end
    return out, total
end

function HomePicks.folder(lib, files)
    local list, read = {}, 0
    for _i, file in ipairs(files) do
        local b = lib.by_file[file]
        if b then
            list[#list + 1] = b
            if b.status == "finished" then read = read + 1 end
        end
    end
    local done = {}
    for _i, b in ipairs(list) do if b.status == "finished" then done[sameBook(b)] = true end end
    for i = #list, 1, -1 do
        if list[i].status == "unread" and done[sameBook(list[i])] then table.remove(list, i) end
    end
    local b = toOpen(list)
    if not b then return nil, read end
    -- An author has more than one series: the one that was begun goes on, before the first book of another.
    for i = 2, b.status == "unread" and #list or 0 do
        local last, this = list[i - 1], list[i]
        if this.status == "unread" and last.status == "finished" and this.series and last.series
            and this.series:lower() == last.series:lower() then
            b = this
            break
        end
    end
    if b.status == "unread" then ReadingTime.fill({ b }, lib.books) end
    return { file = b.file, title = b.title, status = b.status, percent = b.percent, seconds = b.seconds }, read
end

return HomePicks
