-- lumina/data/booklen.lua — Lumina
-- How long a book is, in pages, for the "Shortest" and "Longest" orders of the Library.
-- KOReader only counts the pages of an EPUB when it is opened, and that count changes with
-- the font size, so books are compared by their text instead:
--
--   1. the page count written in Metadata, if there is one
--   2. EPUB: the size of its text (from the list of files in the zip, nothing is unpacked);
--      TXT, Markdown and HTML: the size of the file. About: `approx` is true
--   3. PDF, comics and the rest: the pages KOReader knows
--
--   BookLen.fill(entries)      sets e.length (pages, or nil) and e.length_approx on list entries
--   BookLen.unknown(entries)   how many of them have to be measured (for a "Working…" message)
--   BookLen.guess(file)        the pages a book has by its text, if it was measured already: nothing is read
--   BookLen.measureLater(files, go_on, done)
--                              measures the ones that were not, a few at a time while nothing else happens and go_on()
--                              is true; done() only when there is something new to guess

local lfs = require("libs/libkoreader-lfs")

local BookLen = {}

-- Bytes of HTML per printed page: some 1700 characters, plus the tags and accents.
local BYTES_PER_PAGE = 2200
local PLAIN = { txt = true, md = true, markdown = true, html = true, htm = true, xhtml = true }

local store, sizes          -- { [file] = { size, mtime, pages (0: could not be read) } }

local function load()
    if sizes then return sizes end
    sizes = {}
    pcall(function()
        local dir = require("datastorage"):getDataDir() .. "/cache"
        if lfs.attributes(dir, "mode") ~= "directory" then lfs.mkdir(dir) end
        store = require("luasettings"):open(dir .. "/lumina_book_lengths.lua")
        local saved = store:readSetting("sizes")
        if type(saved) == "table" then sizes = saved end
    end)
    return sizes
end

local function save()
    pcall(function()
        for file in pairs(sizes) do
            if lfs.attributes(file, "mode") ~= "file" then sizes[file] = nil end
        end
        store:saveSetting("sizes", sizes)
        store:flush()
    end)
end

local function toPages(bytes) return math.max(1, math.floor(bytes / BYTES_PER_PAGE + 0.5)) end

local function isEpub(e) return e.file:lower():match("%.epub$") ~= nil end

local function measured(e)
    local m = load()[e.file]
    return m and m[1] == (e.size or 0) and m[2] == (e.mtime or 0) and m or nil
end

local function epubPages(file)
    local bytes = 0
    local ok = pcall(function()
        local reader = require("ffi/archiver").Reader:new()
        if not reader:open(file) then return end
        for entry in reader:iterate() do
            local name = (entry.path or ""):lower()
            if name:match("%.x?html?$") and not name:match("nav%.x?html$") and not name:match("toc%.x?html$") then
                bytes = bytes + (tonumber(entry.size) or 0)
            end
        end
        reader:close()
    end)
    return ok and bytes > 0 and toPages(bytes) or 0
end

function BookLen.unknown(entries)
    local n = 0
    for _i, e in ipairs(entries) do
        if e.file and isEpub(e) and not measured(e) then n = n + 1 end
    end
    return n
end

function BookLen.fill(entries)
    local StablePages = require("lumina.data.stable_pages")
    local Library = require("lumina.data.library")
    local map = require("lumina.data.bookinfo").getMap()
    local changed = false
    for _i, e in ipairs(entries) do
        if e.file then
            local pages, approx
            local stamp = Library.sidecarStamp(e.file)
            if stamp ~= nil then pages = StablePages.pagesOf(e.file) end
            if not pages and isEpub(e) then
                local m = measured(e)
                if not m then
                    m = { e.size or 0, e.mtime or 0, epubPages(e.file) }
                    load()[e.file], changed = m, true
                end
                if m[3] > 0 then pages, approx = m[3], true end
            elseif not pages and PLAIN[(e.ext or ""):lower()] and e.size then
                pages, approx = toPages(e.size), true
            end
            if not pages then
                local info = stamp ~= nil and Library.getDocInfoCached(e.file) or nil
                pages = info and info.pages or tonumber(map[e.file] and map[e.file].pages)
            end
            e.length, e.length_approx = pages, approx
        end
    end
    if changed then save() end
end

-- ── A few at a time ──
local SLICE_MS, REST, SOON = 60, 0.15, 1.5     -- how long it works, how long it rests (s) and when it starts (s)
local looked = {}                              -- the files looked at since KOReader started
local measuring

function BookLen.guess(file)
    local m = load()[file]
    return m and m[3] > 0 and m[3] or nil
end

-- Is the measure kept of that book still good? A file that is not a book of text counts as measured.
local function needsMeasure(file)
    local ext = (file:match("%.([^%./]+)$") or ""):lower()
    if ext ~= "epub" and not PLAIN[ext] then return false end
    local size, mtime = lfs.attributes(file, "size"), lfs.attributes(file, "modification")
    local m = load()[file]
    if not size or (m and m[1] == size and m[2] == mtime) then return false end
    return true, size, mtime or 0, PLAIN[ext]
end

function BookLen.measureLater(files, go_on, done)
    if measuring then return end
    local queue = {}
    for _i, file in ipairs(files) do
        if not looked[file] then queue[#queue + 1] = file end
    end
    if #queue == 0 then return end
    measuring = true
    local UIManager, time = require("ui/uimanager"), require("ui/time")
    local at, found = 1, {}
    -- (what was measured is used only at the end: the books must not change places while pages are being turned)
    local function finish()
        measuring = false
        if next(found) == nil then return end
        for file, m in pairs(found) do load()[file] = m end
        save()
        done()
    end
    local function slice()
        if not go_on() then return finish() end
        local start = time.now()
        while at <= #queue and time.to_ms(time.now() - start) < SLICE_MS do
            local file = queue[at]
            local needed, size, mtime, plain = needsMeasure(file)
            if needed then found[file] = { size, mtime, plain and toPages(size) or epubPages(file) } end
            looked[file] = true
            at = at + 1
        end
        if at > #queue then return finish() end
        UIManager:scheduleIn(REST, slice)
    end
    UIManager:scheduleIn(SOON, slice)
end

return BookLen
