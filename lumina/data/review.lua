-- lumina/data/review.lua — Lumina
-- What the Edit screen of the book details page reads and writes about one
-- book: its star rating, its review, its reading status and whether it is in
-- Favorites. No UI.
--
-- Rating, review and status live where KOReader's own Book status screen
-- keeps them, in the book's sidecar under "summary" (summary.rating 1 to 5,
-- summary.note, summary.status), so both sides always agree. Favorites is
-- KOReader's Favorites collection.
--
--   Review.get(file)               -> { rating = 0..5, note = string|nil,
--                                       status = "unread"|"reading"|"onhold"|"finished",
--                                       favorite = bool }
--   Review.setRating(file, n)      n = 1..5, or nil / 0 to clear it
--   Review.setNote(file, text)     "" or nil clears it
--   Review.setStatus(file, id)     "reading", "onhold" or "finished"
--   Review.setFavorite(file, on)
--   Review.resume(file)            a book on hold that was opened is being read again
--   Review.isRead(info, pct)       whether a book counts as read, from what its sidecar says (see getDocInfo in
--                                  library.lua); pct: how far it is, when that is known better. Every screen asks this
--   Review.moved(ui)               the reader is saving the book (Lumina:onSaveSettings)
-- Each setter returns true when it saved.

local Review = {}

local STATUS_TO_KOREADER = { reading = "reading", onhold = "abandoned", finished = "complete" }

-- KOReader writes "reading" by itself on every book it opens, so at the last page that word says nothing, and the book
-- counts as read. When it is the reader who says it, this goes with it in "summary", until the book goes back from its end.
local MARKED = "lumina_reading"

function Review.isRead(info, pct)
    if info.status == "complete" then return true end
    if info.status == "abandoned" or info.marked_reading then return false end
    return (tonumber(pct) or tonumber(info.percent) or 0) >= 1
end

local function nonEmpty(s)
    if type(s) ~= "string" then return nil end
    s = s:match("^%s*(.-)%s*$")
    return s ~= "" and s or nil
end

-- The settings of a book that is open in the reader right now (it is parked
-- under Lumina while Lumina is on screen). The reader keeps them in memory
-- and writes them back when it closes, so a second copy written from here
-- would be overwritten.
local function liveSettings(file)
    local ReaderUI = package.loaded["apps/reader/readerui"]
    local ui = ReaderUI and ReaderUI.instance
    if ui and ui.document and ui.document.file == file and ui.doc_settings then
        return ui.doc_settings, ui
    end
    return nil
end

-- How far the book is (0 to 1): where the reader is now, else what was saved.
local function position(ds, ui)
    local at
    pcall(function() at = (ui.rolling or ui.paging):getLastPercent() end)
    return tonumber(at) or tonumber(ds:readSetting("percent_finished"))
end

-- Runs fn(summary, position) on the book's summary table and saves it. Returns true
-- when it was saved.
local function updateSummary(file, fn)
    -- A book that was never opened has no sidecar yet: the library scan
    -- (library.lua) must look again once this one is made, or the book
    -- would still read as unread there.
    local had_sidecar = true
    pcall(function()
        had_sidecar = require("lumina.data.library").sidecarStamp(file) ~= nil
    end)
    local ds, ui = liveSettings(file)
    if not ds then
        local ok, DocSettings = pcall(require, "docsettings")
        if not (ok and DocSettings) then return false end
        local ok_open, opened = pcall(function() return DocSettings:open(file) end)
        if not (ok_open and opened) then return false end
        ds = opened
    end
    local ok = pcall(function()
        local summary = ds:readSetting("summary")
        if type(summary) ~= "table" then summary = {} end
        fn(summary, position(ds, ui))
        summary.modified = os.date("%Y-%m-%d", os.time())
        ds:saveSetting("summary", summary)
        ds:flush()
    end)
    if ok then pcall(function() require("lumina.data.library").forgetBook(file) end) end
    if ok and not had_sidecar then
        pcall(function() require("lumina.data.library").invalidate() end)
    end
    return ok
end

-- Only reads: DocSettings:close() is not called, since it writes the sidecar (and makes one for a
-- book that was never opened, which KOReader then shows as being read).
local function readSummary(file)
    local ds, ui = liveSettings(file)
    if not ds then
        local ok, DocSettings = pcall(require, "docsettings")
        if not (ok and DocSettings) then return {} end
        local ok_open, opened = pcall(function() return DocSettings:open(file) end)
        if not (ok_open and opened) then return {} end
        ds = opened
    end
    local summary = ds:readSetting("summary")
    return type(summary) == "table" and summary or {}, position(ds, ui)
end

-- ── Favorites ──────────────────────────────────────────────────────────────

local function collections()
    local ok, RC = pcall(require, "readcollection")
    if not (ok and RC) then return nil end
    if not RC.coll and RC._read then pcall(RC._read, RC) end
    if type(RC.coll) ~= "table" then return nil end
    return RC
end

-- The key KOReader stores Favorites under.
local function favoritesKey(RC)
    local ok, Chips = pcall(require, "lumina.data.chips")
    local key = ok and Chips and Chips.collectionKey(RC, "favorites")
    return key or RC.default_collection_name or "favorites"
end

function Review.isFavorite(file)
    local RC = collections()
    if not RC then return false end
    local name = favoritesKey(RC)
    if RC.isFileInCollection then
        local ok, inside = pcall(RC.isFileInCollection, RC, file, name)
        if ok then return inside and true or false end
    end
    local coll = RC.coll[name]
    return type(coll) == "table" and coll[file] ~= nil
end

-- For a whole page of books: a function that says it of each one, with the collection looked up only once.
function Review.favorites()
    local RC = collections()
    local name = RC and favoritesKey(RC)
    local coll = name and RC.coll[name]
    if type(coll) ~= "table" or next(coll) == nil then return function() return false end end
    return function(file)
        if coll[file] ~= nil then return true end
        if not RC.isFileInCollection then return false end
        local ok, inside = pcall(RC.isFileInCollection, RC, file, name)
        return ok and inside and true or false
    end
end

function Review.setFavorite(file, on)
    local RC = collections()
    if not RC then return false end
    local name = favoritesKey(RC)
    local method = on and RC.addItem or RC.removeItem
    if not method then return false end
    local ok = pcall(method, RC, file, name)
    -- KOReader's addItem only changes the list in memory (removeItem saves by itself)
    if ok and on and RC.write then ok = pcall(RC.write, RC, { [name] = true }) end
    return ok and (Review.isFavorite(file) == (on and true or false))
end

-- ── Rating, review, status ─────────────────────────────────────────────────

-- The status Lumina shows for a book, as My Books works it out: a book with
-- progress and no status of its own counts as reading.
local function statusId(file, summary, pct)
    if Review.isRead({ status = summary.status, marked_reading = summary[MARKED] }, pct) then return "finished" end
    if summary.status == "abandoned" then return "onhold" end
    if summary.status == "reading" then return "reading" end
    local ok, MyBooks = pcall(require, "lumina.data.mybooks")
    if ok and MyBooks and MyBooks.statusOf then
        local ok_s, status = pcall(MyBooks.statusOf, file)
        if ok_s and status then return status end
    end
    return "unread"
end

function Review.get(file)
    local summary, pct = readSummary(file)
    local rating = tonumber(summary.rating) or 0
    return {
        rating = math.max(0, math.min(5, math.floor(rating))),
        note = nonEmpty(summary.note),
        status = statusId(file, summary, pct),
        favorite = Review.isFavorite(file),
    }
end

function Review.setRating(file, n)
    n = tonumber(n)
    if n and (n < 1 or n > 5) then n = nil end
    return updateSummary(file, function(summary)
        summary.rating = n and math.floor(n) or nil
    end)
end

function Review.setNote(file, text)
    return updateSummary(file, function(summary)
        summary.note = nonEmpty(text)
    end)
end

function Review.setStatus(file, id)
    local status = STATUS_TO_KOREADER[id]
    if not status then return false end
    local saved = updateSummary(file, function(summary, pct)
        summary.status = status
        summary[MARKED] = id == "reading" and (pct or 0) >= 1 or nil
    end)
    if saved then
        -- The file browser keeps its own copy of the status (its icons).
        pcall(function()
            require("ui/widget/booklist").setBookInfoCacheProperty(file, "status", status)
        end)
    end
    return saved
end

-- The book is open in the reader: if it was on hold, it is "reading" again. Any other status stays.
-- (Only for a book the reader has registered as open: before that, what is written here would be
-- overwritten by the reader's own copy when the book closes.)
function Review.resume(file)
    local ds = file and liveSettings(file)
    local summary = ds and ds:readSetting("summary")
    if type(summary) ~= "table" or summary.status ~= "abandoned" then return false end
    return Review.setStatus(file, "reading")
end

-- A book marked as being read at its last page went back: the next time it gets to the end, it is read.
function Review.moved(ui)
    local summary = ui.doc_settings:readSetting("summary")
    if type(summary) == "table" and summary[MARKED] and (position(ui.doc_settings, ui) or 1) < 1 then summary[MARKED] = nil end
end

return Review
