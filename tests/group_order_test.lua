-- Run from the plugin folder: luajit tests/group_order_test.lua
-- The order of the authors, series, collections and genres, and which ones a state shows (lumina/data/group_order.lua).
package.path = "./?.lua;" .. package.path
local books = {}          -- [file] = { status, percent, read, mtime, opened }
package.preload["libs/libkoreader-lfs"] = function() return { attributes = function(file) return books[file].mtime end } end
package.preload["lumina.data.mybooks"] = function()
    return {
        resolve = function(list) for _i, e in ipairs(list) do local b = books[e.file] e.status, e.percent, e.read = b.status, b.percent, b.read end end,
        openedTimes = function() local t = {} for file, b in pairs(books) do t[file] = b.opened end return t end,
    }
end
-- (the scan has every book but the first: that one is outside the home folder, in a collection)
package.preload["lumina.data.library"] = function()
    return { scan = function() local out = {} for file, b in pairs(books) do if file ~= "b1" then out[#out + 1] = { file = file, mtime = b.mtime } end end return out end }
end
local GroupOrder = require("lumina.data.group_order")

local n = 0
local function book(o) n = n + 1 books["b" .. n] = { status = o.status or "unread", percent = o.percent, read = o.read, mtime = o.mtime or 1, opened = o.opened } return "b" .. n end
local function read(opened) return book{ status = "finished", percent = 1, read = true, opened = opened } end
local groups = {
    { name = "Émile Zola", files = { read(50), read(60) } },
    { name = "Clarice Lispector", files = { read(90), book{ status = "reading", percent = 0.5, opened = 80 } } },
    { name = "bram stoker", files = { book{ status = "reading", percent = 0.62, opened = 100, mtime = 5 } } },
    { name = "Ana", files = { book{}, book{ mtime = 9 }, book{} } },
    { name = "Unknown", files = { book{}, book{}, book{}, book{}, read(200) }, closes = true },
    { name = "Zuleika", files = { book{} } },
    { name = "Empty", files = {} },
}
local function about(g) return { name = g.name, books = g.files, last = g.closes } end
local function order(id, state, list)
    local out = {}
    for _i, g in ipairs(GroupOrder.arrange(list or groups, id, state, about)) do out[#out + 1] = g.name:match("^%S+") end
    return table.concat(out, " ")
end
local function check(want, got) assert(got == want, tostring(got) .. "   and not   " .. tostring(want)) end

-- ── The orders (what is not a real group closes every one) ──
check("Ana bram Clarice Émile Empty Zuleika Unknown", order("az"))
check("Zuleika Empty Émile Clarice bram Ana Unknown", order("za"))
check("bram Clarice Émile Ana Empty Zuleika Unknown", order("recent"))      -- the ones that were never opened stay, by name
check("Ana Empty Zuleika Émile Clarice bram Unknown", order("oldest"))
check("Ana bram Clarice Émile Zuleika Empty Unknown", order("added_newest"))
check("Empty Clarice Émile Zuleika bram Ana Unknown", order("added_oldest"))
check("Ana Clarice Émile bram Zuleika Empty Unknown", order("most"))
-- 75%, 62%, then what was not begun, then what is all read (and the empty one): nothing is left of those
check("Clarice bram Ana Zuleika Émile Empty Unknown", order("nearest"))
assert(groups[1].name == "Émile Zola", "the list that is given stays as it is")

-- ── The states ──
check("Ana Zuleika", order("az", "todo"))
check("Clarice bram", order("za", "begun"))
check("Émile", order("az", "done"))
-- together they are every group with books, once each
local seen = 0
for _i, id in ipairs(GroupOrder.STATES) do seen = seen + #GroupOrder.arrange(groups, "az", id, about) end
check(#groups - 2, seen)
-- opened, and still at its first page: not begun yet, as its card says; on hold after some pages: begun
check("todo", GroupOrder.stateOf({ book{ status = "reading", percent = 0 } }))
check("begun", GroupOrder.stateOf({ book{ status = "onhold", percent = 0.3 }, book{} }))
-- read to the end and marked again as being read: it is not all read
check("begun", GroupOrder.stateOf({ book{ status = "reading", percent = 1, read = false } }))
check("done", GroupOrder.stateOf({ book{ status = "reading", percent = 1, read = true } }))

-- entries, as the Library has them
local as_entries = {}
for i, g in ipairs(groups) do as_entries[i] = { name = g.name, closes = g.closes, files = {} } for j, f in ipairs(g.files) do as_entries[i].files[j] = { file = f, mtime = books[f].mtime } end end
for _i, id in ipairs(GroupOrder.IDS) do check(order(id), order(id, nil, as_entries)) end

-- the parts, in the order of the books
local parts, done = GroupOrder.parts(groups[2].files)
check("1 0.5 1", table.concat(parts, " ") .. " " .. done)
check("begun", GroupOrder.fromOld("reading")) check("todo", GroupOrder.fromOld("unread")) check("done", GroupOrder.fromOld("finished")) check(nil, GroupOrder.fromOld("onhold"))
print("ok")
