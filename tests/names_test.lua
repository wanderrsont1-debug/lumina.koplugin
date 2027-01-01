-- Run from the plugin folder: luajit tests/names_test.lua
-- Names with accents: "FICÇÃO", "Ficção" and a "Ficção" whose accents are characters of their own are the same genre
-- (lumina/data/names.lua and lumina/data/genres.lua).
package.path = "./?.lua;" .. package.path
package.preload["lumina.data.bookinfo"] = function() return {} end
package.preload["lumina.data.library"] = function() return {} end
package.preload["lumina.data.prefs"] = function() return { get = function() return true end } end
local Names = require("lumina.data.names")
local function same(got, want) assert(got == want, tostring(got) .. " and not " .. tostring(want)) end

local LOOSE = "Ficc\204\167a\204\131o"      -- "Ficção" with its accents after the letters
same(Names.compose(LOOSE), "Ficção")
same(Names.compose("Historia"), "Historia")
same(Names.lower("FICÇÃO"), "ficção")
same(Names.lower(LOOSE), "ficção")
same(Names.lower("ÁÉÍÓÚ ÂÊÔ ÀÜ ÑÇ × ÷ ß ÿ"), "áéíóú âêô àü ñç × ÷ ß ÿ")
same(Names.lower("Романтика 科幻 \255\195"), "Романтика 科幻 \255\195")     -- other alphabets, and what is not text, stay
same(Names.title("ficção científica"), "Ficção Científica")
same(Names.title("época"), "Época")

local Genres = require("lumina.data.genres")
local function split(raw, want) same(table.concat(Genres.split(raw), "|"), want) end
split("FICÇÃO CIENTÍFICA", "Ficção Científica")
split("ficção científica", "Ficção Científica")
split("ÉPICO, épico, Épico", "Épico")
split("História, HISTÓRIA, Histo\204\129ria", "História")
split("Ficção científica", "Ficção científica")      -- capitals and small letters: written on purpose
split("FANTASY / LitRPG / 2024", "Fantasy|LitRPG")

local Case = require("lumina.data.series_case")
local series = { a = { "Crônicas", 1 }, b = { "CRÔNICAS", 2 }, c = { "Outra", 1 } }
local function of(b) return series[b][1], series[b][2] end
local list = Case.gather({ "a", "b", "c" }, of)
same(#list, 2)
same(#list[1].members, 2)
same(#Case.members({ "a", "b", "c" }, list[1].case, of), 2)
-- What the reader sees in order is compared with Alphabet.key: with lower() alone "África" went after the Z.
do
    local list = io.popen("find lumina main.lua -name '*.lua'")
    for path in list:lines() do
        local file = assert(io.open(path))
        for line in file:lines() do
local bad = line:find(":lower%(%)%s*[<>]") or line:find("local %w+, %w+ = .+:lower%(%), .+:lower%(%)")
            assert(not bad, path .. ": " .. line)
        end
        file:close()
    end
    list:close()
end
print("ok")
