-- lumina/data/pins.lua — Lumina
-- The folders, authors, series, collections and genres that were pinned (hold one: Pin to the start). They come first in
-- their list, on Home and in the Library.
--
--   Pins.key(kind, name)          what a group is kept under. kind: "authors", "series", "genres", "collections" (the
--                                 name KOReader has for it) or "files" (the path of the folder)
--   Pins.has(kind, name)
--   Pins.set(kind, name, on)
--   Pins.first(list, kind, nameOf)   the same list with the pinned ones first, otherwise in the order they had. nameOf(item):
--                                 its name, nil for what cannot be pinned
--   Pins.renamed(kind, old, new)  a collection or a folder has another name now: a pinned one goes on being pinned, and so
--                                 do the folders that are inside it. new = nil: it was removed
--   Pins.signature()              a text that changes with them

local LuminaPrefs = require("lumina.data.prefs")
local Names       = require("lumina.data.names")

local PREF = "pinned"            -- { [kind] = { [key] = true } }

local Pins = {}

local function all()
    local t = LuminaPrefs.get(PREF)
    return type(t) == "table" and t or {}
end

function Pins.key(kind, name)
    if kind == "files" then
        name = name:gsub("//+", "/")
        return #name > 1 and (name:gsub("/$", "")) or name
    end
    return kind == "collections" and name or Names.lower(name)
end

function Pins.has(kind, name)
    local of_kind = all()[kind]
    return type(of_kind) == "table" and of_kind[Pins.key(kind, name)] == true
end

-- change(keys) gives the keys that the kind has from now on. (What is saved is a new table: the old one may be in use.)
local function update(kind, change)
    local out = {}
    for k, v in pairs(all()) do out[k] = v end
    local keys = {}
    for key in pairs(type(out[kind]) == "table" and out[kind] or {}) do keys[key] = true end
    keys = change(keys)
    out[kind] = next(keys) and keys or nil
    LuminaPrefs.set(PREF, next(out) and out or nil)
end

function Pins.set(kind, name, on)
    update(kind, function(keys)
        keys[Pins.key(kind, name)] = on and true or nil
        return keys
    end)
end

function Pins.first(list, kind, nameOf)
    local of_kind = all()[kind]
    if type(of_kind) ~= "table" or not next(of_kind) then return list end
    local out, others = {}, {}
    for _i, item in ipairs(list) do
        local name = nameOf(item)
        local to = name and of_kind[Pins.key(kind, name)] and out or others
        to[#to + 1] = item
    end
    for _i, item in ipairs(others) do out[#out + 1] = item end
    return out
end

function Pins.renamed(kind, old, new)
    local of_kind = all()[kind]
    if type(of_kind) ~= "table" or not next(of_kind) then return end
    old, new = Pins.key(kind, old), new and Pins.key(kind, new)
    update(kind, function(keys)
        local out = {}
        for key in pairs(keys) do
            local inside = kind == "files" and key:sub(1, #old + 1) == old .. "/"
            if key ~= old and not inside then
                out[key] = true
            elseif new then
                out[new .. key:sub(#old + 1)] = true
            end
        end
        return out
    end)
end

function Pins.signature()
    local out = {}
    for kind, keys in pairs(all()) do
        for key in pairs(type(keys) == "table" and keys or {}) do out[#out + 1] = kind .. "=" .. tostring(key) end
    end
    table.sort(out)
    return table.concat(out, ",")
end

return Pins
