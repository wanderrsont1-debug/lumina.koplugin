-- lumina/data/book_facts.lua — Lumina
-- All that is known about one book, for its window (ui/book_page.lua and ui/book_edit.lua). The book is not opened for
-- it. Builds no widgets.
--
--   BookFacts.props(file)      -> props, info: KOReader's book info with the corrections, and what its sidecar says
--   BookFacts.of(file)         -> { title, authors, series, index, language, words, synopsis, pages, page_kind, page,
--                                 percent, left, stats, notes, collections, name, dir, format, size, added }
--                                 index: "2"; words: the genres; page_kind: "metadata" or "stable" when the pages are
--                                 those; page: the one it is on; left: seconds; stats: see LuminaStats.bookStats, nil
--                                 when it was never read; notes, collections: how many
--   BookFacts.estimate(file)   -> { seconds, days, minutes, ends }: how long a book that was not begun takes: the days
--                                 at the pace of the last month, the minutes of each one and when it would end. nil
--                                 when it cannot be told; without `days` when only the time can
--   BookFacts.plain(text)      a synopsis without its HTML
--   BookFacts.words(text)      "a, b; c" in a list
--   BookFacts.number(n)        2, "2.0" -> "2"

local lfs             = require("libs/libkoreader-lfs")
local LuminaLibrary   = require("lumina.data.library")
local Names           = require("lumina.data.names")

local BookFacts = {}

local MONTH = 28

local function nonEmpty(s)
    if type(s) ~= "string" then return nil end
    s = s:match("^%s*(.-)%s*$")
    return s ~= "" and s or nil
end

function BookFacts.number(n)
    local v = tonumber(n)
    if v then return ("%g"):format(v) end
    return nonEmpty(n)
end

function BookFacts.words(text)
    local out, seen = {}, {}
    for part in (nonEmpty(text) or ""):gmatch("[^\n,;]+") do
        local word = nonEmpty((part:gsub("%s+", " ")))
        local key = word and Names.lower(word)
        if word and not seen[key] then
            seen[key] = true
            out[#out + 1] = word
        end
    end
    return out
end

function BookFacts.plain(text)
    text = nonEmpty(text)
    if not text then return nil end
    local ok, util = pcall(require, "util")
    if ok and util.htmlToPlainTextIfHtml then
        local ok_out, out = pcall(util.htmlToPlainTextIfHtml, text)
        if ok_out and out then return nonEmpty((out:gsub("\n[ \t]+", "\n"):match("^%s*(.-)%s*$"))) end      -- (KOReader indents each paragraph)
    end
    return nonEmpty((text:gsub("<[^>]+>", "")))
end

function BookFacts.props(file)
    local props = {}
    -- The file browser has it; with a book parked under Lumina the reader does
    -- (and the file browser is not built just for this).
    local FileManager = package.loaded["apps/filemanager/filemanager"]
    local ReaderUI = package.loaded["apps/reader/readerui"]
    local bookinfo = (FileManager and FileManager.instance and FileManager.instance.bookinfo)
        or (ReaderUI and ReaderUI.instance and ReaderUI.instance.bookinfo)
    if bookinfo and bookinfo.getDocProps then
        local ok, p = pcall(bookinfo.getDocProps, bookinfo, file, nil, true)
        if ok and type(p) == "table" then props = p end
        local ok_x, extended = pcall(function() return bookinfo.extendProps(props, file) end)
        if ok_x and type(extended) == "table" then props = extended end
    end
    -- The sidecar has what is missing.
    local info = LuminaLibrary.getDocInfoCached(file) or {}
    props.title = nonEmpty(props.title) or nonEmpty(props.display_title) or info.title
    props.authors = nonEmpty(props.authors) or info.authors
    props.series = nonEmpty(props.series) or info.series
    props.series_index = props.series_index or info.series_index
    props.pages = props.pages or info.pages
    -- A series emptied on purpose (it is saved as "") stays empty: the book's own
    -- must not come back through the lines above.
    local custom = require("lumina.data.metadata").custom(file)
    if custom and custom.series == "" then props.series, props.series_index = nil, nil end
    return props, info
end

-- The page count the book shows and what it is (see StablePages.shown). While the stable total is not known yet (the book
-- was never opened with stable pages on) it is the ordinary count, so there is always a number.
local function shownPages(file, props)
    local ok, n, kind = pcall(function() return require("lumina.data.stable_pages").shown(file) end)
    if ok and tonumber(n) then return tonumber(n), kind end
    return tonumber(props.pages), nil
end

local function countCollections(file)
    local n = 0
    pcall(function()
        local RC = require("readcollection")
        if not RC.coll and RC._read then RC:_read() end
        for name, files in pairs(RC.coll or {}) do
            -- (Favorites is the heart: it does not count as one of the collections)
            if name ~= (RC.default_collection_name or "favorites") and files[file] ~= nil then n = n + 1 end
        end
    end)
    return n
end

function BookFacts.of(file)
    local props, info = BookFacts.props(file)
    local name = file:match("([^/]+)$") or file
    local out = {
        title = props.title or name, authors = props.authors and props.authors:gsub("%s*\n%s*", ", ") or nil,
        series = props.series, index = props.series and BookFacts.number(props.series_index),
        language = nonEmpty(props.language), words = BookFacts.words(props.keywords), synopsis = BookFacts.plain(props.description),
        percent = math.max(0, math.min(1, tonumber(info.percent) or 0)), md5 = info.md5,
        name = name, dir = file:match("^(.*)/[^/]+$"), format = (name:match("%.([^%./]+)$") or ""):upper(),
        size = lfs.attributes(file, "size"), added = lfs.attributes(file, "modification"),
        collections = countCollections(file),
    }
    out.pages, out.page_kind = shownPages(file, props)
    if out.pages and out.percent > 0 then out.page = math.max(1, math.floor(out.percent * out.pages + 0.5)) end
    if info.md5 then
        pcall(function()
            local LuminaStats = require("lumina.data.stats")
            local stats = LuminaStats.bookStats(info.md5)
            if stats and (stats.seconds or 0) > 0 then out.stats = stats end
            -- (the statistics time the pages of the layout, not the stable ones)
            out.left = LuminaStats.secondsLeft({ { md5 = info.md5, pages = info.pages or out.pages, percent = info.percent } })[info.md5]
        end)
    end
    pcall(function() out.notes = #require("lumina.data.annotations").load(file) end)
    return out
end

function BookFacts.estimate(file, now)
    local MyBooks = require("lumina.data.mybooks")
    local ReadingTime = require("lumina.data.reading_time")
    local entry = {
        file = file, ext = file:match("%.([^%./]+)$"), size = lfs.attributes(file, "size"), mtime = lfs.attributes(file, "modification"),
    }
    local ok = pcall(ReadingTime.fill, { entry }, function() return MyBooks.resolve(MyBooks.getBooks()) end, 1)
    if not ok or not entry.seconds then return nil end
    local out = { seconds = entry.seconds, pages = entry.length, about = entry.length_approx }
    local days = ReadingTime.days(entry.seconds)
    if days then
        out.days, out.minutes = days, math.max(1, math.floor(require("lumina.data.stats").secondsSince(MONTH) / MONTH / 60 + 0.5))
        local t = os.date("*t", now or os.time())
        out.ends = os.time{ year = t.year, month = t.month, day = t.day + days - 1, hour = 12 }
    end
    return out
end

return BookFacts
