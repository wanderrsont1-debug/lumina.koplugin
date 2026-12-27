-- lumina/data/group_order.lua — Lumina
-- The lists of authors, series, collections and genres: in what order they come and which ones are shown, the same on Home and in
-- the Library. What was chosen is kept by each screen (library_shelf.lua, mybooks.lua). Builds no widgets.
--
--   GroupOrder.IDS                 the orders: "recent" (read last), "oldest", "added_newest", "added_oldest", "az", "za",
--                                  "most" (books), "nearest" (to being all read)
--   GroupOrder.STATES              what a group can be: "todo" (nothing of it was read), "begun", "done" (all of it)
--   GroupOrder.arrange(groups, order, state, about)
--                                  a new list. order: one of IDS; state: one of STATES, or nil for every group. about(group)
--                                  tells { name, books, last }: the name it shows, its books (files, or entries with a `file`),
--                                  and last = true for what is not a real group and closes the list ("Unknown author",
--                                  "Uncollected"): with a state it is not there, as there is nothing in it to finish
--   GroupOrder.parts(books)        how far each book is, from 0 to 1 in their order, and how many are read (GroupProgress
--                                  draws this, so what is written on a group and where it stands always agree)
--   GroupOrder.stateOf(books)      one of STATES, or nil with no books
--   GroupOrder.fromOld(status)     up to 1.1.9 a list of groups had the status of the books in the place of this: the state
--                                  that is the closest to it
--
-- Only "nearest" and a state look at how much was read: they need the sidecar of every book that was opened.

local lfs         = require("libs/libkoreader-lfs")
local Alphabet    = require("lumina.data.alphabet")
local LuminaLibrary = require("lumina.data.library")
local MyBooksData = require("lumina.data.mybooks")

local GroupOrder = {
    IDS = { "recent", "oldest", "added_newest", "added_oldest", "az", "za", "most", "nearest" },
    STATES = { "todo", "begun", "done" },
}

local FROM_OLD = { unread = "todo", reading = "begun", finished = "done" }
function GroupOrder.fromOld(status) return FROM_OLD[status] end

function GroupOrder.parts(books)
    local entries, parts, read = {}, {}, 0
    for i, b in ipairs(books) do entries[i] = { file = type(b) == "table" and b.file or b } end
    MyBooksData.resolve(entries)
    for i, e in ipairs(entries) do
        local part = 0
        if e.read then
            part, read = 1, read + 1
        elseif e.status ~= "unread" then
            part = math.min(0.95, tonumber(e.percent) or 0)
        end
        parts[i] = part
    end
    return parts, read
end

local function sum(parts)
    local all = 0
    for _i, part in ipairs(parts) do all = all + part end
    return all
end

function GroupOrder.stateOf(books)
    if #books == 0 then return nil end
    local parts, read = GroupOrder.parts(books)
    return read == #books and "done" or sum(parts) > 0 and "begun" or "todo"
end

-- What a group is compared by in each order: the biggest first, or the smallest when `up`. nil: it goes after the others.
local function newest(books, timeOf)
    local when = 0
    for _i, b in ipairs(books) do when = math.max(when, timeOf(b) or 0) end
    return when
end
-- (the scan of the library has it for each book, but not for one of a collection that is somewhere else)
local function added()
    local times = {}
    for _i, b in ipairs(LuminaLibrary.scan()) do times[b.file] = b.mtime end
    return function(b)
        local file = type(b) == "table" and b.file or b
        return times[file] or lfs.attributes(file, "modification")
    end
end
local function opened()
    local times = MyBooksData.openedTimes()
    return function(b) return times[type(b) == "table" and b.file or b] end
end
local VALUES = {
    recent       = function() local when = opened() return function(books) return newest(books, when) end end,
    oldest       = function() local when = opened() return function(books) return newest(books, when) end, true end,
    added_newest = function() local when = added() return function(books) return newest(books, when) end end,
    added_oldest = function() local when = added() return function(books) return newest(books, when) end, true end,
    most         = function() return function(books) return #books end end,
    -- (what is all read is behind what was not begun: there is nothing left of it)
    nearest      = function()
        return function(books)
            local parts, read = GroupOrder.parts(books)
            return #books > 0 and read < #books and sum(parts) / #books or nil
        end
    end,
}

function GroupOrder.arrange(groups, order, state, about)
    local make = VALUES[order]
    local valueOf, up
    if make then valueOf, up = make() end
    local list = {}
    for _i, g in ipairs(groups) do
        local a = about(g)
        if not state or (not a.last and GroupOrder.stateOf(a.books) == state) then
            list[#list + 1] = { group = g, last = a.last and true or false, key = Alphabet.key(a.name), name = a.name,
                value = valueOf and valueOf(a.books) }
        end
    end
    table.sort(list, function(a, b)
        if a.last ~= b.last then return b.last end
        if a.value ~= b.value then
            if a.value == nil or b.value == nil then return a.value ~= nil end
            if up then return a.value < b.value end
            return a.value > b.value
        end
        if a.key ~= b.key then
            if order == "za" then return a.key > b.key end
            return a.key < b.key
        end
        return a.name < b.name
    end)
    for i, x in ipairs(list) do list[i] = x.group end
    return list
end

return GroupOrder
