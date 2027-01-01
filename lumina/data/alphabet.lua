-- lumina/data/alphabet.lua — Lumina
-- Names in alphabetical order, the way a reader expects it: accents and capitals do
-- not count ("Água" goes with the A's, not after the Z), and neither do quotes or
-- dashes at the start.
--
--   Alphabet.key(name)      what to compare when sorting
--   Alphabet.fileKey(path)  the same for a file: by its name, and only then by its extension
--   Alphabet.initial(name)  the letter it is filed under: "A".."Z", "#" for a number, or
--                           the first character of a name in another alphabet

local Alphabet = {}

local PLAIN = {}
for plain, list in pairs{
    a = "á à â ã ä å ā ă ą Á À Â Ã Ä Å Ā Ă Ą", c = "ç ć č Ç Ć Č", d = "ď đ Ď Đ",
    e = "é è ê ë ē ė ę ě É È Ê Ë Ē Ė Ę Ě", g = "ğ Ğ", i = "í ì î ï ī į ı Í Ì Î Ï Ī Į İ",
    l = "ł Ł", n = "ñ ń ň Ñ Ń Ň", o = "ó ò ô õ ö ø ō ő Ó Ò Ô Õ Ö Ø Ō Ő", r = "ř Ř",
    s = "ś š ş Ś Š Ş", t = "ť ţ Ť Ţ", u = "ú ù û ü ū ů ű ų Ú Ù Û Ü Ū Ů Ű Ų",
    y = "ý ÿ Ý Ÿ", z = "ź ż ž Ź Ż Ž", ae = "æ Æ", oe = "œ Œ", ss = "ß",
} do
    for char in list:gmatch("%S+") do PLAIN[char] = plain end
end

local memo, memo_n = {}, 0

function Alphabet.key(name)
    name = tostring(name or "")
    local key = memo[name]
    if key then return key end
    key = name:gsub("[\195-\197][\128-\191]", PLAIN):lower()
    -- what stands before the first letter or number: spaces, ASCII signs, « ¡ ¿ and
    -- the typographic quotes and dashes
    local rest = key
    while true do
        local cut = rest:match("^[%s%p]+()") or rest:match("^\194[\161\171\187\191]()") or rest:match("^\226\128[\144-\191]()")
        if not cut then break end
        rest = rest:sub(cut)
    end
    if rest ~= "" then key = rest end
    if memo_n > 5000 then memo, memo_n = {}, 0 end
    memo[name], memo_n = key, memo_n + 1
    return key
end

-- (with the extension as one more part of the name, "Dune Messiah.epub" went before "Dune.epub": a space goes before a dot)
function Alphabet.fileKey(path)
    local name = tostring(path or ""):match("[^/]*$")
    local base, ext = name:match("^(.+)%.([^%.]+)$")
    return Alphabet.key(base or name) .. "\0" .. (ext or ""):lower()
end

function Alphabet.initial(name)
    local key = Alphabet.key(name)
    local c = key:sub(1, 1)
    if c:match("%a") then return c:upper() end
    -- (226: what is left of the signs, like "…" or "™")
    if c == "" or c:byte() < 128 or c:byte() == 226 then return "#" end
    local char = key:match("^[\194-\244][\128-\191]*") or "#"
    local ok, upper = pcall(function() return require("ffi/utf8proc").uppercase_dumb(char) end)
    return ok and type(upper) == "string" and upper ~= "" and upper or char
end

return Alphabet
