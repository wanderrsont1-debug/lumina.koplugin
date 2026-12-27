-- Run from the plugin folder: luajit tests/online_meta_test.lua
-- "Complete from the internet" (OnlineMeta.compare): what is missing starts on, what is different starts off, and what the
-- book has already is not shown.
package.path = "./?.lua;" .. package.path
package.preload["lumina.i18n"] = function() return function(s) return s end end
local OnlineMeta = require("lumina.data.online_meta")

local function items(...)
    local out = {}
    for i, v in ipairs({ ... }) do out[i] = { value = v, sources = { "Open Library" } } end
    return out
end
local data = { fields = {
    title = items("Dracula: annotated", "DRÁCULA"), authors = items("Bram Stoker", "Someone Else"), publisher = items("A House"),
    year = items("2014"), isbn = items("9788500000000"), keywords = items("Gothic", "Vampires", "Horror tales", "Classics"),
    description = items("A long night."), language = items("pt"),
} }
local KEYS = { "title", "authors", "series", "language", "keywords", "description", "publisher", "year", "isbn", "pages" }
local function names(list) local out = {} for i, e in ipairs(list) do out[i] = e.key end return table.concat(out, " ") end

local missing, different = OnlineMeta.compare(data, { title = "drácula", authors = "Bram Stoker", language = "pt", keywords = "Terror, Clássico", description = " " }, KEYS)
assert(names(missing) == "description publisher year isbn", names(missing))
assert(names(different) == "keywords", "the title is one of the found ones: " .. names(different))
for _i, e in ipairs(missing) do assert(e.on and not e.now) end
assert(not different[1].on and different[1].now == "Terror, Clássico", "nothing the reader wrote is replaced unasked")
assert(table.concat(different[1].picked, ",") == "Gothic,Vampires,Horror tales", "a few genres at once")
assert(#missing[2].picked == 1)

-- One of the authors, or of the genres, is enough for it to be right already
missing, different = OnlineMeta.compare(data, { title = "Another book", authors = "Jane Austen\nbram  stoker", keywords = "vampires; Terror" }, KEYS)
assert(names(different) == "title", names(different))
assert(names(missing) == "language description publisher year isbn", names(missing))
missing, different = OnlineMeta.compare({}, {}, KEYS)
assert(#missing == 0 and #different == 0)
-- The country of a language is nothing else to say, and the pages that are the same are not either
missing, different = OnlineMeta.compare({ fields = { language = items("pt"), pages = items("488") } }, { language = "pt-BR", pages = 488 }, KEYS)
assert(#missing == 0 and #different == 0, names(different))
missing, different = OnlineMeta.compare({ fields = { language = items("es") } }, { language = "pt-BR" }, KEYS)
assert(names(different) == "language" and not different[1].on)

-- Two languages, or two ISBN: which edition is this one? Nothing is chosen for the reader
data.fields.language, data.fields.isbn, data.fields.publisher = items("es", "pt"), items("9781547151578", "9788500000000"), items("A House", "Another")
missing = OnlineMeta.compare(data, {}, KEYS)
for _i, e in ipairs(missing) do assert(e.on == (e.key ~= "language" and e.key ~= "isbn"), e.key) end
print("ok")
