-- lumina/data/queue.lua — Lumina
-- The reader's queue: what to read, and in which order, for "My queue" on Home (ui/home_folders.lua). It is KOReader's
-- "To be read" collection, which keeps an order, so the To be read tab and KOReader itself show the same books. A book
-- that was begun is not in the queue any more, but it is not taken out of the collection: that is the reader's.
-- Builds no widgets.
--
--   Queue.on()            is "My queue" what Home shows? (only then do the menus of the books talk about it)
--   Queue.files()         the files of the collection, in order, begun or not
--   Queue.waiting()       the ones that were not begun: the queue
--   Queue.place(file)     its place in the queue, or nil
--   Queue.takes(file)     can it be put in the queue? (not begun, and not there yet)
--   Queue.add(file) / Queue.first(file) / Queue.up(file) / Queue.remove(file)
--                         at the end / before all / one place up / out. Saved at once; true when it was done
--   Queue.real(file)      the path the collection knows a file by
--   Queue.revision()      goes up on each of those, so Home knows it has to draw itself again

local Chips       = require("lumina.data.chips")
local LuminaPrefs = require("lumina.data.prefs")
local MyBooksData = require("lumina.data.mybooks")

local Queue = {}
local revision = 0

function Queue.on() return LuminaPrefs.choice("home_folders") == "queue" end

function Queue.revision() return revision end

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

local function save(rc, name)
    revision = revision + 1
    return (pcall(rc.write, rc, { [name] = true }))
end

function Queue.files()
    local _rc, _name, coll = open()
    return coll and ordered(coll) or {}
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
    if not pcall(rc.addItem, rc, file, name) then return false end
    -- (a collection that KOReader keeps in order by itself gives no place to what is added)
    local last, item = 0, coll[file]
    for _f, other in pairs(coll) do
        if other ~= item then last = math.max(last, tonumber(other.order) or 0) end
    end
    if item and not tonumber(item.order) then item.order = last + 1 end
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
    if not rc or not other or coll[file] == nil or file == other then return false end
    local n = 0
    local function place(f)
        n = n + 1
        coll[f].order = n
    end
    for _i, f in ipairs(ordered(coll)) do
        if f == other then place(file) end
        if f ~= file then place(f) end
    end
    -- (from now on in the order of the reader, and not by name or date)
    local settings = rc.coll_settings and rc.coll_settings[name]
    if settings then settings.collate, settings.collate_reverse = nil, nil end
    return save(rc, name)
end

function Queue.first(file) return putBefore(file, Queue.waiting()[1]) end

function Queue.up(file)
    local at = Queue.place(file)
    return at ~= nil and at > 1 and putBefore(file, Queue.waiting()[at - 1])
end

return Queue
