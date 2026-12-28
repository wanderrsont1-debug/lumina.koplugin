-- Run from the plugin folder: luajit tests/favorites_test.lua
-- Which books of a page are in Favorites (Review.favorites): the collection is looked up once, and it says the same as for one book alone.
package.path = "./?.lua;" .. package.path
local looked = 0
local RC = { default_collection_name = "favorites", coll = { favorites = { ["/real/a.epub"] = {} }, Other = { ["/b.epub"] = {} } } }
package.preload["readcollection"] = function() return RC end
package.preload["lumina.data.chips"] = function() return { collectionKey = function() looked = looked + 1 return "favorites" end } end
package.preload["lumina.i18n"] = function() return function(s) return s end end
local Review = require("lumina.data.review")

local isFavorite = Review.favorites()
assert(isFavorite("/real/a.epub") and not isFavorite("/b.epub") and not isFavorite("/link/a.epub") and looked == 1, "looked up once")
-- (KOReader knows a book by where it really is)
function RC:isFileInCollection(file, name) return self.coll[name][(file:gsub("^/link", "/real"))] ~= nil end
isFavorite = Review.favorites()
for _i, file in ipairs({ "/real/a.epub", "/link/a.epub", "/b.epub" }) do assert(isFavorite(file) == Review.isFavorite(file), file) end
assert(isFavorite("/link/a.epub"))
RC.coll.favorites = {}
assert(not Review.favorites()("/real/a.epub"), "an empty collection")
RC.coll.favorites = nil
assert(not Review.favorites()("/real/a.epub"), "no collection")
print("ok")
