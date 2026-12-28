-- lumina/data/covers.lua — Lumina
-- Book covers from the cover browser's cache (BookInfoManager), kept in
-- memory once decoded, plus background extraction for books that have no
-- cover yet. Builds no widgets.
--
-- Memory cache: one entry per book, holding the cover scaled down to the
-- largest size any Lumina screen has asked for. A smaller slot draws the same
-- bitmap and lets ImageWidget shrink it, so a book costs one decode per
-- session, not one per screen or page. Bounded by bytes, oldest use evicted.
-- Dropped entries are not freed by hand: a widget on screen may still draw
-- them, and Blitbuffer frees its memory itself once nothing refers to it.
--
-- The cover browser keeps its covers as big as those of a shelf. For a slot that is much larger (isSmall), sharpen reads the
-- picture from the book itself; it is saved like the others, so that is done once for each book.
--
-- Disk cache (cover_disk.lua): every scaled cover is also saved, so after a
-- restart a cover is a file read instead of a decompress and scale.

local Blitbuffer      = require("ffi/blitbuffer")
local Device          = require("device")
local Event           = require("ui/event")
local UIManager       = require("ui/uimanager")
local logger          = require("logger")
local lfs             = require("libs/libkoreader-lfs")
local LuminaBookInfo  = require("lumina.data.bookinfo")
local LuminaCoverDisk = require("lumina.data.cover_disk")

local Screen = Device.screen

local LuminaCovers = {}

-- The budget follows the device and whether a book is open (data/memory.lua
-- sets it with LuminaCovers.setBudget); this is the most it ever is.
local byte_budget = 12 * 1024 * 1024

local cache = {}       -- [file] = { bb, bytes, used, full } or false (no cover)
local cache_bytes = 0
local use_counter = 0
local last_fingerprint = nil
local last_check = 0
local from_book = {}   -- [file] = true: its own picture was read, or could not be, in this session (see LuminaCovers.sharpen)
local versions = {}    -- [file] = how many times its cover may have changed (see LuminaCovers.version)

local function bim()
    local ok, BIM = pcall(require, "bookinfomanager")
    if ok and BIM then return BIM end
    return nil
end

local function bbBytes(bb)
    local ok, n = pcall(function() return tonumber(bb.stride) * bb:getHeight() end)
    if ok and n then return n end
    return bb:getWidth() * bb:getHeight()
end

-- When the cover browser's database changes (new covers extracted), books
-- remembered as "no cover" are tried again. Checked at most once a second.
local function checkFingerprint()
    local now = os.time()
    if now == last_check then return end
    last_check = now
    local fp = LuminaBookInfo.fingerprint()
    if fp ~= last_fingerprint then
        last_fingerprint = fp
        for file, entry in pairs(cache) do
            if entry == false then
                cache[file] = nil
                versions[file] = (versions[file] or 0) + 1
            end
        end
    end
end

local function evict()
    while cache_bytes > byte_budget do
        local oldest_file, oldest_used = nil, math.huge
        for file, entry in pairs(cache) do
            if entry and entry.used < oldest_used then
                oldest_file, oldest_used = file, entry.used
            end
        end
        if not oldest_file then return end
        cache_bytes = cache_bytes - cache[oldest_file].bytes
        cache[oldest_file] = nil
    end
end

-- Sets how many bytes of covers are kept in memory. Lowering it lets go of the
-- oldest covers at once (a screen that still draws one keeps it alive until it
-- is gone itself). A book's covers are read again from disk when needed.
function LuminaCovers.setBudget(bytes)
    bytes = tonumber(bytes)
    if not bytes or bytes < 0 then return end
    byte_budget = math.floor(bytes)
    evict()
end

function LuminaCovers.budget()
    return byte_budget
end

local function store(file, bb, full)
    local old = cache[file]
    if old then cache_bytes = cache_bytes - old.bytes end
    use_counter = use_counter + 1
    local entry = { bb = bb, bytes = bbBytes(bb), used = use_counter, full = full }
    cache[file] = entry
    cache_bytes = cache_bytes + entry.bytes
    evict()
end

-- Largest scale (<= 1 means shrink) that fits a cw x ch cover inside w x h.
local function fitScale(cw, ch, w, h)
    return math.min(w / cw, h / ch)
end

-- A number that changes when the cover of the book may be another one (it was edited, or it was read at
-- last), for what is drawn from the covers and kept (see ui/pictures.lua).
function LuminaCovers.version(file)
    checkFingerprint()
    return versions[file] or 0
end

-- Cover bitmap for `file`, at least as large as its fit inside w x h (or the
-- original when the original is smaller), or nil when there is no cover.
-- The bitmap belongs to this cache: draw it with image_disposable = false.
function LuminaCovers.get(file, w, h)
    if not file then return nil end
    checkFingerprint()
    local entry = cache[file]
    if entry == false then return nil end
    if entry then
        local bb = entry.bb
        if entry.full or fitScale(bb:getWidth(), bb:getHeight(), w, h) <= 1.001 then
            use_counter = use_counter + 1
            entry.used = use_counter
            return bb
        end
    end

    -- Saved by an earlier session, already scaled: a plain file read.
    local mtime = lfs.attributes(file, "modification") or 0
    local saved, saved_full = LuminaCoverDisk.load(file, mtime)
    if saved and (saved_full or fitScale(saved:getWidth(), saved:getHeight(), w, h) <= 1.001) then
        store(file, saved, saved_full)
        return saved
    end

    local BIM = bim()
    if not BIM then return nil end
    local ok, bi = pcall(function() return BIM:getBookInfo(file, true) end)
    if not (ok and bi and bi.cover_bb and bi.has_cover and bi.cover_fetched) then
        cache[file] = false
        return nil
    end
    local src = bi.cover_bb
    local sw, sh = src:getWidth(), src:getHeight()
    local scale = fitScale(sw, sh, w, h)
    -- (one that sharpen made is better than this one, also where it is still small)
    local better = entry and entry.bb or saved
    if better and better:getWidth() > sw then
        store(file, better, false)
        return better
    end
    if scale >= 1 then
        store(file, src, true)
        LuminaCoverDisk.save(file, mtime, src, true)
        return src
    end
    local ok_scale, bb = pcall(function()
        return src:scale(math.max(1, math.floor(sw * scale)), math.max(1, math.floor(sh * scale)))
    end)
    if not ok_scale or not bb then bb = src end
    store(file, bb, bb == src)
    LuminaCoverDisk.save(file, mtime, bb, bb == src)
    return bb
end

-- Is the cover of `file` stretched so much in w x h that it looks blurred, and may the book have a better one?
local BLURRED = 1.2
function LuminaCovers.isSmall(file, w, h)
    if from_book[file] then return false end
    local bb = LuminaCovers.get(file, w, h)
    return bb ~= nil and fitScale(bb:getWidth(), bb:getHeight(), w, h) > BLURRED
end

-- Reads the picture of the book itself for a slot of w x h. The book is opened for it, so this takes a moment. Returns true
-- when `get` has a better cover now.
function LuminaCovers.sharpen(file, w, h)
    from_book[file] = true
    local ok, bb, whole = pcall(function()
        local RU = package.loaded["apps/reader/readerui"]
        local open = RU and RU.instance and RU.instance.document or nil
        local bb = require("apps/filemanager/filemanagerbookinfo"):getCoverImage(open, file)
        if not bb then return nil end
        local bw, bh = bb:getWidth(), bb:getHeight()
        local scale = math.max(w / bw, h / bh)
        if scale < 1 then
            bb = require("ui/renderimage"):scaleBlitBuffer(bb, math.ceil(bw * scale), math.ceil(bh * scale), true)
        end
        if not Device:hasColorScreen() and bb:getType() ~= Blitbuffer.TYPE_BB8 then
            local grey = Blitbuffer.new(bb:getWidth(), bb:getHeight(), Blitbuffer.TYPE_BB8)
            grey:blitFrom(bb, 0, 0, 0, 0, bb:getWidth(), bb:getHeight())
            bb:free()
            bb = grey
        end
        return bb, scale >= 1
    end)
    if not (ok and bb) then return false end
    local had = cache[file]
    if had and had.bb:getWidth() >= bb:getWidth() then return false end
    store(file, bb, whole)
    LuminaCoverDisk.save(file, lfs.attributes(file, "modification") or 0, bb, whole)
    return true
end

-- Size of the cover fitted inside w x h keeping its shape, or nil, nil when
-- there is no cover.
function LuminaCovers.fittedSize(file, w, h)
    local bb = LuminaCovers.get(file, w, h)
    if not bb then return nil, nil end
    local cw, ch = bb:getWidth(), bb:getHeight()
    local scale = fitScale(cw, ch, w, h)
    return math.max(1, math.floor(cw * scale)), math.max(1, math.floor(ch * scale))
end

-- Cover size asked for when extracting: the largest Lumina slot (a Home top
-- row cover, a quarter of the screen width at 2:3). Smaller slots shrink it.
local function coverSpecs()
    local w = math.floor(math.min(Screen:getWidth(), Screen:getHeight()) / 4)
    return { max_cover_w = w, max_cover_h = math.floor(w * 1.5) }
end

-- Files to extract: not read by the cover browser yet, or read without a
-- cover attempt. A book whose cover was tried and failed is not retried.
local function needsExtraction(row)
    return not row or not row.cover_fetched
end

-- True while the cover browser runs a background job (ours or anyone's).
local function busy(BIM)
    if not BIM.isExtractingInBackground then return false end
    local ok, b = pcall(function() return BIM:isExtractingInBackground() end)
    return ok and b
end

local requested = {}   -- [file] = times it was asked for this session
local MAX_ASKS = 3
local watch = nil      -- { fn = scheduled poll, until_time }

local function stopWatch()
    if watch then
        UIManager:unschedule(watch.fn)
        watch = nil
    end
end

-- Polls every 2 seconds until the cover browser's background job ends, then
-- broadcasts LuminaCoversUpdated once, so every open Lumina screen redraws
-- with the new covers (whichever screen asked for them). `after` (optional) runs last.
local function startWatch(BIM, budget_s, after)
    stopWatch()
    local w = { until_time = os.time() + budget_s }
    w.fn = function()
        if busy(BIM) and os.time() < w.until_time then
            UIManager:scheduleIn(2, w.fn)
            return
        end
        watch = nil
        last_check = 0  -- re-read the fingerprint now, so new covers load
        UIManager:broadcastEvent(Event:new("LuminaCoversUpdated"))
        if after then after() end
    end
    watch = w
    UIManager:scheduleIn(2, w.fn)
end

-- Asks the cover browser to extract, in the background, the covers of any
-- of `files` that have none yet (the books on the screen right now). Open
-- Lumina screens get LuminaCoversUpdated when it is done. Does nothing while a
-- background job is already running, so it never interrupts one. KOReader's own file
-- list does interrupt ours (when KOReader starts, for one), so what is still missing
-- when the job ends is asked for again: each file MAX_ASKS times per session at most.
function LuminaCovers.ensure(files)
    local BIM = bim()
    if not BIM or not BIM.extractInBackground or busy(BIM) then return end
    local map = LuminaBookInfo.getMap()
    local specs = coverSpecs()
    local list = {}
    for _i, file in ipairs(files) do
        if file and (requested[file] or 0) < MAX_ASKS and needsExtraction(map[file]) then
            requested[file] = (requested[file] or 0) + 1
            list[#list + 1] = { filepath = file, cover_specs = specs }
        end
    end
    if #list == 0 then return end
    local ok, err = pcall(function() BIM:extractInBackground(list) end)
    if not ok then
        logger.warn("Lumina: cover extraction failed to start:", tostring(err))
        return
    end
    startWatch(BIM, 120, function() LuminaCovers.ensure(files) end)
end

-- Forgets everything Lumina keeps of one book's cover: the bitmap in memory,
-- the one saved on disk, and the note that it was already asked for.
function LuminaCovers.forget(file)
    local entry = cache[file]
    if type(entry) == "table" and entry.bytes then cache_bytes = cache_bytes - entry.bytes end
    cache[file] = nil
    versions[file] = (versions[file] or 0) + 1
    requested[file], from_book[file] = nil, nil
    LuminaCoverDisk.remove(file)
end

-- Refresh metadata: the cover browser's row for the book is deleted and the
-- book is read again in the background (title, authors, series, pages,
-- cover). A custom cover and corrected metadata are not touched: they live in
-- the book's sidecar. Returns true when the new read was started; false when
-- the cover browser was busy (the book is read the next time a screen asks).
function LuminaCovers.refreshBook(file)
    LuminaCovers.forget(file)
    local BIM = bim()
    if BIM and BIM.deleteBookInfo then pcall(function() BIM:deleteBookInfo(file) end) end
    LuminaBookInfo.forget()
    if not BIM or not BIM.extractInBackground or busy(BIM) then return false end
    requested[file] = 1
    local ok = pcall(function()
        BIM:extractInBackground({ { filepath = file, cover_specs = coverSpecs() } })
    end)
    if not ok then return false end
    startWatch(BIM, 120)
    return true
end

-- Queues every book in `files` that has no cover yet for background
-- extraction (Settings > Covers > Load missing covers). Returns the number queued,
-- 0 when all have covers, or nil when the cover browser is busy or missing.
function LuminaCovers.prepareAll(files)
    local BIM = bim()
    if not BIM or not BIM.extractInBackground or busy(BIM) then return nil end
    local map = LuminaBookInfo.getMap()
    local specs = coverSpecs()
    local list = {}
    for _i, file in ipairs(files) do
        if needsExtraction(map[file]) then
            requested[file] = 1
            list[#list + 1] = { filepath = file, cover_specs = specs }
        end
    end
    if #list == 0 then return 0 end
    local ok = pcall(function() BIM:extractInBackground(list) end)
    if not ok then return nil end
    -- A large library can take a long time; watch for up to an hour.
    startWatch(BIM, 3600)
    return #list
end

-- Reads the covers of `jobs` ({ { file, w, h }, ... }, in the order they are wanted) into the memory
-- cache in small batches, the way the cover browser's own preload works: a batch is at most
-- `max_per_batch` covers (4) or `budget` seconds of work (0.03), whichever comes first, and the next
-- one starts a moment later, so a tap is handled between batches instead of waiting for all the
-- covers. The FIRST batch runs now, so call this after the screen has been painted.
--   opts.should_stop()      true when the work is not wanted any more (checked before each batch)
--   opts.on_loaded(file)    after each cover, done or not (a book without a cover counts)
--   opts.on_done()          once, after the last one (not after a stop)
-- Returns { cancel = fn }.
local WARM_PER_BATCH = 4
local WARM_BUDGET_S = 0.03
local WARM_TICK_S = 0.02

function LuminaCovers.warm(jobs, opts)
    opts = opts or {}
    local max_per_batch = opts.max_per_batch or WARM_PER_BATCH
    local budget = opts.budget or WARM_BUDGET_S
    local handle = { cancelled = false }
    local index = 1

    local function step()
        if handle.cancelled then return end
        if opts.should_stop and opts.should_stop() then
            handle.cancelled = true
            return
        end
        local started = os.clock()
        local in_batch = 0
        while index <= #jobs do
            local job = jobs[index]
            index = index + 1
            pcall(LuminaCovers.get, job.file, job.w, job.h)
            if opts.on_loaded then pcall(opts.on_loaded, job.file) end
            in_batch = in_batch + 1
            if in_batch >= max_per_batch or os.clock() - started >= budget then break end
        end
        if index <= #jobs then
            UIManager:scheduleIn(WARM_TICK_S, step)
        elseif opts.on_done then
            pcall(opts.on_done)
        end
    end

    handle.cancel = function() handle.cancelled = true end
    if #jobs == 0 then
        if opts.on_done then pcall(opts.on_done) end
        return handle
    end
    step()
    return handle
end

return LuminaCovers
