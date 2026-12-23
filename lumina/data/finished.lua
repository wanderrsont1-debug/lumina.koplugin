-- lumina/data/finished.lua — Lumina
-- The books that were finished, so a book that is deleted from the reader goes on
-- counting in "books finished this year" (its status lives in the sidecar, which goes
-- with it). The idea comes from Bookshelf's finished ledger (AndyHazz, AGPL-3.0); the
-- code is Lumina's own.
--
-- One entry per book, by the md5 KOReader's statistics know it by:
--   { [md5] = { file = last path, title = its title, gone = true once the file was missing } }
--
--   Finished.note(file, info)      keeps `file` when it is finished (info: see library.lua)
--   Finished.merge(live, known)    `live`: { [md5] = file } finished in the library now; `known`:
--                                  { [md5] = true } every book of the library with a sidecar.
--                                  Keeps the live ones and returns the others that still count.

local lfs = require("libs/libkoreader-lfs")

local Finished = {}

local FILE_NAME = "lumina_finished_books.lua"
local store, books

local function load()
    if books then return books end
    books = {}
    pcall(function()
        local DataStorage = require("datastorage")
        store = require("luasettings"):open(DataStorage:getSettingsDir() .. "/" .. FILE_NAME)
        local saved = store:readSetting("books")
        if type(saved) == "table" then books = saved end
    end)
    return books
end

local function save()
    pcall(function()
        store:saveSetting("books", books)
        store:flush()
    end)
end

-- Adds or updates an entry. True when something changed.
local function put(md5, file, title)
    local e = load()[md5]
    if e and e.file == file and not e.gone then return false end
    books[md5] = { file = file, title = title or (e and e.title) or nil }
    return true
end

function Finished.note(file, info)
    if not (info and info.status == "complete" and info.md5) then return end
    if put(info.md5, file, info.title) then save() end
end

-- True when the book has a sidecar (looked up on the disk: the file may be outside the library).
local function hasSidecar(file)
    local ok, has = pcall(function() return require("docsettings"):hasSidecarFile(file) end)
    return ok and has and true or false
end

function Finished.merge(live, known)
    load()
    local changed = false
    for md5, file in pairs(live) do
        if put(md5, file) then changed = true end
    end
    local out = {}
    for md5, e in pairs(books) do
        if not live[md5] then
            if known[md5] then
                -- in the library with another status: it is being read again, or was marked by mistake
                books[md5], changed = nil, true
            elseif lfs.attributes(e.file or "", "mode") ~= "file" then
                if not e.gone then e.gone, changed = true, true end
                out[md5] = e.file
            elseif e.gone then
                out[md5] = e.file              -- copied to the reader again, not opened yet
            elseif not hasSidecar(e.file) then
                books[md5], changed = nil, true  -- the book was reset
            end
        end
    end
    if changed then save() end
    return out
end

return Finished
