-- lumina/data/stats.lua — Lumina
-- Reading statistics from KOReader's statistics.sqlite3. Builds no widgets.

local lfs             = require("libs/libkoreader-lfs")
local _               = require("lumina.i18n")
local LuminaDates     = require("lumina.data.dates")
local Names           = require("lumina.data.names")

local LuminaStats = {}

-- Opens statistics.sqlite3, runs fn(conn) and closes it again.
-- Returns fn's result, or nil when the database or sqlite binding is unavailable.
local function withDB(fn)
    local ok_ds, DataStorage = pcall(require, "datastorage")
    if not ok_ds or not DataStorage then return nil end
    local db_path = DataStorage:getSettingsDir() .. "/statistics.sqlite3"
    if lfs.attributes(db_path, "mode") ~= "file" then return nil end

    local ok_sq, SQ3 = pcall(require, "lua-ljsqlite3/init")
    if not ok_sq or not SQ3 then return nil end

    local ok, result = pcall(function()
        local conn = SQ3.open(db_path)
        local ok_fn, res = pcall(fn, conn)
        pcall(function() conn:close() end)
        if not ok_fn then error(res) end
        return res
    end)
    if not ok then return nil end
    return result
end

-- Value in column `col` (1-based) of the first row of a query, or nil.
local function firstValue(conn, sql, col)
    local res = conn:exec(sql)
    return res and res[col] and res[col][1]
end

-- "<size>:<mtime>" of statistics.sqlite3, or nil. It changes whenever the
-- statistics plugin saves reading time, which happens while reading.
local function dbFingerprint()
    local ok_ds, DataStorage = pcall(require, "datastorage")
    if not ok_ds or not DataStorage then return nil end
    local attr = lfs.attributes(DataStorage:getSettingsDir() .. "/statistics.sqlite3")
    if not attr or attr.mode ~= "file" then return nil end
    return (attr.size or 0) .. ":" .. (attr.modification or 0)
end

-- The same, for what other files keep.
function LuminaStats.fingerprint() return dbFingerprint() end

-- Results kept until the database changes: { [key] = { fp, result } }. Home
-- asks for the same numbers on every visit; between reading sessions they
-- cannot change, so the database is not opened again.
local memo = {}

-- The part of the pass that is kept on disk (see "The pass, kept on disk" below). Both live here
-- because refresh() above them has to reach them.
local kept            -- the state of the file as it is in memory: nil until read
local rebuild_cache   -- true after refresh(): the next pass reads everything again and writes the file

-- Runs fn(conn) and returns { value = <its result> }, or nil when the
-- database is unavailable. The wrapper keeps a NULL result (nothing read in
-- that period) apart from a missing database. `key` names the query for
-- the memo; include anything the query depends on (a start time, ...).
-- The remembered result of a query, without running it: result, true when it is there
-- (the result may be nil: the database could not be read), nil, false when it is not.
local function peek(key)
    local fp = dbFingerprint()
    local m = memo[key]
    if fp and m and m.fp == fp then return m.result, true end
    return nil, false
end

local function query(key, fn)
    local fp = dbFingerprint()
    if not fp then return nil end
    local m = memo[key]
    if m and m.fp == fp then return m.result end
    local result = withDB(function(conn) return { value = fn(conn) } end)
    memo[key] = { fp = fp, result = result }
    return result
end

-- The statistics plugin keeps the pages of the book being read in memory and writes them to the
-- database later, so what it has not written yet is not in the numbers. Writes them now.
-- Only for the person who asks (the refresh button of the statistics screen): nothing calls this
-- by itself. Returns true when it was written.
function LuminaStats.flushPending()
    local ok_pl, PluginLoader = pcall(require, "pluginloader")
    if not ok_pl or not PluginLoader or type(PluginLoader.getPluginInstance) ~= "function" then return false end
    local plugin = PluginLoader:getPluginInstance("statistics")
    if type(plugin) ~= "table" or type(plugin.insertDB) ~= "function" then return false end
    if type(plugin.isEnabled) == "function" and not plugin:isEnabled() then return false end
    return (pcall(plugin.insertDB, plugin))
end

-- Writes what is pending (see flushPending) and forgets every result kept until now, so the next
-- question reads the database again even if its size and date did not change.
function LuminaStats.refresh()
    LuminaStats.flushPending()
    memo = {}
    kept, rebuild_cache = nil, true
end

-- os.time() of today 00:00, local time.
local function todayStart()
    local now = os.date("*t")
    return os.time{ year = now.year, month = now.month, day = now.day, hour = 0, min = 0, sec = 0 }
end

-- Average seconds spent per distinct page, keyed by partial md5 checksum.
-- Books with no statistics are left out of the result.
function LuminaStats.secondsPerPage(md5s)
    local rates = {}
    if #md5s == 0 then return rates end
    local fp = dbFingerprint()
    local key = "rates:" .. table.concat(md5s, ",")
    local m = memo[key]
    if fp and m and m.fp == fp then return m.result end

    withDB(function(conn)
        -- Fast path: KOReader keeps each book's total reading time and distinct
        -- pages in its own row, so every book comes from ONE small query. The
        -- per-page view below is what took hundreds of milliseconds. A book
        -- whose row has no totals (older database) goes the long way after.
        local slow = {}
        local quoted = {}
        for _i, md5 in ipairs(md5s) do
            if md5:match("^%x+$") then quoted[#quoted + 1] = "'" .. md5 .. "'" end
        end
        local answered = {}
        local ok_fast = pcall(function()
            local res = conn:exec("SELECT md5, total_read_time, total_read_pages FROM book WHERE md5 IN ("
                .. table.concat(quoted, ",") .. ") ORDER BY last_open ASC;")
            if res and res[1] then
                for i, md5 in ipairs(res[1]) do
                    local total, pages = tonumber(res[2] and res[2][i]), tonumber(res[3] and res[3][i])
                    if total and pages then
                        answered[md5] = true
                        rates[md5] = (pages > 0 and total > 0) and (total / pages) or nil
                    else
                        answered[md5] = nil
                        rates[md5] = nil
                    end
                end
            end
        end)
        for _i, md5 in ipairs(md5s) do
            if md5:match("^%x+$") and not (ok_fast and answered[md5]) then slow[#slow + 1] = md5 end
        end
        if ok_fast and #slow > 0 then
            -- a book the database has no row for needs no long query either
            local known = {}
            local ok_known = pcall(function()
                local res = conn:exec("SELECT md5 FROM book WHERE md5 IN (" .. table.concat(quoted, ",") .. ");")
                if res and res[1] then for _j, m in ipairs(res[1]) do known[m] = true end end
            end)
            if ok_known then
                local keep = {}
                for _j, md5 in ipairs(slow) do if known[md5] then keep[#keep + 1] = md5 end end
                slow = keep
            end
        end
        for _i, md5 in ipairs(slow) do
            do
                local id = firstValue(conn, string.format(
                    "SELECT id FROM book WHERE md5 = '%s' ORDER BY last_open DESC LIMIT 1;", md5), 1)
                if id then
                    local res = conn:exec(string.format(
                        "SELECT SUM(duration), COUNT(DISTINCT page) FROM page_stat WHERE id_book = %d;",
                        tonumber(id)))
                    local total = res and res[1] and tonumber(res[1][1])
                    local pages = res and res[2] and tonumber(res[2][1])
                    if total and pages and pages > 0 then
                        rates[md5] = total / pages
                    end
                end
            end
        end
    end)
    if fp then memo[key] = { fp = fp, result = rates } end
    return rates
end

-- Seconds left to finish each book, keyed by partial md5: the pages not read yet
-- times the seconds a page of that book has taken. `books` is a list of
-- { md5, pages, percent }. Books not started, finished, or with no reading behind
-- them are left out: there is nothing to tell the time from.
function LuminaStats.secondsLeft(books)
    local ask, md5s = {}, {}
    for _i, b in ipairs(books) do
        local pct, pages = tonumber(b.percent), tonumber(b.pages)
        if type(b.md5) == "string" and pct and pages and pages > 0 and pct > 0 and pct < 1 then
            ask[#ask + 1] = { md5 = b.md5, pages_left = pages * (1 - pct) }
            md5s[#md5s + 1] = b.md5
        end
    end
    local left = {}
    local rates = LuminaStats.secondsPerPage(md5s)
    for _i, b in ipairs(ask) do
        if rates[b.md5] then left[b.md5] = b.pages_left * rates[b.md5] end
    end
    return left
end

-- Reading statistics of one book, by its partial md5. Returns nil when the
-- statistics database is unavailable; otherwise a table with:
--   seconds, pages (distinct), days (with reading), first and last (os.time or nil),
--   book_pages (the page count the statistics use),
--   week = the last 7 days, today last: { label = "M", seconds = 0, pages = 0, ts = os.time (noon), today = false }
function LuminaStats.bookStats(md5)
    if type(md5) ~= "string" or not md5:match("^%x+$") then return nil end
    local today = todayStart()
    local r = query("book:" .. md5 .. ":" .. today, function(conn)
        local where = string.format("id_book IN (SELECT id FROM book WHERE md5 = '%s')", md5)
        local res = conn:exec("SELECT SUM(duration), COUNT(DISTINCT page),"
            .. " COUNT(DISTINCT date(start_time, 'unixepoch', 'localtime')),"
            .. " MIN(start_time), MAX(start_time) FROM page_stat WHERE " .. where .. ";")
        local function num(col) return res and res[col] and tonumber(res[col][1]) end
        local out = {
            seconds = num(1) or 0, pages = num(2) or 0, days = num(3) or 0,
            first = num(4), last = num(5),
        }
        out.book_pages = tonumber(firstValue(conn, string.format(
            "SELECT pages FROM book WHERE md5 = '%s' ORDER BY last_open DESC LIMIT 1;", md5), 1))
        -- seconds read on each of the last 7 days
        local per_day, pages_day = {}, {}
        local wk = conn:exec(string.format(
            "SELECT date(start_time, 'unixepoch', 'localtime') AS d, SUM(duration), COUNT(DISTINCT page)"
            .. " FROM page_stat WHERE %s AND start_time >= %d GROUP BY d;", where, today - 8 * 86400))
        if wk and wk[1] and wk[2] then
            for i, d in ipairs(wk[1]) do
                per_day[d] = tonumber(wk[2][i]) or 0
                pages_day[d] = wk[3] and tonumber(wk[3][i]) or 0
            end
        end
        local now = os.date("*t")
        out.week = {}
        for offset = 6, 0, -1 do
            local ts = os.time{ year = now.year, month = now.month, day = now.day - offset, hour = 12 }
            out.week[#out.week + 1] = {
                label = LuminaDates.format("%a", ts):match("^[%z\1-\127\194-\244][\128-\191]*"):upper(),
                seconds = per_day[os.date("%Y-%m-%d", ts)] or 0,
                pages = pages_day[os.date("%Y-%m-%d", ts)] or 0,
                ts = ts,
                today = offset == 0,
            }
        end
        return out
    end)
    return r and r.value or nil
end

-- ── General statistics (all books together) ────────────────────────────────
-- What ui/general_stats.lua shows. Every function returns nil when the
-- statistics database is unavailable.
--
-- Speed. KOReader's `page_stat` is a VIEW: for every row it works out which
-- pages the row covers (a join with a table of numbers), so any query on it
-- touches far more rows than the reading really has. The screen needs only
-- times for most of what it shows, and those are in `page_stat_data`, the real
-- table underneath. So:
--   * ONE pass over that table (seconds per day) gives
--     the bars, the days read, the heat grid, the streaks, the records and the
--     totals of every range. Nothing else scans the whole reading.
--   * The view is used only for the distinct pages of a range (week, month,
--     year), never for the whole history; for "all time" the pages come from
--     the total each book keeps in its own row. And not as it is: asked for some days, SQLite goes
--     through the whole table of numbers, and looks for the rows of those days again for each of
--     them. pagesSince() works out the same pages from the rows of those days only.
--   * Every query is timed in KOReader's log ("[lumina perf] stats ...").
-- A database without `page_stat_data` (an old one) is read through `page_stat`.

local LuminaPerf = require("lumina.data.perf")

-- os.time() of 00:00, `offset` days before today (local time).
local function dayStart(offset)
    local now = os.date("*t")
    return os.time{ year = now.year, month = now.month, day = now.day - offset, hour = 0, min = 0, sec = 0 }
end

-- os.time() of 00:00 on the 1st of the month `offset` months before this one.
local function monthStart(offset)
    local now = os.date("*t")
    return os.time{ year = now.year, month = now.month - offset, day = 1, hour = 0, min = 0, sec = 0 }
end

-- os.time() of 00:00 on Jan 1st of the year `offset` years before this one.
local function yearStart(offset)
    local now = os.date("*t")
    return os.time{ year = now.year - offset, month = 1, day = 1, hour = 0, min = 0, sec = 0 }
end

local function dayKey(t) return os.date("%Y-%m-%d", t) end

-- The first letter (a whole UTF-8 character) of a text, in capitals when it has them.
local function initial(text)
    local c = (text or ""):match("^[%z\1-\127\194-\244][\128-\191]*") or ""
    return c:upper()
end

-- The ranges of the general screen: how many days or months they cover.
local RANGES = {
    week  = { kind = "day",       n = 7 },
    month = { kind = "cal_month", n = 1 },
    year  = { kind = "cal_year",  n = 12 },
}

-- Where a range starts: `back` 0 is the range that ends today, 1 the one before it.
local function rangeFrom(r, back)
    if r.kind == "day" then return dayStart(r.n * (back + 1) - 1) end
    if r.kind == "cal_month" then return monthStart(back) end
    if r.kind == "cal_year" then return yearStart(back) end
    return monthStart(r.n * (back + 1) - 1)
end

-- The table the times are read from, found once: the real one when there is one.
local time_table

local function timeTable(conn)
    if time_table then return time_table end
    local ok, name = pcall(firstValue, conn,
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'page_stat_data';", 1)
    time_table = (ok and name) and "page_stat_data" or "page_stat"
    return time_table
end

-- What `page_stat` has from `from` on (and before `to`, when there is one), to go after a FROM: the
-- same rows, found the other way round (see "Speed" above). First the readings of those days, by the
-- index of their times; then the pages each one covers, as the view does it (the pages of the book
-- may be others by now, with another font size). CROSS JOIN is what keeps SQLite in that order.
local PAGES = "(SELECT r.id_book AS id_book, r.first_page + n.number - 1 AS page, r.start_time AS start_time,"
    .. " r.duration / (r.last_page - r.first_page + 1) AS duration"
    .. " FROM (SELECT s.id_book, s.start_time, s.duration,"
    .. " ((s.page - 1) * b.pages) / s.total_pages + 1 AS first_page,"
    .. " max(((s.page - 1) * b.pages) / s.total_pages + 1, (s.page * b.pages) / s.total_pages) AS last_page"
    .. " FROM page_stat_data s CROSS JOIN book b WHERE b.id = s.id_book AND %s) r"
    .. " CROSS JOIN numbers n WHERE n.number <= r.last_page - r.first_page + 1)"
local has_numbers

local function pagesSince(conn, from, to)
    local when = string.format("start_time >= %d", from) .. (to and string.format(" AND start_time < %d", to) or "")
    if has_numbers == nil then
        local ok, name = pcall(firstValue, conn,
            "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'numbers';", 1)
        has_numbers = (ok and name) and true or false
    end
    if not has_numbers or timeTable(conn) ~= "page_stat_data" then
        return "(SELECT id_book, page, start_time, duration FROM page_stat WHERE " .. when .. ")"
    end
    return PAGES:format((when:gsub("start_time", "s.start_time")))
end

-- The days a book was read, by its partial md5, the first one first: { { ts = os.time (noon), seconds, part } }, `part` how
-- far in the book the last page of that day was (0 to 1; nil when it cannot be told). {} when there is nothing.
function LuminaStats.bookDays(md5)
    if type(md5) ~= "string" or not md5:match("^%x+$") then return {} end
    local r = query("days:" .. md5, function(conn)
        local real = timeTable(conn) == "page_stat_data"
        -- (with one MAX in the query, SQLite takes `page` from the row that has it: the last one of the day)
        local rows = conn:exec(string.format("SELECT date(start_time, 'unixepoch', 'localtime') AS d, SUM(duration), page, %s, MAX(start_time)"
            .. " FROM %s WHERE id_book IN (SELECT id FROM book WHERE md5 = '%s') GROUP BY d ORDER BY d;",
            real and "total_pages" or "0", timeTable(conn), md5))
        local out = {}
        for i, d in ipairs(rows and rows[1] or {}) do
            local y, m, dd = tostring(d):match("^(%d+)-(%d+)-(%d+)$")
            local seconds, page, total = tonumber(rows[2][i]) or 0, tonumber(rows[3][i]), tonumber(rows[4][i]) or 0
            if y and seconds > 0 then
                out[#out + 1] = {
                    ts = os.time{ year = tonumber(y), month = tonumber(m), day = tonumber(dd), hour = 12 }, seconds = seconds,
                    part = page and total > 0 and math.min(1, page / total) or nil,
                }
            end
        end
        return out
    end)
    return r and r.value or {}
end

-- Seconds read in the last `days` days, today included; nil when there are no statistics. (By the index of the times,
-- so it is quick: it does not need the pass below.)
function LuminaStats.secondsSince(days)
    local from = dayStart(days - 1)
    local r = query("since:" .. from, function(conn)
        return tonumber(firstValue(conn, string.format("SELECT SUM(duration) FROM %s WHERE start_time >= %d;", timeTable(conn), from), 1))
    end)
    return r and r.value or nil
end

-- What is read on a usual day, all the books together: { seconds (a day, over the last `days` days, or since the first
-- reading in them), total (in those days) }; nil when there are no statistics.
function LuminaStats.usualDay(days)
    local from = dayStart(days - 1)
    local r = query("usual:" .. from, function(conn)
        local rows = conn:exec(string.format("SELECT SUM(duration), MIN(start_time) FROM %s WHERE start_time >= %d;", timeTable(conn), from))
        local total, first = tonumber(rows and rows[1] and rows[1][1]) or 0, tonumber(rows and rows[2] and rows[2][1])
        if total <= 0 or not first then return { seconds = 0, total = 0 } end
        local t = os.date("*t", first)
        local since = os.difftime(dayStart(0), os.time{ year = t.year, month = t.month, day = t.day, hour = 0 })
        return { seconds = total / math.max(1, math.min(days, math.floor(since / 86400 + 0.5) + 1)), total = total }
    end)
    return r and r.value or nil
end

-- query(), with the time it took in the log (only when it really ran).
local function timedQuery(key, label, fn)
    return query(key, function(conn)
        local t = LuminaPerf.start()
        local res = fn(conn)
        LuminaPerf.log("stats " .. label, t)
        return res
    end)
end

-- ── The pass, kept on disk ───────────────────────────────────────────────────
-- The pass reads every row of the database (each start_time is turned into a local date),
-- so it is the slowest thing the screen does, and it used to run again after every reading session
-- (the database changes then, and what `memo` kept is dropped). The days that are over do not change,
-- so their part is kept in a file and only the last days are read again:
--
--   closed  the rows with start_time < `cutoff` (midnight, KEEP_OPEN_DAYS days ago): kept in
--           lumina_stats_cache.lua as { d = days, s = the seconds of each }
--   open    the rows from `cutoff` on: read again on every pass (a few days, so it is cheap)
--
-- The file is used only while it proves to be right. It also holds `sig`: the count of the closed
-- rows, the sum of their durations and their first and last start_time. Every pass asks the database
-- for the same four numbers (one plain scan, no date conversion: far cheaper than the pass). If they
-- are not the same - rows written late (the statistics plugin writes the pages of a book when it is
-- closed), the statistics of a book reset or deleted, statistics synchronised from another device,
-- another database, a clock that was wrong - the file is dropped and the closed part is read from the
-- database again, which is the work that was done before. The same happens when the file is missing,
-- cannot be read, is from another version or was written under another time zone. So the result is
-- always the one a full pass would give: the file only saves work. Any error on this way falls back
-- to the full pass (scanAll).
-- The file is written once a day at most (when `cutoff` moves on), not on every pass.
-- Not for a database without page_stat_data (an old one): its times come from a view that is slow to
-- scan, so it keeps the full pass.
-- LuminaStats.refresh() (the refresh button of the screen) drops the file and writes it again.

local CACHE_NAME     = "lumina_stats_cache.lua"
local CACHE_VERSION  = 2     -- goes up when the pass changes what it keeps, so old files are ignored
local KEEP_OPEN_DAYS = 7     -- the days before today that are read again on every pass

-- Adds the rows of the query of a pass ("d", seconds) to acc = { days, secs }.
local function addRows(acc, rows)
    if not (rows and rows[1]) then return end
    for i, d in ipairs(rows[1]) do
        local s = tonumber(rows[2] and rows[2][i]) or 0
        if acc.secs[d] == nil then
            acc.secs[d] = 0
            acc.days[#acc.days + 1] = d
        end
        acc.secs[d] = acc.secs[d] + s
    end
end

-- The rows read for [lo, hi) (lo 0: from the very first, hi nil: up to the last), grouped by day.
-- Nothing is left out between two ranges that meet, whatever start_time a row has.
local function groupRows(conn, tbl, lo, hi)
    local conds = {}
    if lo > 0 then conds[#conds + 1] = string.format("start_time >= %d", lo) end
    if hi then conds[#conds + 1] = string.format("start_time < %d", hi) end
    local where = #conds > 0 and (" WHERE " .. table.concat(conds, " AND ")) or ""
    return conn:exec("SELECT date(start_time, 'unixepoch', 'localtime') AS d,"
        .. " SUM(duration) FROM " .. tbl .. where .. " GROUP BY d ORDER BY d;")
end

-- The pass as it was: every row of the database in one query.
local function scanAll(conn, tbl)
    local acc = { days = {}, secs = {} }
    local rows = conn:exec("SELECT date(start_time, 'unixepoch', 'localtime') AS d,"
        .. " SUM(duration) FROM " .. tbl .. " GROUP BY d ORDER BY d;")
    addRows(acc, rows)
    return acc
end

-- { n, sum, min, max } of the rows before `cutoff`: what the file must have kept for them.
-- NOT INDEXED: KOReader's database may have an index on start_time, and with it the database would
-- jump from the index to every row for the sum, which is several times slower than reading the table
-- from start to end; this way it is one plain scan whatever indexes there are.
local function signature(conn, tbl, cutoff)
    local rows = conn:exec(string.format(
        "SELECT COUNT(*), SUM(duration), MIN(start_time), MAX(start_time) FROM %s NOT INDEXED"
        .. " WHERE start_time < %d;", tbl, cutoff))
    if not (rows and rows[1] and rows[1][1] ~= nil) then return nil end
    local function num(col) return tonumber(rows[col] and rows[col][1]) or 0 end
    return { n = num(1), sum = num(2), min = num(3), max = num(4) }
end

local function sameSignature(a, b)
    return type(a) == "table" and type(b) == "table"
        and a.n == b.n and a.sum == b.sum and a.min == b.min and a.max == b.max
end

local function cachePath()
    local ok_ds, DataStorage = pcall(require, "datastorage")
    if not ok_ds or not DataStorage then return nil end
    return DataStorage:getSettingsDir() .. "/" .. CACHE_NAME
end

-- The state kept in the file: { tbl, tz, cutoff, sig, days, secs }, or nil when there is no
-- file, it cannot be read or it does not look the way it is written (nothing of it is trusted).
local function cacheLoad()
    local t = LuminaPerf.start()
    local ok, saved = pcall(function()
        local path = cachePath()
        if not path or lfs.attributes(path, "mode") ~= "file" then return nil end
        local store = require("luasettings"):open(path)
        if store:readSetting("version") ~= CACHE_VERSION then return nil end
        return store:readSetting("state")
    end)
    if not ok or type(saved) ~= "table" then return nil end
    local sig = saved.sig
    if type(saved.tbl) ~= "string" or type(saved.tz) ~= "string" or type(saved.cutoff) ~= "number"
        or type(sig) ~= "table" or type(saved.d) ~= "table" or type(saved.s) ~= "table"
        or #saved.d ~= #saved.s then
        return nil
    end
    for _i, key in ipairs({ "n", "sum", "min", "max" }) do
        if type(sig[key]) ~= "number" then return nil end
    end
    local state = {
        tbl = saved.tbl, tz = saved.tz, cutoff = saved.cutoff,
        sig = { n = sig.n, sum = sig.sum, min = sig.min, max = sig.max },
        days = {}, secs = {},
    }
    for i, d in ipairs(saved.d) do
        local s = saved.s[i]
        if type(d) ~= "string" or type(s) ~= "number" or state.secs[d] ~= nil then return nil end
        state.days[i] = d
        state.secs[d] = s
    end
    if #state.days ~= #saved.d then return nil end
    LuminaPerf.log("stats cache load", t, "days=%d", #state.days)
    return state
end

-- Writes the state. A failure only means that the next pass reads more.
local function cacheSave(state)
    local t = LuminaPerf.start()
    local ok = pcall(function()
        local path = cachePath()
        if not path then error("no settings directory") end
        local d, s = {}, {}
        for i, day in ipairs(state.days) do
            d[i] = day
            s[i] = state.secs[day]
        end
        local store = require("luasettings"):open(path)
        store:saveSetting("version", CACHE_VERSION)
        store:saveSetting("state", {
            tbl = state.tbl, tz = state.tz, cutoff = state.cutoff,
            sig = { n = state.sig.n, sum = state.sig.sum, min = state.sig.min, max = state.sig.max },
            d = d, s = s,
        })
        store:flush()
    end)
    LuminaPerf.log("stats cache save", t, "days=%d ok=%s", #state.days, tostring(ok))
end

-- The pass with the closed days taken from the file (see above). Returns { days, secs }.
local function cachedPass(conn, tbl)
    local t = LuminaPerf.start()
    local cutoff = dayStart(KEEP_OPEN_DAYS)
    local ok_tz, tz = pcall(os.date, "%z")   -- the offset from UTC, "-0300": the time zone the days were cut in
    if not ok_tz or type(tz) ~= "string" then tz = "?" end
    local mode = "hit"

    local state
    if rebuild_cache then
        mode = "rebuild"
    else
        state = kept or cacheLoad()
        if not state then
            mode = "no file"
        elseif state.tbl ~= tbl or state.tz ~= tz then
            state, mode = nil, "other table or time zone"
        elseif not sameSignature(signature(conn, tbl, state.cutoff), state.sig) then
            state, mode = nil, "rows changed"
        end
    end
    kept = state
    if not state then
        state = { tbl = tbl, tz = tz, cutoff = 0, sig = { n = 0, sum = 0, min = 0, max = 0 },
                  days = {}, secs = {} }
    end

    -- the days that have just closed go into the file (once a day at most)
    local advanced = false
    if cutoff > state.cutoff then
        addRows(state, groupRows(conn, tbl, state.cutoff, cutoff))
        local sig = signature(conn, tbl, cutoff)
        if not sig then error("no signature") end
        state.cutoff, state.sig, advanced = cutoff, sig, true
    end

    -- the answer is the closed days plus the open ones, which are not kept
    local res = { days = {}, secs = {} }
    for i, d in ipairs(state.days) do
        res.days[i] = d
        res.secs[d] = state.secs[d]
    end
    addRows(res, groupRows(conn, tbl, state.cutoff, nil))

    kept = state
    rebuild_cache = false
    if advanced then cacheSave(state) end
    LuminaPerf.log("stats pass cache (" .. mode .. ")", t, "closed=%d total=%d", #state.days, #res.days)
    return res
end

-- The one pass over the reading (see above):
--   days  = the days with reading, oldest first ("2026-12-07")
--   secs  = { [day] = seconds read that day }
-- nil when the database is unavailable.
local function pass()
    local res = timedQuery("pass", "pass", function(conn)
        local tbl = timeTable(conn)
        if tbl == "page_stat_data" then
            local ok, out = pcall(cachedPass, conn, tbl)
            if ok and out then return out end
            kept = nil   -- anything unexpected: the file is not trusted, the pass is the full one
        end
        return scanAll(conn, tbl)
    end)
    return res and res.value or nil
end

-- True when the statistics database is there (cheap: the file is looked at, nothing is read).
function LuminaStats.exists()
    return dbFingerprint() ~= nil
end

-- True when the database has some reading in it (this is the pass over the reading).
function LuminaStats.hasData()
    local p = pass()
    return p ~= nil and #p.days > 0
end

-- The books the library marks as finished (the status KOReader keeps), by their md5: { [md5] = file },
-- and the finished ones that were deleted since (see finished.lua). nil when the library cannot be read.
local function finishedMd5s()
    local ok, set = pcall(function()
        local Data = require("lumina.data.mybooks")
        local Library = require("lumina.data.library")
        local books = Data.getBooks()
        if not books then return nil end
        if Data.resolve then pcall(Data.resolve, books) end
        local out, known = {}, {}
        for _i, b in ipairs(books) do
            if b.md5 then known[b.md5] = true end
            if b.status == "finished" then
                local info = Library.getDocInfoCached(b.file)
                if info and info.md5 then out[info.md5] = b.file end
            end
        end
        local ok_f, gone = pcall(require("lumina.data.finished").merge, out, known)
        for md5, file in pairs(ok_f and gone or {}) do out[md5] = file end
        if #books == 0 and next(out) == nil then return nil end
        return out
    end)
    return ok and set or nil
end

-- Every finished book with a reading session in the statistics, the one finished last first:
-- { { md5, file, last } }. KOReader keeps no date of its own for the end of a book, so `last`, its last session, is
-- when it was finished; a book without any session is not here. nil when it cannot be told.
-- It goes over the whole library, so it is not for something that is drawn often.
function LuminaStats.finished()
    local set = finishedMd5s()
    if not set then return nil end
    local res = timedQuery("lastreads:" .. dayKey(os.time()), "lastreads", function(conn)
        local rows = conn:exec(string.format(
            "SELECT b.md5, MAX(p.start_time) FROM %s p JOIN book b ON b.id = p.id_book GROUP BY b.id;",
            timeTable(conn)))
        local last = {}
        local count = (rows and rows[2]) and #rows[2] or 0
        for i = 1, count do
            local md5 = rows[1] and rows[1][i]
            if type(md5) == "string" then last[md5] = tonumber(rows[2][i]) end
        end
        return last
    end)
    if not res then return nil end
    local list = {}
    for md5, file in pairs(set) do
        if res.value[md5] then list[#list + 1] = { md5 = md5, file = file, last = res.value[md5] } end
    end
    table.sort(list, function(a, b) return a.last > b.last end)
    return list
end

-- The ones of `list` (see LuminaStats.finished) finished in [from, to): how many, and the list of them.
function LuminaStats.finishedIn(list, from, to)
    if not list then return nil end
    local out = {}
    for _i, it in ipairs(list) do
        if it.last >= from and it.last < to then out[#out + 1] = it end
    end
    return #out, out
end

-- One range of the general screen:
--   seconds, days (with reading), prev_seconds (the range before; of a month or a year that is not over, only up to the
--     same day), prev_last (that day, at noon; nil when the whole range before is counted)
--   pages (distinct), books: these two come from a query of their own (the view, see above),
--     so when `wait` is not true and it has not run yet they are nil and `pending` is true:
--     the screen is drawn without them and asks again with `wait` true
--   buckets = the bars: { key, label, ts (noon of its first day, or the 15th), ts_end (noon of
--             its last day), seconds, current, day, day_end }: one per day (week), per five
--             days (month) or per month (year); the last one holds today. In the week each
--             bucket also has `pages`: the pages read that day (distinct), nil until the slow
--             query has run (the same moment as `pages` and `books` above)
--   from, to = the first second of the range and the first one after it
-- A year has no `pages` and no `books` here (Home asks for the year too, and does not show them): LuminaStats.yearTotals.
function LuminaStats.general(range, wait, offset)
    local r = RANGES[range]
    if not r then return nil end
    local p = pass()
    if not p then return nil end

    local now = os.date("*t")
    local back = (r.kind == "cal_year" or r.kind == "cal_month") and math.max(0, math.floor(offset or 0)) or 0
    local target_year = now.year - back
    local is_current_year = (back == 0)
    local is_current_month = (back == 0)

    local from, to
    if r.kind == "cal_year" then
        from = yearStart(back)
        to = is_current_year and (os.time() + 86400) or yearStart(back - 1)
    elseif r.kind == "cal_month" then
        from = monthStart(back)
        to = is_current_month and (os.time() + 86400) or monthStart(back - 1)
    else
        from = rangeFrom(r, 0)
        to = os.time() + 86400
    end

    local sub_key = (r.kind == "cal_month" and back > 0) and (":" .. back) or ""
    local ekey = "range:" .. range .. sub_key .. ":" .. dayKey(os.time())
    local function fetch(conn)
        local where = string.format("start_time >= %d AND start_time < %d", from, to)
        local books = tonumber(firstValue(conn,
            "SELECT COUNT(DISTINCT id_book) FROM " .. timeTable(conn) .. " WHERE " .. where .. ";", 1)) or 0
        local read = pagesSince(conn, from, to)
        local pages = tonumber(firstValue(conn, "SELECT COUNT(*) FROM (SELECT DISTINCT id_book, page"
            .. " FROM " .. read .. ");", 1)) or 0
        local out = { books = books, pages = pages }
        if r.kind == "day" then
            -- the pages of each day (a page counts once a day), for the average of the week and for
            -- the day that is tapped; if this query fails the week just has no pages per day
            pcall(function()
                local rows = conn:exec("SELECT d, COUNT(*) FROM (SELECT DISTINCT id_book, page,"
                    .. " date(start_time, 'unixepoch', 'localtime') AS d FROM " .. read
                    .. ") GROUP BY d;")
                local by_day = {}
                if rows and rows[1] then
                    for i, d in ipairs(rows[1]) do
                        by_day[tostring(d)] = tonumber(rows[2] and rows[2][i]) or 0
                    end
                end
                out.pages_by_day = by_day
            end)
        end
        return out
    end
    local extra, pending, fast_books
    if r.kind == "cal_year" then
        -- cal_year gets all its numbers directly from pass()
    elseif wait then
        extra = timedQuery(ekey, "range " .. range .. sub_key, fetch)
    else
        local res, hit = peek(ekey)
        if hit then
            extra = res
        else
            pending = true
            local bres = timedQuery("books:" .. range .. sub_key .. ":" .. dayKey(os.time()),
                "books " .. range .. sub_key, function(conn)
                    local where = string.format("start_time >= %d AND start_time < %d", from, to)
                    return tonumber(firstValue(conn,
                        "SELECT COUNT(DISTINCT id_book) FROM " .. timeTable(conn) .. " WHERE " .. where .. ";", 1)) or 0
                end)
            fast_books = bres and bres.value or nil
        end
    end
    if r.kind ~= "cal_year" and not pending and not extra then return nil end

    local function noon(d_back)
        return os.time{ year = now.year, month = now.month, day = now.day - d_back, hour = 12 }
    end
    local buckets, index = {}, {}
    local first_wday, month_ts, elapsed_days, target_m_year
    if r.kind == "cal_year" then
        for m = 1, 12 do
            local ts = os.time{ year = target_year, month = m, day = 15, hour = 12 }
            local key = os.date("%Y-%m", ts)
            local short_m = LuminaDates.format("%b", ts):gsub("%.$", ""):upper()
            buckets[m] = {
                key = key, label = short_m, ts = ts, ts_end = ts,
                current = (is_current_year and m == now.month),
                future = (is_current_year and m > now.month),
                day = 1, day_end = 1, seconds = 0, days = 0,
            }
            index[key] = m
        end
    elseif r.kind == "cal_month" then
        month_ts = os.time{ year = now.year, month = now.month - back, day = 15, hour = 12 }
        local mt = os.date("*t", month_ts)
        target_m_year = mt.year
        local days_in_month = os.date("*t", os.time{ year = mt.year, month = mt.month + 1, day = 0 }).day
        local first_t = os.date("*t", from)
        first_wday = LuminaDates.weekColumn(first_t.wday)   -- the column of the first day of the month
        elapsed_days = is_current_month and now.day or days_in_month
        for day = 1, days_in_month do
            local ts = os.time{ year = mt.year, month = mt.month, day = day, hour = 12 }
            local key = os.date("%Y-%m-%d", ts)
            buckets[day] = {
                key = key, label = tostring(day), ts = ts, ts_end = ts,
                current = (is_current_month and day == now.day),
                future = (is_current_month and day > now.day),
                day = day, day_end = day, seconds = 0,
            }
            index[key] = day
        end
    elseif r.kind == "day" then
        local group = r.group or 1
        local count = math.floor(r.n / group)
        for g = 1, count do
            local first_back = r.n - (g - 1) * group - 1   -- the oldest day of the bar, days ago
            local last_back = r.n - g * group              -- the newest one
            local ts, ts_end = noon(first_back), noon(last_back)
            buckets[g] = {
                key = os.date("%Y-%m-%d", ts), label = initial(LuminaDates.format("%a", ts_end)),
                ts = ts, ts_end = ts_end, current = (g == count), seconds = 0,
                day = tonumber(os.date("%d", ts)) or 1, day_end = tonumber(os.date("%d", ts_end)) or 1,
            }
            for back = last_back, first_back do index[os.date("%Y-%m-%d", noon(back))] = g end
        end
    else
        for i = r.n - 1, 0, -1 do
            local ts = os.time{ year = now.year, month = now.month - i, day = 15, hour = 12 }
            local key = os.date("%Y-%m", ts)
            buckets[#buckets + 1] = {
                key = key, label = initial(LuminaDates.format("%b", ts)), ts = ts, ts_end = ts, current = (i == 0),
                day = tonumber(os.date("%d", ts)) or 1, day_end = tonumber(os.date("%d", ts)) or 1, seconds = 0,
            }
            index[key] = #buckets
        end
    end

    local prev_start
    if r.kind == "cal_year" then
        prev_start = yearStart(back + 1)
    elseif r.kind == "cal_month" then
        prev_start = monthStart(back + 1)
    else
        prev_start = rangeFrom(r, 1)
    end
    local from_key, prev_key, to_key = dayKey(from), dayKey(prev_start), dayKey(to)
    local prev_to_key, prev_last_ts = from_key, nil
    if r.kind == "cal_month" and is_current_month then
        local prev_last = os.date("*t", os.time{ year = now.year, month = now.month, day = 0 }).day
        prev_to_key = dayKey(os.time{
            year = now.year, month = now.month - 1, day = math.min(now.day, prev_last) + 1,
            hour = 0, min = 0, sec = 0,
        })
        prev_last_ts = os.time{ year = now.year, month = now.month - 1, day = math.min(now.day, prev_last), hour = 12 }
    elseif r.kind == "cal_year" and is_current_year then
        local prev_m_last = os.date("*t", os.time{ year = target_year - 1, month = now.month + 1, day = 0 }).day
        prev_to_key = dayKey(os.time{
            year = target_year - 1, month = now.month, day = math.min(now.day, prev_m_last) + 1,
            hour = 0, min = 0, sec = 0,
        })
        prev_last_ts = os.time{ year = target_year - 1, month = now.month, day = math.min(now.day, prev_m_last), hour = 12 }
    end
    local seconds, prev_seconds, ndays = 0, 0, 0
    local best_day_secs, best_day_ts, best_streak, cur_run, prev_day_n = 0, nil, 0, 0, nil
    local by_day = (r.kind == "day" or r.kind == "cal_month")
    for _i, d in ipairs(p.days) do
        local s = p.secs[d] or 0
        if d >= from_key and d < to_key then
            ndays = ndays + 1
            seconds = seconds + s
            local y, m, dd = d:match("^(%d+)-(%d+)-(%d+)$")
            if y then
                local day_noon = os.time{ year = tonumber(y), month = tonumber(m), day = tonumber(dd), hour = 12 }
                if s > best_day_secs then
                    best_day_secs = s
                    best_day_ts = day_noon
                end
                local dn = math.floor(day_noon / 86400 + 0.5)
                if prev_day_n and dn == prev_day_n + 1 then cur_run = cur_run + 1 else cur_run = 1 end
                if cur_run > best_streak then best_streak = cur_run end
                prev_day_n = dn
            elseif s > best_day_secs then
                best_day_secs = s
            end
            local b = buckets[index[by_day and d or d:sub(1, 7)] or 0]
            if b then
                b.seconds = b.seconds + s
                if b.days ~= nil then b.days = b.days + 1 end
            end
        elseif d >= prev_key and d < prev_to_key then
            prev_seconds = prev_seconds + s
        end
    end
    local first_d = tostring(p.days[1] or "")
    local min_year = tonumber(first_d:match("^(%d+)")) or now.year
    local min_month_ym = first_d:sub(1, 7)
    local month_ym = month_ts and os.date("%Y-%m", month_ts) or nil
    local books_val = (extra and extra.value.books ~= nil) and extra.value.books or fast_books
    local day_pages = extra and extra.value.pages_by_day
    if day_pages then
        for _i, bk in ipairs(buckets) do bk.pages = day_pages[bk.key] or 0 end
    end
    local finished_n, finished_list
    if r.kind == "cal_year" then finished_n, finished_list = LuminaStats.finishedIn(LuminaStats.finished(), from, to) end
    return {
        from = from, to = to,
        seconds = seconds, prev_seconds = prev_seconds, prev_last = prev_last_ts, days = ndays, buckets = buckets,
        books = books_val, pages = extra and extra.value.pages or nil,
        pending = pending or nil, first_wday = first_wday, month_ts = month_ts, elapsed_days = elapsed_days,
        month_ym = month_ym, min_month_ym = min_month_ym, month_year = target_m_year,
        year = target_year, min_year = min_year, current_year = now.year,
        current_month = is_current_year and now.month or nil,
        best_day_secs = best_day_secs, best_day_ts = best_day_ts, best_streak = best_streak,
        finished = finished_n,
        finished_books = finished_list,
    }
end

-- The distinct pages and the books read in a calendar year (`back` years ago): { pages, books }, or nil.
function LuminaStats.yearTotals(back)
    back = math.max(0, math.floor(back or 0))
    local from = yearStart(back)
    local to = (back > 0) and yearStart(back - 1) or (os.time() + 86400)
    local res = timedQuery("year_totals:" .. back .. ":" .. dayKey(os.time()), "year totals " .. back, function(conn)
        local rows = conn:exec("SELECT COUNT(*), COUNT(DISTINCT id_book) FROM (SELECT DISTINCT id_book, page FROM "
            .. pagesSince(conn, from, to) .. ");")
        return { pages = tonumber(rows and rows[1] and rows[1][1]) or 0, books = tonumber(rows and rows[2] and rows[2][1]) or 0 }
    end)
    return res and res.value or nil
end

-- Seconds read on each day of the last `weeks` weeks (and the days of this week so far):
-- { by_day = { ["2026-12-07"] = seconds }, first = os.time() of the day it starts on, the first of a week }
function LuminaStats.heatmap(weeks)
    weeks = math.max(1, math.floor(weeks or 26))
    local p = pass()
    if not p then return nil end
    local now = os.date("*t")
    local since_start = LuminaDates.weekColumn(now.wday) - 1
    return { by_day = p.secs, first = dayStart(since_start + (weeks - 1) * 7) }
end

-- Days in a row with reading: { current, longest } (days), and the noon of the first and of the last day of the longest
-- one, `from` and `to` (nil with no reading). The streak that is running is not lost before today's first page.
function LuminaStats.streaks()
    local p = pass()
    if not p then return nil end
    local function dayNumber(d)
        local y, m, dd = tostring(d):match("^(%d+)-(%d+)-(%d+)$")
        if not y then return nil end
        return math.floor(os.time{ year = tonumber(y), month = tonumber(m), day = tonumber(dd), hour = 12 } / 86400 + 0.5)
    end
    local longest, run, prev, last_run = 0, 0, nil, 0
    local last_day, last_of_longest
    for _i, d in ipairs(p.days) do
        local n = dayNumber(d)
        if n then
            if prev and n == prev + 1 then run = run + 1 else run = 1 end
            if run > longest then longest, last_of_longest = run, d end
            prev, last_day, last_run = n, n, run
        end
    end
    local today = dayNumber(os.date("%Y-%m-%d"))
    local current = 0
    if last_day and today and (last_day == today or last_day == today - 1) then current = last_run end
    local from, to
    if last_of_longest then
        local y, m, d = last_of_longest:match("^(%d+)-(%d+)-(%d+)$")
        from = os.time{ year = tonumber(y), month = tonumber(m), day = tonumber(d) - longest + 1, hour = 12 }
        to = os.time{ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = 12 }
    end
    return { current = current, longest = longest, from = from, to = to }
end

-- The best of all the reading:
--   day     { ts, seconds }          the day with the most reading
--   month   { ts, seconds }          the month with the most reading (ts: the 15th)
--   streak  { days, from, to }       the most days in a row
--   books   { ts, n }                the month with the most books finished; nil with none (finished: LuminaStats.finished)
-- When two are the same the last one counts. nil with no reading.
function LuminaStats.records(finished)
    local p = pass()
    if not p or #p.days == 0 then return nil end
    local function noon(day)      -- "2026-12-07", or "2026-12" for the 15th
        local y, m, d = day:match("^(%d+)-(%d+)-?(%d*)$")
        return y and os.time{ year = tonumber(y), month = tonumber(m), day = tonumber(d) or 15, hour = 12 }
    end
    local function most(values)
        local key
        for k, v in pairs(values) do
            if v > 0 and (not key or v > values[key] or v == values[key] and k > key) then key = k end
        end
        return key, key and values[key]
    end
    local months, ends = {}, {}
    for _i, d in ipairs(p.days) do
        local ym = d:sub(1, 7)
        months[ym] = (months[ym] or 0) + (p.secs[d] or 0)
    end
    for _i, it in ipairs(finished or {}) do
        local ym = os.date("%Y-%m", it.last)
        ends[ym] = (ends[ym] or 0) + 1
    end
    local day, day_s = most(p.secs)
    local month, month_s = most(months)
    local with_books, n = most(ends)
    local run = LuminaStats.streaks()
    if not day then return nil end
    return {
        day = { ts = noon(day), seconds = day_s }, month = { ts = noon(month), seconds = month_s },
        streak = { days = run.longest, from = run.from, to = run.to },
        books = with_books and { ts = noon(with_books), n = n } or nil,
    }
end

-- The books read the most in a range (week, month, year or all): a list of
-- { title, md5, seconds }, longest first, at most `n` of them.
function LuminaStats.topBooks(range, n, offset)
    local r = RANGES[range]
    if not r and range ~= "all" then return nil end
    n = math.max(1, math.floor(n or 5))
    local back = (r and r.kind == "cal_month") and math.max(0, math.floor(offset or 0)) or 0
    local from = r and rangeFrom(r, back) or 0
    local to = (r and r.kind == "cal_month" and back > 0) and monthStart(back - 1) or (os.time() + 86400)
    local sub_key = (back > 0) and (":" .. back) or ""
    -- ten are asked for once, whatever `n` is, so a taller card does not ask again
    local res = timedQuery("top:" .. range .. sub_key .. ":" .. dayKey(os.time()), "top " .. range .. sub_key, function(conn)
        local rows = conn:exec(string.format(
            "SELECT b.title, b.md5, SUM(p.duration) AS s FROM %s p JOIN book b ON b.id = p.id_book"
            .. " WHERE p.start_time >= %d AND p.start_time < %d GROUP BY b.title ORDER BY s DESC LIMIT 10;",
            timeTable(conn), from, to))
        local out = {}
        if rows and rows[1] then
            for i, title in ipairs(rows[1]) do
                local secs = tonumber(rows[3] and rows[3][i]) or 0
                local md5 = rows[2] and rows[2][i]
                if secs > 0 then
                    out[#out + 1] = { title = tostring(title or ""), md5 = type(md5) == "string" and md5 or nil, seconds = secs }
                end
            end
        end
        return out
    end)
    if not res then return nil end
    local out = {}
    for i = 1, math.min(n, #res.value) do out[i] = res.value[i] end
    return out
end

-- Books read on each of the last 7 days, keyed by "YYYY-MM-DD":
-- { ["2026-12-07"] = { { title, md5, seconds }, ... } }, longest first, up to `n` per day.
function LuminaStats.weekBooksByDay(n)
    n = math.max(1, math.floor(n or 10))
    local from = dayStart(6)
    local res = timedQuery("week_days:" .. dayKey(os.time()), "week days", function(conn)
        local rows = conn:exec(string.format(
            "SELECT date(p.start_time, 'unixepoch', 'localtime') AS d, b.title, b.md5, SUM(p.duration) AS s"
            .. " FROM %s p JOIN book b ON b.id = p.id_book"
            .. " WHERE p.start_time >= %d GROUP BY d, b.title ORDER BY d ASC, s DESC;",
            timeTable(conn), from))
        local by_day = {}
        if rows and rows[1] then
            for i, d in ipairs(rows[1]) do
                local secs = tonumber(rows[4] and rows[4][i]) or 0
                if secs > 0 then
                    by_day[d] = by_day[d] or {}
                    if #by_day[d] < 10 then
                        local md5 = rows[3] and rows[3][i]
                        by_day[d][#by_day[d] + 1] = {
                            title = tostring(rows[2] and rows[2][i] or ""),
                            md5 = type(md5) == "string" and md5 or nil,
                            seconds = secs,
                        }
                    end
                end
            end
        end
        return by_day
    end)
    if not res then return nil end
    local out = {}
    for d, list in pairs(res.value) do
        out[d] = {}
        for i = 1, math.min(n, #list) do out[d][i] = list[i] end
    end
    return out
end

-- The pages read of each book in the last 7 days (distinct pages, as the pages of the week: a page
-- counts once a day for a day, once for the whole week), keyed by the title of the book:
--   { week = { [title] = n }, days = { ["2026-12-07"] = { [title] = n } } }
-- nil when the query fails (the card then shows no pages). It goes through pagesSince(), like the
-- pages of the week, and is kept like the other queries.
function LuminaStats.weekBookPages()
    local from = dayStart(6)
    local res = timedQuery("week_book_pages:" .. dayKey(os.time()), "week book pages", function(conn)
        local out = { week = {}, days = {} }
        local ok = pcall(function()
            local read = pagesSince(conn, from)
            local rows = conn:exec("SELECT b.title, COUNT(*) FROM (SELECT DISTINCT id_book, page FROM " .. read .. ") p"
                .. " JOIN book b ON b.id = p.id_book GROUP BY b.title;")
            if rows and rows[1] then
                for i, title in ipairs(rows[1]) do
                    out.week[tostring(title or "")] = tonumber(rows[2] and rows[2][i]) or 0
                end
            end
            local drows = conn:exec("SELECT p.d, b.title, COUNT(*) FROM (SELECT DISTINCT id_book, page,"
                .. " date(start_time, 'unixepoch', 'localtime') AS d FROM " .. read .. ") p"
                .. " JOIN book b ON b.id = p.id_book GROUP BY p.d, b.title;")
            if drows and drows[1] then
                for i, d in ipairs(drows[1]) do
                    local day = tostring(d)
                    out.days[day] = out.days[day] or {}
                    out.days[day][tostring(drows[2] and drows[2][i] or "")] = tonumber(drows[3] and drows[3][i]) or 0
                end
            end
        end)
        if not ok then return false end
        return out
    end)
    if not res or not res.value then return nil end
    return res.value
end

-- Books read in each month of the selected calendar year (`year_offset` years back), keyed by "YYYY-MM":
-- { ["2026-07"] = { { title, authors, md5, seconds }, ... } }, longest first, up to `n` per month.
function LuminaStats.yearBooksByMonth(n, year_offset)
    n = math.max(1, math.floor(n or 5))
    local back = math.max(0, math.floor(year_offset or 0))
    local from = yearStart(back)
    local to = (back > 0) and yearStart(back - 1) or (os.time() + 86400)
    local target_year = os.date("*t").year - back
    local res = timedQuery("year_months:" .. target_year, "year months " .. target_year, function(conn)
        local rows = conn:exec(string.format(
            "SELECT strftime('%%Y-%%m', p.start_time, 'unixepoch', 'localtime') AS ym,"
            .. " b.title, b.authors, SUM(p.duration) AS s, b.md5"
            .. " FROM %s p JOIN book b ON b.id = p.id_book"
            .. " WHERE p.start_time >= %d AND p.start_time < %d GROUP BY ym, b.title ORDER BY ym ASC, s DESC;",
            timeTable(conn), from, to))
        local by_month = {}
        if rows and rows[1] then
            for i, ym in ipairs(rows[1]) do
                local secs = tonumber(rows[4] and rows[4][i]) or 0
                if secs > 0 then
                    by_month[ym] = by_month[ym] or {}
                    if #by_month[ym] < 10 then
                        local authors = rows[3] and rows[3][i]
                        by_month[ym][#by_month[ym] + 1] = {
                            title = tostring(rows[2] and rows[2][i] or ""),
                            authors = (type(authors) == "string" and authors ~= "") and authors or nil,
                            md5 = type(rows[5] and rows[5][i]) == "string" and rows[5][i] or nil,
                            seconds = secs,
                        }
                    end
                end
            end
        end
        return by_month
    end)
    if not res then return nil end
    local out = {}
    for ym, list in pairs(res.value) do
        out[ym] = {}
        for i = 1, math.min(n, #list) do out[ym][i] = list[i] end
    end
    return out
end

-- The authors read the most, ever: a list of { name, seconds, books }, longest first, at most `n`.
-- A book with several authors (KOReader keeps them one per line) counts its whole time for each of
-- them. Books without authors ("N/A", empty) are left out. nil when the database is unavailable.
function LuminaStats.authors(n)
    n = math.max(1, math.floor(n or 3))
    local res = timedQuery("authors", "authors", function(conn)
        local rows = conn:exec(string.format(
            "SELECT b.authors, b.title, SUM(p.duration) AS s FROM %s p JOIN book b ON b.id = p.id_book"
            .. " GROUP BY b.title, b.authors;", timeTable(conn)))
        local by_key, list = {}, {}
        -- a NULL leaves a hole in its column, so the rows are counted by the sums (never NULL)
        local count = (rows and rows[3]) and #rows[3] or 0
        for i = 1, count do
            local secs = tonumber(rows[3][i]) or 0
            local authors = rows[1] and rows[1][i]
            if secs > 0 and type(authors) == "string" then
                for name in (authors .. "\n"):gmatch("(.-)\n") do
                    name = name:match("^%s*(.-)%s*$")
                    local key = Names.lower(name)
                    if name ~= "" and key ~= "n/a" and key ~= "unknown" then
                        local a = by_key[key]
                        if not a then
                            a = { name = name, seconds = 0, books = 0 }
                            by_key[key] = a
                            list[#list + 1] = a
                        end
                        a.seconds = a.seconds + secs
                        a.books = a.books + 1
                    end
                end
            end
        end
        table.sort(list, function(a, b)
            if a.seconds ~= b.seconds then return a.seconds > b.seconds end
            return a.name < b.name
        end)
        return list
    end)
    if not res then return nil end
    local out = {}
    for i = 1, math.min(n, #res.value) do out[i] = res.value[i] end
    return out
end

-- Everything together: { seconds, pages, days, books, first (os.time of the first reading, or nil) }.
function LuminaStats.lifetime()
    local p = pass()
    if not p then return nil end
    local res = timedQuery("lifetime", "lifetime", function(conn)
        local books = tonumber(firstValue(conn,
            "SELECT COUNT(DISTINCT id_book) FROM " .. timeTable(conn) .. ";", 1)) or 0
        -- each book keeps the pages it has been read in its own row; the view is the way
        -- for a database whose rows have no such total
        local pages
        pcall(function() pages = tonumber(firstValue(conn, "SELECT SUM(total_read_pages) FROM book;", 1)) end)
        if not pages or pages <= 0 then
            pages = tonumber(firstValue(conn,
                "SELECT COUNT(*) FROM (SELECT DISTINCT id_book, page FROM page_stat);", 1)) or 0
        end
        return { books = books, pages = pages }
    end)
    if not res then return nil end
    local seconds = 0
    for _i, d in ipairs(p.days) do seconds = seconds + (p.secs[d] or 0) end
    local first
    local y, m, d = tostring(p.days[1] or ""):match("^(%d+)-(%d+)-(%d+)$")
    if y then first = os.time{ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = 12 } end
    return { seconds = seconds, pages = res.value.pages, days = #p.days, books = res.value.books, first = first }
end

return LuminaStats
