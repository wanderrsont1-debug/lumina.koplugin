-- Run from the plugin folder: luajit tests/locales_test.lua
-- The translations (locales/*.po): every text of the screen is in both files, no file keeps one that nothing shows any more, and a
-- translation has the same %d and %s as its text (string.format would fail with another one).
local FILES = { "locales/pt_BR.po", "locales/es.po" }
-- Names that are the same in every language, and texts KOReader has translated already (i18n.lua asks it for those)
local SAME = { "Google Books", "Open Library", "Apple Books", "KOReader" }
local KOREADERS = { "File browser", "Navigation", "Screen and lights", "Reader", "Menu search",
    "Reflowable documents (epub, fb2, txt…)", "Fixed layout documents (pdf, djvu, pics…)" }

local ESCAPES = { n = "\n", t = "\t", r = "\r" }
local function plain(s)
    return (s:gsub("\\u{(%x+)}", function(hex)
        local n = tonumber(hex, 16)
        if n < 0x80 then return string.char(n) end
        if n < 0x800 then return string.char(0xC0 + math.floor(n / 64), 0x80 + n % 64) end
        return string.char(0xE0 + math.floor(n / 4096), 0x80 + math.floor(n / 64) % 64, 0x80 + n % 64)
    end):gsub("\\(.)", function(c) return ESCAPES[c] or c end))
end

-- The texts of a file of code: all of them, and the ones that are translated. "a" .. "b" is one text.
local function texts(code, all, shown, name)
    local at, last, joined, open = 1, nil, false, false      -- open: this text is inside _( )
    local function close(translated)
        if last then all[last] = true if translated then shown[last] = name end end
        last, open = nil, false
    end
    while at <= #code do
        local c = code:sub(at, at)
        local quote_end, value
        if code:find("^%-%-", at) then
            local _s, e = code:find(code:find("^%-%-%[%[", at) and "]]" or "\n", at, true)
            at = (e or #code) + 1
        elseif c == '"' or c == "'" then
            quote_end = at + 1
            while code:sub(quote_end, quote_end) ~= c do quote_end = quote_end + (code:sub(quote_end, quote_end) == "\\" and 2 or 1) end
            value = plain(code:sub(at + 1, quote_end - 1))
        elseif code:find("^%[%[", at) then
            local s, e = code:find("]]", at, true)
            quote_end, value = e, code:sub(at + 2, s - 1)
        elseif c:find("%s") then at = at + 1
        elseif last and code:find("^%.%.[^.]", at) then joined, at = true, at + 2
        else
            close(open and c == ")")
            joined, at = false, at + 1
        end
        if value then
            if last and joined then last = last .. value
            else
                close(false)
                local before = code:sub(math.max(1, at - 40), at - 1)
                last, open = value, before:find("[^%w_.:]_%(%s*$") ~= nil or before:find('i18n"%)%(%s*$') ~= nil or before:find("[^%w_]gettext%(%s*$") ~= nil
            end
            joined, at = false, quote_end + 1
        end
    end
    close(false)
end

local all, shown = {}, {}
do      -- (the reader itself first: what it does with a text in two pieces, a comment and a plain text)
    local a, s = {}, {}
    texts('x = _("one " ..\n  "two") -- _("no")\ny = "three" z = _(\'fo\\"ur\') w = _([[five]]) v = f_("six") u = _("se\\u{2026}")', a, s, "x")
    assert(s["one two"] and s['fo"ur'] and s["five"] and s["se…"] and a["three"] and a["six"])
    assert(not s["three"] and not s["six"] and not a["no"] and not a["one "])
end
local names = io.popen("find lumina main.lua _meta.lua -name '*.lua' -not -path '*/quotes/*' -not -path '*/vendor/*'")
for name in names:lines() do
    local f = assert(io.open(name))
    texts(f:read("*a") .. "\n", all, shown, name)
    f:close()
end
names:close()
local count = 0
for _text in pairs(shown) do count = count + 1 end
assert(count > 1000, "the texts of the code were not found: " .. count)

local without = {}
for _i, list in ipairs({ SAME, KOREADERS }) do for _j, text in ipairs(list) do without[text] = true end end

local wrong = {}
local function bad(...) wrong[#wrong + 1] = table.concat({ ... }, "  ") end
for _i, path in ipairs(FILES) do
    local have, id, str, field = {}, nil, nil, nil
    local function flush()
        if id and id ~= "" then
            if have[id] then bad(path, "is there twice:", id) end
            have[id] = true
            if not all[id] then bad(path, "nothing shows it:", id) end
            if str == "" then bad(path, "has no translation:", id) end
            local function marks(s) local out = {} for m in s:gsub("%%%%", ""):gmatch("%%[%d.]*[a-z]") do out[#out + 1] = m end return table.concat(out, " ") end
            if shown[id] and marks(id) ~= marks(str) then bad(path, "other % in the translation:", id) end
        end
        id, str = nil, nil
    end
    for line in io.lines(path) do
        local what, text = line:match('^(msg%a+) "(.*)"$')
        if what == "msgid" then flush() id, field = plain(text), "id"
        elseif what == "msgstr" then str, field = plain(text), "str"
        else
            text = line:match('^"(.*)"$')
            if text and field == "id" then id = id .. plain(text) elseif text and field == "str" then str = str .. plain(text) end
        end
    end
    flush()
    for text, name in pairs(shown) do
        if text ~= "" and not have[text] and not without[text] then bad(path, "is not there:", text, "(" .. name .. ")") end
    end
end
table.sort(wrong)
assert(#wrong == 0, "\n" .. table.concat(wrong, "\n"))
print("ok")
