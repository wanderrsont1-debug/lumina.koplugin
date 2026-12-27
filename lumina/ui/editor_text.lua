-- lumina/ui/editor_text.lua — Lumina
-- What the text editor of the window of a book (book_editor.lua) does with a text: its lines, where the caret is, the
-- pills of the genres. It draws nothing (only measures).
--
--   EditorText.wrap(text, face, max_w, cache)   -> lines, starts (the byte each one starts at)
--   EditorText.measure(cache, face, s)          the width of a piece of text, remembered in `cache`
--   EditorText.previous(s, pos)                 where the character that ends at byte `pos` begins
--   EditorText.lineAtCaret(st), text(st), texts(st), signature(st), commitChip(st)      st: what the editor holds:
--       value, pos (the caret, a byte offset), max, chips (a list, or nil), num = { value } or nil
--   EditorText.trim(s), ulen(s) (characters, not bytes), cut(s, n), cleanLines(s)

local TextWidget = require("ui/widget/textwidget")
local Names      = require("lumina.data.names")

local EditorText = {}

local function trim(s) return (s:match("^%s*(.-)%s*$")) end
local function ulen(s) return #(s:gsub("[\128-\191]", "")) end
EditorText.trim, EditorText.ulen = trim, ulen

-- Width of a piece of text, remembered: wrapping asks for the same lines
-- again after every key, and only the end of the text is new.
function EditorText.measure(cache, face, s)
    if s == "" then return 0 end
    local w = cache[s]
    if not w then
        local t = TextWidget:new{ text = s, face = face }
        w = t:getSize().w
        t:free()
        cache[s] = w
    end
    return w
end

-- A word wider than a whole line, cut into pieces that fit.
function EditorText.breakWord(word, face, max_w, cache)
    local pieces, piece = {}, ""
    for c in word:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        if piece ~= "" and EditorText.measure(cache, face, piece .. c) > max_w then
            pieces[#pieces + 1] = piece
            piece = c
        else
            piece = piece .. c
        end
    end
    if piece ~= "" then pieces[#pieces + 1] = piece end
    return pieces
end

-- The text as lines no wider than max_w: a new line where the text has one,
-- and a break at a space where a line is full. Returns the lines and, for
-- each, the byte offset in the text where it starts (the caret is a byte
-- offset too, which is how it is drawn and how a tap finds it).
function EditorText.wrap(text, face, max_w, cache)
    local lines, starts = {}, {}
    local pstart = 0
    for para in (text .. "\n"):gmatch("(.-)\n") do
        local cur = pstart
        local line = ""
        local function push(l)
            lines[#lines + 1] = l
            starts[#starts + 1] = cur
            cur = cur + #l
        end
        for tok in para:gmatch("%s*%S+%s*") do
            local cand = line .. tok
            if line == "" or EditorText.measure(cache, face, (cand:gsub("%s+$", ""))) <= max_w then
                line = cand
            else
                push(line)
                line = tok
            end
            if EditorText.measure(cache, face, (line:gsub("%s+$", ""))) > max_w then
                local pieces = EditorText.breakWord(line, face, max_w, cache)
                for i = 1, #pieces - 1 do push(pieces[i]) end
                line = pieces[#pieces] or ""
            end
        end
        push(line)
        pstart = pstart + #para + 1
    end
    return lines, starts
end

-- Where the character that ends at byte `pos` begins (UTF-8).
function EditorText.previous(s, pos)
    local i = pos
    while i > 1 do
        local b = s:byte(i)
        if b < 0x80 or b >= 0xC0 then break end
        i = i - 1
    end
    return i
end

-- The line the caret is on: its text and the byte range it covers (a text
-- of several lines is how authors are written, one to a line).
function EditorText.lineAtCaret(st)
    local pos = math.max(0, math.min(st.pos or #st.value, #st.value))
    local before = st.value:sub(1, pos)
    local ls = before:match(".*\n()") or 1
    local nl = st.value:find("\n", pos + 1, true)
    local le = nl and (nl - 1) or #st.value
    return st.value:sub(ls, le), ls, le
end

-- What the editor holds as one text: the text itself, or for keywords the
-- pills (and the word being typed) joined with commas.
function EditorText.text(st)
    if not st.chips then return trim(st.value) end
    local list = {}
    local seen = {}
    for _i, c in ipairs(st.chips) do
        list[#list + 1] = c
        seen[Names.lower(c)] = true
    end
    local pending = trim((st.value:gsub("%s+", " ")))
    if pending ~= "" and not seen[Names.lower(pending)] then list[#list + 1] = pending end
    return table.concat(list, ", ")
end

-- The word being typed becomes a pill (unless it is there already).
function EditorText.commitChip(st)
    local word = trim((st.value:gsub("%s+", " ")))
    st.value, st.pos = "", 0
    if word == "" then return end
    local lower = Names.lower(word)
    for _i, c in ipairs(st.chips) do
        if Names.lower(c) == lower then return end
    end
    if ulen(table.concat(st.chips, ", ")) + ulen(word) + 2 > st.max then return end
    st.chips[#st.chips + 1] = word
end

-- With a number beside the text (the series) the editor holds two texts: the
-- name and the number. Without one, just the text.
function EditorText.texts(st)
    if not st.num then return EditorText.text(st) end
    return EditorText.text(st), trim(st.num.value)
end

-- Both texts as one, to tell whether anything changed.
function EditorText.signature(st)
    local text, number = EditorText.texts(st)
    if number then return text .. "\n" .. number end
    return text
end

-- The first n characters of a text (whole UTF-8 characters), and whether it was cut.
function EditorText.cut(text, n)
    if ulen(text) <= n then return text, false end
    local out, count = {}, 0
    for c in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        count = count + 1
        if count > n then break end
        out[#out + 1] = c
    end
    return table.concat(out), true
end

-- One line per author, no empty ones.
function EditorText.cleanLines(text)
    local out = {}
    for line in (text .. "\n"):gmatch("(.-)\n") do
        line = trim(line)
        if line ~= "" then out[#out + 1] = line end
    end
    return table.concat(out, "\n")
end

return EditorText
