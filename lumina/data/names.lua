-- lumina/data/names.lua — Lumina
-- Names (a genre, a series, an author) as they are compared: capitals do not count, with accents too. Lua's own lower()
-- leaves "Ç" as it is, so "FICÇÃO" and "Ficção" were two genres. Builds no widgets.
--
--   Names.compose(s)   an accent that is written as a character of its own, after its letter, becomes part of it: some
--                      books have "História" that way, which looks the same and is not
--   Names.lower(s)     composed and in lower case: what to compare, or to look for a text in
--   Names.title(s)     composed, and each word with a capital
--   Names.hasLower(s)  is there a small letter in it?
--
-- The accented letters are the ones of Portuguese, Spanish, French, German... (U+00C0 to U+00FF).

local Names = {}

local COMPOSED, LOWER, UPPER = {}, {}, {}
for mark, pairs_ in pairs({
    ["\204\128"] = "AÀ EÈ IÌ OÒ UÙ aà eè iì oò uù",
    ["\204\129"] = "AÁ EÉ IÍ OÓ UÚ YÝ aá eé ií oó uú yý",
    ["\204\130"] = "AÂ EÊ IÎ OÔ UÛ aâ eê iî oô uû",
    ["\204\131"] = "AÃ NÑ OÕ aã nñ oõ",
    ["\204\136"] = "AÄ EË IÏ OÖ UÜ aä eë iï oö uü yÿ",
    ["\204\138"] = "AÅ aå",
    ["\204\167"] = "CÇ cç",
}) do
    for letter, whole in pairs_:gmatch("(%a)(%S+)") do COMPOSED[letter .. mark] = whole end
end
for i = 128, 158 do
    if i ~= 151 then       -- (the multiplication sign)
        local big, small = "\195" .. string.char(i), "\195" .. string.char(i + 32)
        LOWER[big], UPPER[small] = small, big
    end
end

function Names.compose(s)
    if not s:find("\204", 1, true) then return s end
    return (s:gsub("[A-Za-z]\204[\128-\191]", COMPOSED))
end

function Names.lower(s)
    s = s:lower()
    if not s:find("[\195\204]") then return s end
    return (Names.compose(s):gsub("\195[\128-\158]", LOWER))
end

function Names.hasLower(s) return s:find("%l") ~= nil or s:find("\195[\159-\191]") ~= nil end

function Names.title(s)
    return (Names.compose(s):gsub("%S+", function(word)
        return (word:gsub("^%l", string.upper):gsub("^\195[\160-\190]", UPPER))
    end))
end

return Names
