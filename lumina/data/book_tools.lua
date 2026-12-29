-- lumina/data/book_tools.lua — Lumina
-- Puts a book back to the start: one that was opened by mistake, or that is to be read again.
-- No UI (the question and the messages are in ui/file_actions.lua).
--
--   BookTools.kept(file)     what a person wrote about the book: { notes = how many highlights, notes and bookmarks,
--                            opinion = has it a rating or a review?, settings = has it stable pages of its own? }, or nil
--   BookTools.resetProgress(file)   only how far it is and its status: the annotations, the rating, the review and
--                            the settings of the book stay. -> true, or false and why
--   BookTools.canReset()     true when this KOReader can reset only the
--                            reading data (see below)
--   BookTools.reset(file)    all of it. -> true, or false and why
--
-- After either, the book is not in the history (nor in Recent) any more. The time that was read is in
-- KOReader's statistics, which Lumina never writes: it stays there.
--
-- `reset` is KOReader's own "Reset" of the file dialog, without its
-- dialog. It erases the book's reading data: progress, bookmarks, highlights,
-- notes, status, rating, review and the settings of the book (the sidecar's
-- metadata.<ext>.lua). It keeps the book file, a custom cover and the
-- corrected metadata (custom_metadata.lua), which have their own "Restore" in
-- Edit. A KOReader whose DocSettings:purge cannot be told what to
-- erase is left to its own dialog (see FileActions.resetDocument).

local logger = require("logger")

local BookTools = {}

local function docSettings()
    local ok, DocSettings = pcall(require, "docsettings")
    if ok and DocSettings then return DocSettings end
    return nil
end

function BookTools.canReset()
    local DocSettings = docSettings()
    if not (DocSettings and type(DocSettings.purge) == "function") then return false end
    -- purge(self, sidecar_to_keep, data_to_purge): older versions take no
    -- second argument and would erase the custom cover and metadata too
    local ok, info = pcall(debug.getinfo, DocSettings.purge, "u")
    return ok and info ~= nil and (info.isvararg or (info.nparams or 0) >= 3)
end

-- Every place that remembers how the book was looks again.
local function forget(file)
    pcall(function() require("readhistory"):removeItemByPath(file) end)
    pcall(function() require("ui/widget/booklist").resetBookInfoCache(file) end)
    pcall(function() require("lumina.data.library").forgetDocInfo() end)
end

function BookTools.kept(file)
    local DocSettings = docSettings()
    if not DocSettings then return nil end
    -- (only read, so never close(): it would write the file)
    local ok, out = pcall(function()
        local ds = DocSettings:open(file)
        local summary, notes = ds:readSetting("summary"), 0
        if type(summary) ~= "table" then summary = {} end
        local list = ds:readSetting("annotations")
        if type(list) == "table" then
            notes = #list
        else      -- (books that were read before 2024.07)
            local marks = ds:readSetting("bookmarks")
            notes = type(marks) == "table" and #marks or 0
        end
        return {
            notes = notes, settings = ds:readSetting("lumina_stable") ~= nil,
            opinion = (tonumber(summary.rating) or 0) > 0 or type(summary.note) == "string" and summary.note:find("%S") ~= nil,
        }
    end)
    return ok and (out.notes > 0 or out.opinion or out.settings) and out or nil
end

-- Where the book is, and what is worked out from it.
local POSITION = { "percent_finished", "last_xpointer", "last_page", "pagemap_last_page_label", "lumina_chapter_left", "kikome_chapter_left" }

function BookTools.resetProgress(file)
    local DocSettings = docSettings()
    if not DocSettings then return false, "no docsettings" end
    local ok, err = pcall(function()
        local ds = DocSettings:open(file)
        for _i, key in ipairs(POSITION) do ds:delSetting(key) end
        local summary = ds:readSetting("summary")
        if type(summary) == "table" then
            summary.status, summary.modified, summary.lumina_reading = nil, nil, nil
            ds:saveSetting("summary", summary)
        end
        ds:flush()
    end)
    if not ok then
        logger.warn("Lumina: resetting the progress failed:", tostring(err))
        return false, tostring(err)
    end
    forget(file)
    return true
end

function BookTools.reset(file)
    local DocSettings = docSettings()
    if not DocSettings then return false, "no docsettings" end
    local ok, err = pcall(function()
        local ds = DocSettings:open(file)
        ds:purge(nil, { doc_settings = true, custom_cover_file = false, custom_metadata_file = false })
    end)
    if not ok then
        logger.warn("Lumina: reset document failed:", tostring(err))
        return false, tostring(err)
    end
    forget(file)
    return true
end

return BookTools
