-- lumina/data/home_picks.lua — Lumina
-- What the pages of the Home tab offer (Settings > Home > The Home tab shows, see ui/home_pages.lua): which books, and why. Builds no
-- widgets.
--
-- The queue only suggests a book that can be begun now: of a series, the first volume that was not read, when nothing of it is
-- being read. The draw takes any book of the library, also the ones that were read. Two files of the same book (an EPUB and
-- its PDF) count as one.
--
--   HomePicks.open()               reads the library once: what the others are asked with (`lib`)
--   HomePicks.volumes(lib)         -> { { name, now, after } }, how many series are being read. For each of them the book that
--                                  is being read and the volumes after it that were not, the last one opened first; a
--                                  series with nothing left after it is counted, but it is not in the list
--   HomePicks.draw(lib, last, room, seed, seen)
--                                  -> books, how many there are to choose from: up to `room` books of the library, at
--                                  random, and never more than half of it, so that there are others to draw. last: the
--                                  files of the last time, which stay where they were (one that is gone gives its place to
--                                  another). seen: other ones, and not the first `seen` of last
--   HomePicks.waiting(lib)         -> the books of the reader's queue, in order
--   HomePicks.queue(lib, room, timed)
--                                  -> list, how many are in the queue. list: { file, place, why, volume, seconds }, first
--                                  the reader's (with place: 1, 2...), then suggestions (without it) up to `room`. timed:
--                                  only the first so many get their seconds (a book may have to be measured for it)
--   HomePicks.running(lib)         -> { name, volumes, at, read, book, percent }, the series that is being read (the last one
--                                  opened), or nil. at: where in volumes the book is that is being read or, between two
--                                  volumes, the one that comes next (percent is nil then); read: how many were finished.
--                                  A series with only one volume here is not told: there is nothing to show of it
--   HomePicks.toRead(lib, run, room)   the seconds that are left of that series, or nil when it cannot be told for every
--                                  volume. room: the seconds that measuring them may take
--   HomePicks.time(lib, books)     sets b.seconds in these: about how long each takes (see reading_time.lua), or nil
--
-- The books are entries of the library (see data/mybooks.lua).
-- why: "next" (the volume before it was read), "new" (it came in the last month), "later" (the volume before it is being
-- read) or "unread".

local MyBooksData = require("lumina.data.mybooks")
local Names       = require("lumina.data.names")
local Queue       = require("lumina.data.queue")
local ReadingTime = require("lumina.data.reading_time")

local HomePicks = {}

local DAY = 86400
local NEW = 30 * DAY

local BEST = { finished = 4, reading = 3, onhold = 2, unread = 1 }

local function label(n) return n and ("%g"):format(n) or nil end

-- What two files of the same book have in common.
local function sameBook(b)
    if b.series and b.series_index then return Names.lower(b.series) .. " #" .. b.series_index end
    return b.sort_key .. " / " .. Names.lower(b.authors or "")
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
        if b.read then b.status = "finished" end
        if b.series and b.series_index then
            local key = Names.lower(b.series)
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

function HomePicks.volumes(lib)
    local out, reading = {}, 0
    for _i, s in ipairs(lib.series) do
        local open = {}
        for at, b in ipairs(s.volumes) do
            if b.status == "reading" then open[#open + 1] = { at = at, opened = lib.opened[b.file] or 0 } end
        end
        if open[1] then reading = reading + 1 end
        -- (two volumes at the same time: the last one opened, if there is something after it)
        table.sort(open, function(a, b)
            if a.opened ~= b.opened then return a.opened > b.opened end
            return a.at > b.at
        end)
        for _j, o in ipairs(open) do
            local after = {}
            for i = o.at + 1, #s.volumes do
                local b = s.volumes[i]
                if b.status == "unread" or b.status == "onhold" then after[#after + 1] = b end
            end
            if after[1] then
                out[#out + 1] = { name = s.name, key = s.key, now = s.volumes[o.at], after = after, opened = o.opened }
                break
            end
        end
    end
    table.sort(out, function(a, b)
        if a.opened ~= b.opened then return a.opened > b.opened end
        return a.key < b.key
    end)
    return out, reading
end

function HomePicks.running(lib)
    local best
    for _i, s in ipairs(lib.series) do
        local at, opened, read, last = nil, -1, 0, 0
        for i, b in ipairs(s.volumes) do
            if b.status == "finished" then
                read, last = read + 1, i
            elseif b.status == "reading" and (lib.opened[b.file] or 0) >= opened then
                at, opened = i, lib.opened[b.file] or 0
            end
        end
        local now = at ~= nil
        -- (between two volumes: the one after the last that was read. One that is on hold stops the series)
        if not at and last > 0 and s.volumes[last + 1] and s.volumes[last + 1].status == "unread" then at, opened = last + 1, s.opened end
        if at and #s.volumes > 1 and (not best or now and not best.now or now == best.now and opened > best.opened) then
            best = { name = s.name, volumes = s.volumes, at = at, read = read, book = s.volumes[at], now = now, opened = opened }
        end
    end
    if best and best.now then best.percent = math.max(0, math.min(1, tonumber(best.book.percent) or 0)) end
    return best
end

function HomePicks.toRead(lib, run, room)
    local left, total = {}, 0
    for _i, b in ipairs(run.volumes) do
        if b.status ~= "finished" then left[#left + 1] = b end
    end
    ReadingTime.fill(left, lib.books, room)
    for _i, b in ipairs(left) do
        if not b.seconds then return nil end
        local part = b.status ~= "unread" and math.max(0, math.min(1, tonumber(b.percent) or 0)) or 0
        -- (of the one that is being read, what its own statistics say: the card of the current book has the same number)
        local own = b == run.book and run.now and require("lumina.data.current_book").secondsLeft(b.file, part, b.pages)
        total = total + (own or b.seconds * (1 - part))
    end
    return total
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

function HomePicks.time(lib, books) return ReadingTime.fill(books, lib.books) end

function HomePicks.waiting(lib)
    local out, seen = {}, {}
    for _i, file in ipairs(Queue.waiting()) do
        local b = bookOf(lib, file)
        local same = sameBook(b)
        if not (seen[b.file] or seen[same]) then
            seen[b.file], seen[same] = true, true
            out[#out + 1] = b
        end
    end
    return out
end

function HomePicks.queue(lib, room, timed)
    local nexts, fresh, later = ready(lib)
    local why = {}
    for _i, b in ipairs(nexts) do why[b.file] = "next" end
    for _i, b in ipairs(later) do why[b.file] = "later" end
    local out, books, seen, total = {}, {}, {}, 0
    local function add(b, place, reason)
        seen[b.file], seen[sameBook(b)] = true, true
        if b.series then seen[Names.lower(b.series)] = true end
        if #out >= room then return end
        out[#out + 1] = { file = b.file, place = place, why = reason, volume = label(b.series_index) }
        books[#books + 1] = b
    end
    for _i, b in ipairs(HomePicks.waiting(lib)) do
        total = total + 1
        add(b, total, why[b.file] or (b.series_index and "later") or nil)
    end
    local function suggest(list, reason)
        for _i, b in ipairs(list) do
            if not (seen[b.file] or seen[sameBook(b)] or b.series and seen[Names.lower(b.series)]) then
                add(b, nil, reason or (lib.now - b.mtime < NEW and "new" or "unread"))
            end
        end
    end
    suggest(nexts, "next")
    suggest(fresh)
    suggest(later, "later")
    for i = #books, (timed or #books) + 1, -1 do books[i] = nil end
    ReadingTime.fill(books, lib.books)
    for i, b in ipairs(books) do out[i].seconds = b.seconds end
    return out, total
end

-- In an order that depends only on `seed` (a whole number).
local function shuffled(list, seed)
    table.sort(list, byPath)
    seed = math.floor(seed) % 2147483646 + 1
    for i = #list, 2, -1 do
        seed = seed * 16807 % 2147483647
        local j = seed % i + 1
        list[i], list[j] = list[j], list[i]
    end
    return list
end

-- Every book of the library, once: of two files of the same one, the one that says more.
local function each(lib)
    local by_book, out = {}, {}
    for _i, b in ipairs(lib.books) do
        local same = sameBook(b)
        local old = by_book[same]
        if not old or BEST[b.status] > BEST[old.status] or (b.status == old.status and byPath(b, old)) then by_book[same] = b end
    end
    for _same, b in pairs(by_book) do out[#out + 1] = b end
    return out
end

function HomePicks.draw(lib, last, room, seed, seen)
    local all, by_file = each(lib), {}
    for _i, b in ipairs(all) do by_file[b.file] = b end
    room = math.min(room, math.ceil(#all / 2))
    local was, kept, used = {}, {}, {}
    for i, file in ipairs(last) do
        if not seen then
            was[file] = true
            if i <= room and by_file[file] then kept[i], used[file] = by_file[file], true end
        elseif i <= seen then
            was[file] = true
        end
    end
    -- the new ones first; then, when there are not enough, the ones that were there
    local news, olds = {}, {}
    for _i, b in ipairs(shuffled(all, seed)) do
        if not used[b.file] then table.insert(was[b.file] and olds or news, b) end
    end
    local out, last_kept = {}, room
    for i = 1, room do
        local b = kept[i] or table.remove(news, 1) or table.remove(olds, 1)
        -- (no other one is left: the last of them takes the place, so the rest do not move)
        while not b and last_kept > i do
            b, kept[last_kept] = kept[last_kept], nil
            last_kept = last_kept - 1
        end
        if b then out[#out + 1] = b end
    end
    return out, #all
end

return HomePicks
