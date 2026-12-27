-- lumina/data/current_book.lua — Lumina
-- What the screens that show one book say about it: how far it is and how long is left. Builds no
-- widgets. Used by the current book card of Home, the sleep screen and the end of book page.
--
--   CurrentBook.file()             the book open in the reader, else the one read last; nil when it is gone
--   CurrentBook.state(file, pct)   -> fraction or nil, finished, on hold (`pct`: what is known already)
--   CurrentBook.pages(file, pages) -> the page count the book shows (Metadata or stable pages, else its own)
--   CurrentBook.secondsLeft(file, pct, pages)   from how fast it has been read, or nil
--   CurrentBook.get(file)          -> { file, title, author, pct, done, onhold, seconds_left, series, series_index }

local lfs           = require("libs/libkoreader-lfs")
local LuminaLibrary = require("lumina.data.library")
local Review        = require("lumina.data.review")

local CurrentBook = {}

local function reader()
    local ReaderUI = package.loaded["apps/reader/readerui"]
    local rui = ReaderUI and ReaderUI.instance
    return rui and rui.document and rui or nil
end

local function docInfo(file)
    local ok, info = pcall(LuminaLibrary.getDocInfoCached, file)
    return ok and type(info) == "table" and info or {}
end

function CurrentBook.file()
    local rui = reader()
    local file = rui and rui.document.file or G_reader_settings:readSetting("lastfile")
    if type(file) == "string" and lfs.attributes(file, "mode") == "file" then return file end
    -- (deleted, or not known: the last one of the history that is still there, as Home shows)
    local ok, ReadHistory = pcall(require, "readhistory")
    for _i, item in ipairs(ok and ReadHistory and ReadHistory.hist or {}) do
        if lfs.attributes(item.file or "", "mode") == "file" then return item.file end
    end
end

-- (The same rule as library_shelf.lua, so every screen says the same.)
function CurrentBook.state(file, known)
    local info = docInfo(file)
    local pct = tonumber(info.percent) or tonumber(known)
    if info.status == "abandoned" then return pct, false, true end   -- On hold
    if Review.isRead(info, pct) then return 1, true end
    local rui = reader()
    if rui and rui.document.file == file then
        pcall(function()
            local mod = rui.rolling or rui.paging
            local live = mod and mod.getLastPercent and mod:getLastPercent()
            if tonumber(live) then pct = tonumber(live) end
        end)
        if Review.isRead(info, pct) then return 1, true end
    end
    if pct and pct > 0 then return pct, false end
    return nil, false
end

function CurrentBook.pages(file, known)
    local ok, shown = pcall(function() return require("lumina.data.stable_pages").shown(file) end)
    return ok and tonumber(shown) or tonumber(docInfo(file).pages) or tonumber(known)
end

function CurrentBook.secondsLeft(file, pct, pages)
    local info = docInfo(file)
    local md5 = info.md5
    if not md5 then return nil end
    -- KOReader's statistics time the pages of the layout: a count of stable pages (or the one of the
    -- Metadata), which is what `pages` can be, would give another time
    pages = tonumber(info.pages) or pages
    local ok, left = pcall(function()
        return require("lumina.data.stats").secondsLeft({ { md5 = md5, pages = pages, percent = pct } })
    end)
    return ok and left[md5] or nil
end

function CurrentBook.get(file)
    local ok, meta = pcall(function() return require("lumina.ui.library_shelf").bookMeta(file) end)
    meta = ok and type(meta) == "table" and meta or {}
    local info = docInfo(file)
    local pct, done, onhold = CurrentBook.state(file)
    local authors = type(meta.authors) == "table" and #meta.authors > 0 and table.concat(meta.authors, ", ")
    -- (the cover browser has not read it yet: what the book left in its sidecar)
    if not authors and type(info.authors) == "string" and info.authors ~= "" then
        authors = info.authors:gsub("%s*\n%s*", ", ")
    end
    return {
        file = file, title = (not meta.pending and meta.title) or info.title or file:match("([^/]+)%.[^%.]+$") or file,
        author = authors or nil, series = meta.series, series_index = meta.series_index,
        md5 = info.md5, pct = pct, done = done, onhold = onhold,
        seconds_left = not done and CurrentBook.secondsLeft(file, pct, CurrentBook.pages(file)) or nil,
    }
end

return CurrentBook
