-- lumina/data/series_case.lua — Lumina
-- The volumes of a series kept together (Settings > Lists and groups > Gather the volumes of a series): in a list of books shown
-- as a grid, on Home and in the Library, one picture stands where the first of them would: the one of every group of books, see
-- GroupCard.series.
--
--   SeriesCase.on()                        is it on?
--   SeriesCase.gather(list, series_of)     -> a list with the books and, in place of the ones of a series, a case:
--                                             { case = key, name, members }, the members in the order of their volumes.
--                                             The same `list` when there is nothing to put together
--   SeriesCase.members(list, key, series_of)
--                                          the books of a list that are of that series, in the order of their volumes
--
-- series_of(book) gives the series of a book and its volume (nil when it has none).

local LuminaPrefs = require("lumina.data.prefs")
local Names       = require("lumina.data.names")

local SeriesCase = {}

function SeriesCase.on() return LuminaPrefs.get("series_case") == true end

-- By volume; the ones with no number go last, in the order they came.
local function byVolume(found)
    table.sort(found, function(a, b)
        if a.volume ~= b.volume then return a.volume < b.volume end
        return a.at < b.at
    end)
    local out = {}
    for i, f in ipairs(found) do out[i] = f.book end
    return out
end

function SeriesCase.members(list, key, series_of)
    local found = {}
    for i, book in ipairs(list) do
        local name, volume = series_of(book)
        if name and Names.lower(name) == key then
            found[#found + 1] = { book = book, volume = tonumber(volume) or math.huge, at = i }
        end
    end
    return byVolume(found)
end

function SeriesCase.gather(list, series_of)
    local found, names = {}, {}
    for i, book in ipairs(list) do
        local name, volume = series_of(book)
        if name then
            local key = Names.lower(name)
            if not found[key] then found[key], names[key] = {}, name end
            table.insert(found[key], { book = book, volume = tonumber(volume) or math.huge, at = i, key = key })
        end
    end
    local first, inside = {}, {}        -- by place in the list
    for key, books in pairs(found) do
        -- (one volume is just a book, and a list with nothing else is the series already)
        if #books > 1 and #books < #list then
            first[books[1].at] = key
            for _i, f in ipairs(books) do inside[f.at] = true end
        end
    end
    if next(first) == nil then return list end
    local out = {}
    for i, book in ipairs(list) do
        local key = first[i]
        if key then
            out[#out + 1] = { case = key, name = names[key], members = byVolume(found[key]) }
        elseif not inside[i] then
            out[#out + 1] = book
        end
    end
    return out
end

return SeriesCase
