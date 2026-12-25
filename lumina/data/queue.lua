-- lumina/data/queue.lua — Lumina
-- The reader's queue: what to read, and in which order, for "My queue" on Home (ui/home_pages.lua). It is KOReader's
-- "To be read" collection, which keeps an order, so the To be read tab and KOReader itself show the same books. A book
-- that was begun is not in the queue any more, but it is not taken out of the collection: that is the reader's.
-- Builds no widgets.
--
--   Queue.on()            does Home show it ("My queue" in its first tab, or the "Read next" card at its top) or books to
--                         put in it ("Random picks")? Only then do the menus of the books talk about it
--   Queue.files()         the files of the collection that are there, in order, begun or not
--   Queue.waiting()       the ones that were not begun: the queue
--   Queue.place(file)     its place in the queue, or nil
--   Queue.takes(file)     can it be put in the queue? (not begun, and not there yet)
--   Queue.add(file) / Queue.first(file) / Queue.up(file) / Queue.remove(file)
--                         at the end / before all / one place up / out. Saved at once; true when it was done
--   Queue.real(file)      the path the collection knows a file by
--   Queue.revision()      changes with each of those, and when the collection is changed anywhere else (KOReader, the
--                         pickers of collections), so Home knows it has to draw itself again

local lfs         = require("libs/libkoreader-lfs")
local Chips       = require("lumina.data.chips")
local LuminaPrefs = require("lumina.data.prefs")
local MyBooksData = require("lumina.data.mybooks")

local Queue = {}
local revision = 0

function Queue.on()
    local page = LuminaPrefs.choice("home_folders")
    return page == "queue" or page == "picks" or LuminaPrefs.homeTopHas("next")
end

-- The path KOReader keeps in its collections: the real one, when the folder of the books is a link to another.
function Queue.real(file)
    local ok, util = pcall(require, "ffi/util")
    return ok and util.realpath and util.realpath(file) or file
end

-- KOReader's collections, the name of that one and its books. `make`: made when there is none.
local function open(make)
    local ok, rc = pcall(require, "readcollection")
    if not (ok and rc) then return nil end
    if not rc.coll and rc._read then pcall(rc._read, rc) end
    local name = Chips.collectionKey(rc, "tbr") or (make and Chips.ensureTbr()) or nil
    local coll = name and rc.coll and rc.coll[name]
    if type(coll) ~= "table" then return nil end
    return rc, name, coll
end

local function ordered(coll)
    local list = {}
    for file, item in pairs(coll) do
        item = type(item) == "table" and item or {}
        list[#list + 1] = { file = item.file or file, order = tonumber(item.order) or math.huge }
    end
    table.sort(list, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return a.file < b.file
    end)
    for i, e in ipairs(list) do list[i] = e.file end
    return list
end

-- From now on the collection is in the order of the reader, and not by name or date: KOReader keeps no order for the books
-- of one that it sorts by itself. They stay as they are listed here.
local function byHand(rc, name, coll)
    for i, file in ipairs(ordered(coll)) do
        if type(coll[file]) == "table" then coll[file].order = i end
    end
    local settings = rc.coll_settings and rc.coll_settings[name]
    if settings then settings.collate, settings.collate_reverse = nil, nil end
end

local function save(rc, name)
    revision = revision + 1
    return (pcall(rc.write, rc, { [name] = true }))
end

function Queue.revision()
    local _rc, _name, coll
    if Queue.on() then _rc, _name, coll = open() end
    return revision .. "|" .. (coll and table.concat(ordered(coll), "|") or "")
end

function Queue.files()
    local _rc, _name, coll = open()
    local out = {}
    for _i, file in ipairs(coll and ordered(coll) or {}) do
        if lfs.attributes(file, "mode") == "file" then out[#out + 1] = file end
    end
    return out
end

function Queue.waiting()
    local out = {}
    for _i, file in ipairs(Queue.files()) do
        if MyBooksData.statusOf(file) == "unread" then out[#out + 1] = file end
    end
    return out
end

function Queue.place(file)
    file = Queue.real(file)
    for i, f in ipairs(Queue.waiting()) do
        if f == file then return i end
    end
    return nil
end

function Queue.takes(file)
    return MyBooksData.statusOf(file) == "unread" and Queue.place(file) == nil
end

function Queue.add(file)
    file = Queue.real(file)
    local rc, name, coll = open(true)
    if not rc then return false end
    byHand(rc, name, coll)
    if not pcall(rc.addItem, rc, file, name) then return false end
    return save(rc, name)
end

function Queue.remove(file)
    file = Queue.real(file)
    local rc, name, coll = open()
    if not rc or coll[file] == nil then return false end
    coll[file] = nil
    return save(rc, name)
end

-- Puts a book before another one of the collection.
local function putBefore(file, other)
    file = Queue.real(file)
    local rc, name, coll = open()
    if not rc or not other or coll[file] == nil or coll[other] == nil or file == other then return false end
    byHand(rc, name, coll)
    coll[file].order = coll[other].order - 0.5
    byHand(rc, name, coll)
    return save(rc, name)
end

function Queue.first(file) return putBefore(file, Queue.waiting()[1]) end

function Queue.up(file)
    local at = Queue.place(file)
    return at ~= nil and at > 1 and putBefore(file, Queue.waiting()[at - 1])
end

return Queue
