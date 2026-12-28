-- lumina/ui/empty_page.lua — Lumina
-- What the shelf of Home and the Library say when they have nothing to show.
--
--   EmptyPage.build(w, h, text)     a page of w x h with `text` (why it is empty), or, when the library has no book at
--                                   all, with where Lumina looks for them and how to choose the folder
--
-- The folder is KOReader's home folder. Someone who has just installed KOReader has not chosen it yet, and Lumina does not
-- choose it by itself: on a Kindle it would be the whole memory, with everything that is not a book.

local Device        = require("device")
local _             = require("lumina.i18n")
local HomePages     = require("lumina.ui.home_pages")
local LuminaLibrary = require("lumina.data.library")
local LuminaTabs    = require("lumina.data.tabs")

local Screen = Device.screen
local floor, max, min = math.floor, math.max, math.min
local function U(n) return Screen:scaleBySize(n) end

local EmptyPage = {}

-- The title and the text for a library with no books. (With the Files tab turned off it is KOReader that chooses the folder)
local function noBooks()
    local home, files = LuminaLibrary.homeDir(), LuminaTabs.isEnabled("files")
    if not home then
        return _("Where are your books?"), files
            and string.format(_("Open %s in the Library, hold the folder of your books and choose \"%s\"."), _("Files"), _("Set as home"))
            or string.format(_("In KOReader's file browser, hold the folder of your books and choose \"%s\"."),
                require("gettext")("Set as HOME folder"))      -- (in the words of its own menu)
    end
    local text = _("Put your books in this folder:") .. "\n" .. home
    if files then
        text = text .. "\n" .. string.format(_("To use another one, open %s in the Library, hold the folder and choose \"%s\"."),
            _("Files"), _("Set as home"))
    end
    return _("No books yet"), text
end

function EmptyPage.build(w, h, text)
    local f = HomePages.frame(w, h)
    local width, title = min(w, U(430)), nil
    local ok, books = pcall(LuminaLibrary.scan)
    if ok and #books == 0 then title, text = noBooks() end
    local name, name_h, gap = nil, 0, 0
    if title then
        name, name_h = f:lines(title, 21, width, 2, { title = true, bold = true })
        gap = U(8)
    end
    local why, why_h = f:lines(text, 15, width, 8, { soft = true })
    local x, y = floor((w - width) / 2), max(0, floor((h - name_h - gap - why_h) * 0.4))
    if name then f.page:put(name, x, y) end
    f.page:put(why, x, y + name_h + gap)
    return f.page
end

return EmptyPage
