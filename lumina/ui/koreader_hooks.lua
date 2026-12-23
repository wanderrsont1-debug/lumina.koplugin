-- lumina/ui/koreader_hooks.lua — Lumina
-- The two places where Lumina steps into KOReader's own screens: the one shown while the device sleeps
-- (sleep_screen.lua) and what happens at the end of a book (end_of_book.lua). Installed once per
-- KOReader session, when the plugin starts.
--
-- Nothing of those screens is loaded here: each one is asked for when it is needed. KOReader starts
-- as fast as before, and after "Restart Lumina" (which reloads Lumina's modules, not these wrappers)
-- the new ones are used.

local logger      = require("logger")
local LuminaPrefs = require("lumina.data.prefs")

local Hooks = {}

local function sleepScreen()
    local Screensaver = require("ui/screensaver")
    if Screensaver._lumina_sleep_patched or type(Screensaver.setup) ~= "function" then return end
    Screensaver._lumina_sleep_patched = true
    local orig = Screensaver.setup
    Screensaver.setup = function(saver, event, ...)
        -- (with an event the device is going off or starting again: KOReader says so on its own)
        if event == nil and LuminaPrefs.get("sleep_screen") ~= "koreader" then
            local ok, bb, ui = pcall(function() return require("lumina.ui.sleep_screen").picture() end)
            if ok and bb then
                saver.ui = ui
                saver.prefix = ""
                saver.show_message, saver.event_message, saver.overlay_message = false, nil, nil
                saver.screensaver_type, saver.screensaver_background = "cover", "white"
                saver.image, saver.image_file = bb, nil
                return
            end
            if not ok then logger.warn("Lumina: the sleep screen failed:", tostring(bb)) end
        end
        return orig(saver, event, ...)
    end
end

-- What KOReader can be set to do at the end of a book, besides its box ("pop-up").
local CHOSEN = {
    book_status = true, next_file = true, goto_beginning = true, file_browser = true, mark_read = true,
    book_status_file_browser = true, delete_file = true, nothing = true,
}

local function endPageWanted()
    if LuminaPrefs.get("end_of_book") == false then return false end
    return not CHOSEN[G_reader_settings:readSetting("end_document_action") or "pop-up"]
        and G_reader_settings:readSetting("lastfile") ~= require("ui/quickstart").quickstart_filename
end

local function endOfBook()
    local ReaderStatus = require("apps/reader/modules/readerstatus")
    if ReaderStatus._lumina_end_patched or type(ReaderStatus.onEndOfBook) ~= "function" then return end
    ReaderStatus._lumina_end_patched = true
    local orig = ReaderStatus.onEndOfBook
    ReaderStatus.onEndOfBook = function(status, ...)
        if endPageWanted() then
            if G_reader_settings:isTrue("end_document_auto_mark") then status:markBook(true) end
            local ok, shown = pcall(function() return require("lumina.ui.end_of_book").show(status.ui) end)
            if ok and shown then return end
            if not ok then logger.warn("Lumina: the end of book page failed:", tostring(shown)) end
        end
        return orig(status, ...)
    end
end

function Hooks.install()
    for _i, hook in ipairs({ sleepScreen, endOfBook }) do
        local ok, err = pcall(hook)
        if not ok then logger.warn("Lumina: could not step into KOReader:", tostring(err)) end
    end
end

return Hooks
