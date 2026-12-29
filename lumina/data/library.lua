-- lumina/data/library.lua — Lumina
-- Library scanning and sidecar reads. Builds no widgets.
--
-- Sidecar reads are remembered twice: in memory (docinfo_memo, for this session) and on disk
-- (lumina_docinfo_cache.lua in KOReader's settings folder, see "Sidecar reads kept on disk"), so
-- after a restart the library is not parsed book by book again: a book is read from its sidecar
-- only when the sidecar (or its custom metadata) changed.

local lfs             = require("libs/libkoreader-lfs")
local LuminaBookInfo  = require("lumina.data.bookinfo")
local LuminaPerf      = require("lumina.data.perf")

local LuminaLibrary = {}

local BOOK_EXTENSIONS = {
    epub = true, pdf = true, mobi = true, azw = true, azw3 = true,
    fb2 = true, cbz = true, cbr = true, djvu = true, txt = true,
    rtf = true, htm = true, html = true,
    -- Other formats KOReader opens: Markdown, Word, XHTML, CHM, Palm books,
    -- XPS and the like. They count as books of the library like the rest.
    md = true, doc = true, docx = true, xhtml = true, chm = true,
    pdb = true, prc = true, xps = true, oxps = true, kepub = true,
}

local SCAN_MAX_DEPTH = 5
local SCAN_MAX_FILES = 3000
-- The scan is redone only when a folder it walked has changed (a book or a
-- sidecar folder added, removed or renamed). This timer is a backstop for
-- storage that does not update folder times.
local SCAN_SAFETY_TTL = 10 * 60  -- seconds

-- {
--   time  = os.time() of the walk,
--   books = { { file, mtime, size }, ... } newest first,
--   dirs  = { [dir] = mtime } of every folder walked,
--   sdr   = { [dir] = { ["Name.sdr"] = true } } sidecar folders seen per folder,
--   sdr_by_name = true when sidecars can be found from `sdr` alone,
-- }
local library_cache = nil

math.randomseed(os.time())

-- A .zip is not a book by its name: it is one only when KOReader has a reader
-- for it (a zip of images, read like a CBZ, or a "Name.fb2.zip"). So for .zip
-- files the library asks KOReader, the same way its own file browser decides,
-- instead of listing every compressed file. The registry loads on first use.
local document_registry, registry_tried
local function koreaderOpens(path)
    if not registry_tried then
        registry_tried = true
        local ok, reg = pcall(require, "document/documentregistry")
        if ok then document_registry = reg end
    end
    if not document_registry then return false end
    local ok, has = pcall(function() return document_registry:hasProvider(path) end)
    return ok and has == true
end

local function isBookFile(name, path)
    local ext = name:match("%.([^%./]+)$")
    if ext == nil then return false end
    ext = ext:lower()
    if BOOK_EXTENSIONS[ext] then return true end
    if ext == "zip" and path then return koreaderOpens(path) end
    return false
end

-- True when every sidecar must sit next to its book ("Name.sdr" in the
-- book's folder), so the folder listings the walk already made are enough
-- to tell which books have one. Not true when KOReader keeps sidecars in its
-- own docsettings or hash folders; then each book is checked on its own.
local function sidecarsByName()
    local where = G_reader_settings and G_reader_settings:readSetting("document_metadata_folder") or "doc"
    if where ~= "doc" then return false end
    local ok, DataStorage = pcall(require, "datastorage")
    if not ok or not DataStorage then return false end
    for _i, method in ipairs({ "getDocSettingsDir", "getDocSettingsHashDir" }) do
        if DataStorage[method] then
            local ok_dir, dir = pcall(DataStorage[method], DataStorage)
            if ok_dir and dir and lfs.attributes(dir, "mode") == "directory" then return false end
        end
    end
    return true
end

local function dirsChanged(dirs)
    for dir, mtime in pairs(dirs) do
        if lfs.attributes(dir, "modification") ~= mtime then return true end
    end
    return false
end

local revision = 0   -- see LuminaLibrary.revision

-- KOReader's home folder, where the books are looked for; nil when it was never chosen.
-- (saved with a "/" at its end, it would give "books//Author/...", which is in none of the folders)
local function homeDir()
    local home = G_reader_settings and G_reader_settings:readSetting("home_dir")
    if type(home) ~= "string" or home == "" then return nil end
    return #home > 1 and home:gsub("(.)/+$", "%1") or home
end

-- The same when it is there, else nil: what a screen with no books says depends on it.
function LuminaLibrary.homeDir()
    local home = homeDir()
    return home and lfs.attributes(home, "mode") == "directory" and home or nil
end

-- Walks the KOReader home directory (bounded by depth and file count) and
-- returns books sorted by modification time, newest first:
-- { { file, mtime, size }, ... }. Cached until a walked folder changes, or another one is the home.
function LuminaLibrary.scan()
    local now, home = os.time(), homeDir()
    if library_cache and library_cache.home == home and now - library_cache.time < SCAN_SAFETY_TTL
        and not dirsChanged(library_cache.dirs) then
        return library_cache.books
    end

    local t = LuminaPerf.start()
    local books, dirs, sdr, dir_count = {}, {}, {}, 0
    if home and lfs.attributes(home, "mode") == "directory" then
        local function walk(dir, depth)
            if depth > SCAN_MAX_DEPTH or #books >= SCAN_MAX_FILES then return end
            dirs[dir] = lfs.attributes(dir, "modification")
            dir_count = dir_count + 1
            local ok, iter, state = pcall(lfs.dir, dir)
            if not ok then return end
            local sdr_here = {}
            sdr[dir] = sdr_here
            for name in iter, state do
                if name:sub(1, 1) ~= "." and #books < SCAN_MAX_FILES then
                    local path = dir .. "/" .. name
                    -- One stat per entry: mode, time and size together.
                    local attr = lfs.attributes(path)
                    if attr and attr.mode == "directory" then
                        if name:sub(-4) == ".sdr" then
                            sdr_here[name] = true  -- a sidecar, not a folder of books
                        else
                            walk(path, depth + 1)
                        end
                    elseif attr and attr.mode == "file" and isBookFile(name, path) then
                        books[#books + 1] = {
                            file = path,
                            mtime = attr.modification or 0,
                            size = attr.size,
                        }
                    end
                end
            end
        end
        walk(home, 0)
    end

    table.sort(books, function(a, b) return a.mtime > b.mtime end)
    library_cache = { time = now, home = home, books = books, dirs = dirs, sdr = sdr, sdr_by_name = sidecarsByName() }
    LuminaPerf.log("library scan", t, "books=%d dirs=%d", #books, dir_count)
    return books
end

-- How many books there are, for the status bar, which is drawn every minute: as many as the last scan found, so that the
-- folders are walked here only when nothing is known of them yet. nil when no folder of books was chosen.
function LuminaLibrary.count()
    local home = homeDir()
    if not home then return nil end
    if not library_cache or library_cache.home ~= home then LuminaLibrary.scan() end
    return #library_cache.books
end

-- Forgets the cached scan, so the next scan() reads the disk again (after a
-- book was deleted, for example).
function LuminaLibrary.invalidate()
    library_cache = nil
    revision = revision + 1
end

-- A number that changes when the books or what is known of them may have changed: something here
-- was forgotten, or a folder of the library is not as it was in the last scan. Cheap: it never scans.
function LuminaLibrary.revision()
    if library_cache and (library_cache.home ~= homeDir() or dirsChanged(library_cache.dirs)) then LuminaLibrary.invalidate() end
    return revision
end

-- A stamp that changes whenever the book's sidecar changes: the sidecar
-- file's modification time, or 0 for a sidecar folder without a metadata
-- file. nil when the book has no sidecar (it was never opened).
function LuminaLibrary.sidecarStamp(file)
    local dir, base = file:match("^(.*)/([^/]+)$")
    local stem = base and (base:match("^(.*)%.[^%.]+$") or base)
    local cache = library_cache
    if dir and cache and cache.sdr_by_name and cache.sdr[dir] then
        if not cache.sdr[dir][stem .. ".sdr"] then return nil end
        local ext = base:match("%.([^%.]+)$") or ""
        local sdr_dir = dir .. "/" .. stem .. ".sdr/metadata."
        return lfs.attributes(sdr_dir .. ext .. ".lua", "modification")
            or lfs.attributes(sdr_dir .. ext:lower() .. ".lua", "modification")
            or 0
    end

    -- Sidecars may live elsewhere: ask KOReader, one book at a time.
    local ok_ds, DocSettings = pcall(require, "docsettings")
    if not ok_ds or not DocSettings then return 0 end
    if DocSettings.findSidecarFile then
        local ok, path = pcall(function() return DocSettings:findSidecarFile(file) end)
        if ok then
            if not path then return nil end
            return lfs.attributes(path, "modification") or 0
        end
    end
    if DocSettings.hasSidecarFile then
        local ok, has = pcall(function() return DocSettings:hasSidecarFile(file) end)
        if ok and not has then return nil end
    end
    -- Unknown change time: a new stamp every call, so it is always re-read.
    return "t" .. os.time()
end

-- Title, authors and series from the cover browser's metadata (one batched
-- read for the whole library, see bookinfo.lua), or nil when it has nothing
-- for the book.
function LuminaLibrary.getCachedProps(file)
    return LuminaBookInfo.get(file)
end

local function nonEmpty(s)
    if type(s) == "string" and s ~= "" then return s end
    return nil
end

-- A book's title: the sidecar's title (`info` from getDocInfo, if already
-- read), then the cover browser's cache, then the file name.
function LuminaLibrary.getTitle(file, info)
    local props = LuminaLibrary.getCachedProps(file) or {}
    return nonEmpty(info and info.title) or nonEmpty(props.title)
        or file:match("([^/]+)%.[^%.]+$") or file
end

-- Reads progress, status, title, authors, series, page count and md5 from the
-- book's sidecar file.
function LuminaLibrary.getDocInfo(file)
    local ok_ds, DocSettings = pcall(require, "docsettings")
    if not ok_ds or not DocSettings then return nil end
    local ok_open, ds = pcall(function() return DocSettings:open(file) end)
    if not ok_open or not ds then return nil end
    local percent = ds:readSetting("percent_finished")
    local summary = ds:readSetting("summary")
    local props = ds:readSetting("doc_props")
    local pages = ds:readSetting("doc_pages")
    local md5 = ds:readSetting("partial_md5_checksum")
    local chapter_left = require("lumina.data.migrate").read(ds, "chapter_left")   -- see chapter_left.lua
    -- (never ds:close() after only reading: in KOReader that writes the sidecar again)
    -- Corrections made in KOReader's Book information are kept apart from
    -- the book, in custom_metadata.lua; they win over the book's own.
    pcall(function()
        local custom_file = DocSettings:findCustomMetadataFile(file)
        if not custom_file then return end
        local custom = DocSettings.openSettingsFile(custom_file):readSetting("custom_props")
        if type(custom) ~= "table" then return end
        props = type(props) == "table" and props or {}
        local merged = {}
        for k, v in pairs(props) do merged[k] = v end
        for k, v in pairs(custom) do merged[k] = v end
        props = merged
    end)
    return {
        percent = percent,
        status = type(summary) == "table" and summary.status or nil,
        rating = type(summary) == "table" and tonumber(summary.rating) or nil,
        marked_reading = type(summary) == "table" and summary.lumina_reading or nil,   -- (see Review.isRead)
        modified = type(summary) == "table" and type(summary.modified) == "string" and summary.modified or nil,   -- the day it got its status
        title = type(props) == "table" and props.title or nil,
        authors = type(props) == "table" and props.authors or nil,
        series = type(props) == "table" and props.series or nil,
        series_index = type(props) == "table" and props.series_index or nil,
        pages = type(pages) == "number" and pages or nil,
        md5 = type(md5) == "string" and md5 or nil,
        chapter_left = type(chapter_left) == "table" and chapter_left or nil,
    }
end

-- getDocInfo, remembered until the book's sidecar changes (its stamp, see
-- sidecarStamp). nil for a book with no sidecar, without reading anything.
-- Home and My Books both read through this, so a sidecar is parsed once.
local docinfo_memo = {}  -- [file] = { stamp, info }

-- Forgets every remembered sidecar read and the library scan, after
-- KOReader changed a book's metadata (see widgets.lua).
function LuminaLibrary.forgetDocInfo()
    docinfo_memo = {}
    LuminaLibrary.invalidate()
end

-- Forgets EVERYTHING Lumina remembers about the books: the library scan, the
-- sidecar reads, the languages, the genres, My Books' entries and KOReader's
-- book info. One place for it: the Refresh library buttons (Library, Home)
-- and the "KOReader changed a book's metadata" event (widgets.lua) all call it,
-- so a cache added later only has to be added here. The next read starts from
-- the disk again.
local forgetDisk   -- set below, after the disk cache is defined
local FORGET_ON_REFRESH = {
    "lumina.data.booklang", "lumina.data.genres",
    "lumina.data.mybooks", "lumina.data.bookinfo", "lumina.data.synopsis",
}
function LuminaLibrary.forgetAll()
    LuminaLibrary.forgetDocInfo()   -- also drops the library scan
    if forgetDisk then pcall(forgetDisk) end   -- and the sidecar reads kept on disk
    for _i, name in ipairs(FORGET_ON_REFRESH) do
        local ok, mod = pcall(require, name)   -- required late: they require this file
        if ok and type(mod) == "table" and mod.forget then pcall(mod.forget) end
    end
end

-- ── Sidecar reads kept on disk ─────────────────────────────────────────────
-- Parsing a book's sidecar (DocSettings:open) is what makes a cold start slow: Library, Home and the
-- Books card of the statistics read one for every book that was ever opened. The result of each read
-- is kept in a file with the stamps it was valid for, and used again while they are the same:
--   stamp  the sidecar's stamp (see sidecarStamp), only a number is kept (a "t..." stamp means that the
--          change time is unknown, so it is never trusted)
--   custom the change time of the book's custom_metadata.lua (0 when it has none), because the
--          corrections made in KOReader's Book information are merged into the read
-- The file is written a few seconds after the last new read (not on every one) and never read back
-- by anything else. An entry whose book no longer exists is dropped the first time it is written.
local DISK_NAME = "lumina_docinfo_cache.lua"
local DISK_VERSION = 4       -- goes up when getDocInfo reads other things, so old files are ignored
local DISK_SAVE_DELAY = 10   -- seconds after the last new read

local disk_store             -- the LuaSettings of the file, once opened
local disk_entries           -- { [file] = { stamp, custom, info } }; nil until loaded
local disk_dirty = false
local disk_pruned = false
local disk_hits, disk_misses = 0, 0

local function diskEntries()
    if disk_entries then return disk_entries end
    local t = LuminaPerf.start()
    disk_entries = {}
    local ok, entries = pcall(function()
        local DataStorage = require("datastorage")
        local LuaSettings = require("luasettings")
        disk_store = LuaSettings:open(DataStorage:getSettingsDir() .. "/" .. DISK_NAME)
        if disk_store:readSetting("version") ~= DISK_VERSION then return nil end
        local saved = disk_store:readSetting("entries")
        return type(saved) == "table" and saved or nil
    end)
    if ok and entries then disk_entries = entries end
    local n = 0
    for _file in pairs(disk_entries) do n = n + 1 end
    LuminaPerf.log("docinfo cache load", t, "entries=%d", n)
    return disk_entries
end

-- Change time of the book's custom_metadata.lua (Book information corrections), 0 when it has none.
local function customStamp(file)
    local ok_ds, DocSettings = pcall(require, "docsettings")
    if not ok_ds or not DocSettings or not DocSettings.findCustomMetadataFile then return 0 end
    local ok, path = pcall(function() return DocSettings:findCustomMetadataFile(file) end)
    if not ok or not path then return 0 end
    return lfs.attributes(path, "modification") or 0
end

local function diskSave()
    if not disk_dirty or not disk_entries then return end
    disk_dirty = false
    local t = LuminaPerf.start()
    local kept = 0
    pcall(function()
        if not disk_pruned then
            disk_pruned = true
            for file in pairs(disk_entries) do
                if lfs.attributes(file, "mode") ~= "file" then disk_entries[file] = nil end
            end
        end
        for _file in pairs(disk_entries) do kept = kept + 1 end
        if not disk_store then
            local DataStorage = require("datastorage")
            disk_store = require("luasettings"):open(DataStorage:getSettingsDir() .. "/" .. DISK_NAME)
        end
        disk_store:saveSetting("version", DISK_VERSION)
        disk_store:saveSetting("entries", disk_entries)
        disk_store:flush()
    end)
    LuminaPerf.log("docinfo cache save", t, "entries=%d hits=%d misses=%d", kept, disk_hits, disk_misses)
end

-- Writes the file a few seconds from now; every new read pushes it back (one write for a whole
-- parse of the library, not one per book).
local function diskQueueSave()
    local ok_ui, UIManager = pcall(require, "ui/uimanager")
    if not ok_ui or not UIManager then return end
    UIManager:unschedule(diskSave)
    UIManager:scheduleIn(DISK_SAVE_DELAY, diskSave)
end

-- The remembered read of a book for these stamps, or nil.
local function diskGet(file, stamp)
    if type(stamp) ~= "number" then return nil end
    local e = diskEntries()[file]
    if type(e) ~= "table" or e.stamp ~= stamp or type(e.info) ~= "table" then
        disk_misses = disk_misses + 1
        return nil
    end
    if e.custom ~= customStamp(file) then
        disk_misses = disk_misses + 1
        return nil
    end
    disk_hits = disk_hits + 1
    return e.info
end

local function diskPut(file, stamp, info)
    if type(stamp) ~= "number" or type(info) ~= "table" then return end
    diskEntries()[file] = { stamp = stamp, custom = customStamp(file), info = info }
    disk_dirty = true
    diskQueueSave()
end

-- Forgets the reads kept on disk (and the file): the next read of every book parses its sidecar.
forgetDisk = function()
    diskEntries()
    disk_entries = {}
    disk_pruned = true
    disk_dirty = true
    diskQueueSave()
end

-- Forgets what was read of one book: Lumina has just changed its sidecar. (The stamp is in
-- whole seconds, so it does not tell two changes in the same second apart.)
function LuminaLibrary.forgetBook(file)
    docinfo_memo[file] = nil
    revision = revision + 1
    if disk_entries and disk_entries[file] then
        disk_entries[file] = nil
        disk_dirty = true
        diskQueueSave()
    end
    require("lumina.data.mybooks").forget(file)
    require("lumina.data.synopsis").forget(file)
end

function LuminaLibrary.getDocInfoCached(file)
    local stamp = LuminaLibrary.sidecarStamp(file)
    if stamp == nil then
        docinfo_memo[file] = nil
        return nil
    end
    local m = docinfo_memo[file]
    if m and m.stamp == stamp then return m.info end
    -- not in memory: the read kept on disk if the sidecar has not changed since, else parse it
    local info = diskGet(file, stamp)
    if info == nil then
        info = LuminaLibrary.getDocInfo(file)
        diskPut(file, stamp, info)
    end
    docinfo_memo[file] = { stamp = stamp, info = info }
    return info
end

return LuminaLibrary
