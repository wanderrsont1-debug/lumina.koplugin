-- lumina/ui/volume_title.lua — Lumina
-- A title that does not fit is cut before its number, not after it: else the volumes of a series all look the same.
--
--   "Spy x Family: a made up family, Vol. 3"   ->   "Spy x Family: a made up… Vol. 3"
--
--   VolumeTitle.split(title)              what comes before the number, and the number as the title writes it ("Vol. 3", "9"),
--                                         with "…" after it when the title goes on; nil when it has none
--   VolumeTitle.fit(title, fits, words)   the title, or the longest cut of it for which fits(text) is true. words: only whole
--                                         ones. A title with no number comes back as it is, for the widget to cut its end
--   VolumeTitle.line(title, face, w, bold)      the same for one line of a TextWidget, w px wide
--   VolumeTitle.box(title, face, w, lines, side)      a bold TextBoxWidget of up to that many lines, no taller than the ones it
--                                         has. side: where they start or end, "left" (the usual one) or "right"
--   VolumeTitle.SPREAD                    how far apart its lines are (its line_height)

local Blitbuffer    = require("ffi/blitbuffer")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TextWidget    = require("ui/widget/textwidget")
local Names         = require("lumina.data.names")
local Pictures      = require("lumina.ui.pictures")

local ceil = math.ceil

local VolumeTitle = { SPREAD = 0.1 }

local WORDS = {}
for word in ("volume vol v tomo tome livro libro book parte part número numero nº n° no num"):gmatch("%S+") do WORDS[word] = true end
local MARKS = { " ", ",", ":", ";", "-", "(", "[", "#", ".", "\u{2013}", "\u{2014}", "\u{00B7}" }
local MORE = "\u{2026}"

-- Without the spaces and the marks at its end.
local function trimmed(s)
    local again = true
    while again do
        again = false
        for _i, mark in ipairs(MARKS) do
            if s ~= "" and s:sub(-#mark) == mark then s, again = s:sub(1, -#mark - 1), true end
        end
    end
    return s
end

function VolumeTitle.split(title)
    local body = title:gsub("[%s%)%]]+$", "")
    local before, number = body:match("^(.-)(%d+%.?%d*)$")
    if before then
        local head, word, gap = before:match("^(.-)([^%s%.,:;%-%(%[#%d]+)(%.?%s*)$")
        if word and WORDS[Names.lower(word)] and (head == "" or head:find("[%s,:;%-%(%[]$")) then
            head = trimmed(head)
            if head ~= "" then return head, word .. gap .. number end
        elseif before:find("[%s#]$") then
            head = trimmed(before)
            if head ~= "" then return head, number end
        end
        return nil
    end
    local at = 1
    while true do      -- "Title, Vol. 3: what it is about"
        local from, to, word = title:find("%f[%a](%a+)%.?%s*%d+", at)
        if not from then return nil end
        if #word > 2 and WORDS[word:lower()] then
            local head = trimmed(title:sub(1, from - 1))
            if head ~= "" then return head, title:sub(from, to) .. MORE end
        end
        at = to + 1
    end
end

function VolumeTitle.fit(title, fits, words)
    local head, tail = VolumeTitle.split(title)
    if not head or fits(title) then return title end
    local pieces = {}
    for piece in head:gmatch(words and "%S+%s*" or "[%z\1-\127\194-\244][\128-\191]*") do pieces[#pieces + 1] = piece end
    local function cut(n) return trimmed(table.concat(pieces, "", 1, n)) .. MORE .. " " .. tail end
    local low, high = 0, #pieces
    while low < high do      -- the most pieces that fit
        local mid = ceil((low + high) / 2)
        if fits(cut(mid)) then low = mid else high = mid - 1 end
    end
    -- (little more than the number would be left: without its word there is room for a few letters more)
    local number = low < 7 and not words and tail:match("%s(%d+%.?%d*)$")
    if number and #pieces > low then
        tail = number
        low, high = low, #pieces
        while low < high do
            local mid = ceil((low + high) / 2)
            if fits(cut(mid)) then low = mid else high = mid - 1 end
        end
    end
    if low > 0 then return cut(low) end
    return words and VolumeTitle.fit(title, fits) or title      -- (the first word is already too long: part of it, then)
end

-- The same titles are cut again each time a page is drawn: what came out is kept, by face.
local kept, count = setmetatable({}, { __mode = "k" }), 0
local MOST = 400
local function remember(face, key, make)
    local list = kept[face]
    if not list then
        list = {}
        kept[face] = list
    end
    if not list[key] then
        if count >= MOST then
            kept, count, list = setmetatable({}, { __mode = "k" }), 0, {}
            kept[face] = list
        end
        list[key], count = make(), count + 1
    end
    return list[key]
end

function VolumeTitle.line(title, face, w, bold)
    return remember(face, table.concat({ "line", w, tostring(bold), title }, "|"), function()
        return VolumeTitle.fit(title, function(str)
            local t = TextWidget:new{ text = str, face = face, bold = bold }
            local wide = t:getSize().w
            t:free()
            return wide <= w
        end)
    end)
end

-- "Vol." and its number on the same line, when the title ends with them. (It never takes one line more: when they were
-- apart, the number was alone on the last one.)
local function together(title)
    local _head, tail = VolumeTitle.split(title)
    if not tail or title:sub(-#tail) ~= tail then return title end
    return title:sub(1, -#tail - 1) .. tail:gsub(" ", "\u{00A0}")
end

function VolumeTitle.box(title, face, w, lines, side)
    local one = ceil((1 + VolumeTitle.SPREAD) * face.size)
    local function box(str, tall)
        return TextBoxWidget:new{
            text = str, face = face, bold = true, width = w, alignment = side or "left", line_height = VolumeTitle.SPREAD,
            bgcolor = Blitbuffer.Color8(Pictures.paper()),
            height = tall * one + 1, height_adjust = true, height_overflow_show_ellipsis = true,
        }
    end
    -- (in one line half a word is better than none: with whole ones little more than the number would be left)
    local str = remember(face, table.concat({ "box", w, lines, title }, "|"), function()
        return VolumeTitle.fit(title, function(s)
            local t = box(s, 1)
            local n = #t.vertical_string_list
            t:free()
            return n <= lines
        end, lines > 1)
    end)
    return box(together(str), lines)
end

return VolumeTitle
