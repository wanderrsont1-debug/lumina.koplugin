-- lumina/data/synopsis.lua — Lumina
-- The synopsis of a book, as plain text of one paragraph, for the rows of a list that show the start of it
-- (see ui/book_row.lua). It is the one that came with the book: what KOReader's cover browser read from the file, or
-- the sidecar of a book that was opened, with the correction of Book information. Nothing is looked for online.
-- Builds no widgets.
--
--   Synopsis.of(file)      the text (the start of a long one), or nil when the book has none
--   Synopsis.forget(file)  its metadata changed (of all of them without a file)
--
-- It is asked for the few books of a page, one by one: the text of a whole library would take a lot of memory.

local Metadata = require("lumina.data.metadata")

local MOST = 900         -- bytes kept of each: more than the widest row shows
local KEPT = 60          -- books remembered

local Synopsis = {}

local memo, count = {}, 0

-- Without tags, in one paragraph, and no longer than MOST (never cut in the middle of a character).
local function plain(text)
    if type(text) ~= "string" then return nil end
    local ok, util = pcall(require, "util")
    if ok and util.htmlToPlainTextIfHtml then
        local ok_html, out = pcall(util.htmlToPlainTextIfHtml, text)
        if ok_html and type(out) == "string" then text = out end
    end
    text = text:gsub("<[^>]+>", " "):gsub("\194\160", " "):gsub("%s+", " "):match("^ ?(.-) ?$")
    if #text > MOST then
        local cut = MOST
        while cut > 0 and text:byte(cut + 1) >= 0x80 and text:byte(cut + 1) < 0xC0 do cut = cut - 1 end
        text = text:sub(1, cut):gsub("%s+%S*$", "") .. "…"
    end
    return text ~= "" and text or nil
end

-- What the cover browser read from the file. The second value is false when it has not read this book yet.
local function fromBrowser(file)
    local ok, BIM = pcall(require, "bookinfomanager")
    if not ok or not BIM then return nil, false end
    local ok_info, info = pcall(function() return BIM:getBookInfo(file, false) end)
    if not ok_info or type(info) ~= "table" then return nil, false end
    return plain(info.description), info.has_meta ~= nil or info.cover_fetched ~= nil
end

function Synopsis.of(file)
    if not file then return nil end
    if memo[file] ~= nil then return memo[file] or nil end
    local text, known
    local custom = Metadata.custom(file).description
    if custom ~= nil then
        text, known = plain(custom), true           -- (saved with no text: it stays empty)
    else
        text, known = fromBrowser(file)
        if not text then text = plain(Metadata.originals(file).description) end
    end
    if text or known then
        if count >= KEPT then memo, count = {}, 0 end
        memo[file], count = text or false, count + 1
    end
    return text
end

function Synopsis.forget(file)
    if file then
        memo[file] = nil
    else
        memo, count = {}, 0
    end
end

return Synopsis
