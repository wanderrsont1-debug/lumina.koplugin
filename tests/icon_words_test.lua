-- Run from the plugin folder: luajit tests/icon_words_test.lua
-- The search of the icon picker: every icon has its words, and they are found in Portuguese, Spanish and English.
local lang = "pt_BR"
_G.G_reader_settings = { readSetting = function(_s, k) return k == "language" and lang or nil end }
package.path = "./?.lua;" .. package.path
package.loaded["lumina.i18n"] = function(s) return s end
package.loaded["lumina.data.prefs"] = { get = function() end, set = function() end }
local Words = require("lumina.data.icon_words")
local Themes = require("lumina.data.icon_themes")

-- An icon with no words of its own is found only by its English name: every one has them.
local n, known = 0, {}
for _i, theme in ipairs(Themes.list()) do
    for _j, name in ipairs(theme.names) do
        n, known[name] = n + 1, true
        assert(Words.of(name), "no words for the icon " .. name .. ", see lumina/data/icon_words.lua")
    end
end
assert(n > 400, "the icons were read")

local function find(query, first, also)
    local got = Words.find(query)
    local at = {}
    for i, name in ipairs(got) do
        assert(known[name], query .. " found " .. name .. ", which is not an icon")
        assert(not at[name], query .. " found " .. name .. " twice")
        at[name] = i
    end
    if first then assert(got[1] == first, query .. ": " .. tostring(got[1]) .. ", not " .. first) end
    for name in (also or ""):gmatch("%S+") do assert(at[name], query .. " did not find " .. name) end
    return #got
end
find("espada", "sword", "swords")
find("ESPADA", "sword")
find("coração", "like", "like-filled heart-crack")       -- (the plain heart before the ones with something else)
find("coracao", "like")
find("corazón", nil, "like heart-crack")
find("heart", nil, "heart-crack book-heart")
find("relógio", "clock")
find("casa", "home")
find("clima", nil, "cloud cloud-rain wind")
find("pena", "feather")
find("foguete", "rocket")
find("cohete", "rocket")
find("fantasma", "ghost")
find("fantas", nil, "ghost wand-sparkles")
find("livro", nil, "book book-open")
find("livros", nil, "book")
find("book open", "book-open")
assert(find("espada qwerty") == 0 and find("qwerty") == 0 and find("") == 0 and find("  ") == 0 and find("%% [") == 0)
print("icon words: " .. n .. " icons ok")
