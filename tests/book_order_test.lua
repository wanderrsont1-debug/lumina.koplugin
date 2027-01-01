-- Run from the plugin folder: luajit tests/book_order_test.lua
-- The orders by author, rating and length (data/mybooks.lua), which Home and the Library share: what comes first, that a book
-- that lacks it goes last, and that no more is read than what each one needs.
package.path = "./?.lua;" .. package.path
package.preload["lumina.i18n"] = function() return setmetatable({}, { __call = function(_, s) return s end }) end
G_reader_settings = { readSetting = function() end, saveSetting = function() end, isTrue = function() return false end }
package.preload["libs/libkoreader-lfs"] = function() return { attributes = function() return 1 end } end
local asked, room_given = {}, "none"
local ratings = { ["/b.epub"] = 5, ["/c.epub"] = 3 }
package.preload["lumina.data.library"] = function()
    return { sidecarStamp = function(file) asked[#asked + 1] = file return ratings[file] and 1 or nil end,
        getDocInfoCached = function(file) return { rating = ratings[file], percent = 0.2 } end, scan = function() return {} end }
end
for _i, name in ipairs({ "bookinfo", "review", "perf", "booklang", "booktype" }) do
    package.preload["lumina.data." .. name] = function() return { isRead = function() return false end, start = function() end, log = function() end } end
end
package.preload["lumina.data.booklen"] = function()
    return { fill = function(list, room) room_given = room for _i, e in ipairs(list) do e.length = e.will_be end end }
end
local Books = require("lumina.data.mybooks")
local function book(name, title, authors, length)
    return { file = "/" .. name .. ".epub", title = title, sort_key = title:lower(), authors = authors, mtime = 1, will_be = length, title_from_file = not authors }
end
local list = { book("a", "Zelda", "Érico", 300), book("b", "Mar", "Ana", 90), book("c", "Lua", nil, nil), book("d", "Ar", "Érico", 500) }
local function order(...)
    asked = {}
    local out = {}
    for i, b in ipairs(Books.arrange(list, ...)) do out[i] = b.file:sub(2, 2) end
    return table.concat(out)
end
assert(order("author") == "bdac", "by author, then by title; the one with no author last: " .. order("author"))
assert(#asked == 1 and asked[1] == "/c.epub", "only the book that lacks it is looked up")
assert(order("rating") == "bcda", "the best first, and the ones not rated by title: " .. order("rating"))
assert(order("rating", "za") == "bcad", "or from Z to A")
assert(order("shortest") == "badc" and room_given == nil, "by length: " .. order("shortest"))
assert(order("longest", nil, 1) == "dabc" and room_given == 1, "with the time it may take")
print("ok")
