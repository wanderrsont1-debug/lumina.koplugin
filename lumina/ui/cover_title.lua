-- lumina/ui/cover_title.lua — Lumina
-- The title of a book on a black strip at the foot of its cover, in a grid (Settings > Books and covers > Titles on the covers; off
-- by default). It is only for the tabs whose books are not in groups, and it takes nothing from the size of the covers nor
-- from what is between them: it is drawn over the picture, inside its outline and its corners.
--
--   ┌──────────┐
--   │  cover   │
--   │          │
--   ├──────────┤   a white line, as the one of the foot of a group (group_foot.lua)
--   │ Title    │   white on black, by day and at night, whatever was chosen for the groups
--   └──────────┘
--
-- All the strips of a page are as tall: a short title is in the middle, a long one gets smaller and then has two lines. What does not
-- fit even so is cut with "…", before the number of its volume (volume_title.lua).
--
--   CoverTitle.height(w, h)            how tall the strip of a cover w x h is; 0 on one too small to read anything
--   CoverTitle.picture(title, w, h)    the strip, a Blitbuffer that is kept (ui/pictures.lua), or nil

local Blitbuffer    = require("ffi/blitbuffer")
local Device        = require("device")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TextWidget    = require("ui/widget/textwidget")
local LuminaWidgets = require("lumina.ui.widgets")
local Pictures      = require("lumina.ui.pictures")
local VolumeTitle   = require("lumina.ui.volume_title")

local Screen = Device.screen
local BLACK, WHITE = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
local function U(n) return Screen:scaleBySize(n) end

local EDGE, PAD, OVER, UNDER = 2, 7, 4, 5    -- dp: the line over it, its sides, and what is over and under the text
local LARGEST, SMALLEST, LEAST = 13, 10, 8   -- sizes of the letters; LEAST: only for a word that is too long for its line
local WIDE, MOST = 48, 0.24                  -- dp: on a narrower cover there is none; and the most it takes of a cover with two lines

local CoverTitle = {}

local function lineHeight(face) return ceil(1.04 * face.size) end

-- How tall it is and how many lines there is room for.
local function measure(w, h)
    if w < U(WIDE) then return 0, 0 end
    local one = lineHeight(LuminaWidgets.titleFace(SMALLEST))
    local tall = U(EDGE) + U(OVER) + 2 * one + U(UNDER)
    if tall <= h * MOST then return tall, 2 end
    return tall - one, 1
end

function CoverTitle.height(w, h) return (measure(w, h)) end

local function textWidth(text, face)
    local t = TextWidget:new{ text = text, face = face, bold = true }
    local w = t:getSize().w
    t:free()
    return w
end

local function box(text, face, w, most)
    local one = lineHeight(face)
    return TextBoxWidget:new{
        text = text, face = face, bold = true, width = w, line_height = 0.02, fgcolor = WHITE, bgcolor = BLACK, alignment = "left",
        height = most and most * one + U(1) or nil, height_adjust = most and true or nil, height_overflow_show_ellipsis = most and true or nil,
    }
end

local function linesOf(text, face, w)
    local t = box(text, face, w)
    local n = #t.vertical_string_list
    t:free()
    return n
end

-- The title with whole words only, as many as fit, and the number of its volume at the end. No small word is left alone before the
-- "…" ("A story of…"). nil when not even the first word fits.
local function cut(title, face, w, lines)
    local head, tail = VolumeTitle.split(title)
    local words = {}
    for word in (head or title):gmatch("%S+") do words[#words + 1] = word end
    local most = tail and #words or #words - 1
    for n = most, 1, -1 do
        local last = n
        while last > 1 and #words[last]:gsub("[\128-\191]", "") <= 2 do last = last - 1 end
        local text = table.concat(words, " ", 1, last):gsub("[%s,:;%.%-%(]+$", "") .. "\u{2026}" .. (tail and " " .. tail:gsub(" ", "\u{00A0}") or "")
        if linesOf(text, face, w) <= lines then return text end
    end
end

-- The text in its largest letters that fit, in up to that many lines.
local function fitted(title, w, lines)
    for size = LARGEST, SMALLEST, -1 do
        local face = LuminaWidgets.titleFace(size)
        if textWidth(title, face) <= w - U(2) then return box(title, face, w, 1) end      -- (a text box needs a little more)
    end
    local size, longest = SMALLEST, 0
    for word in title:gmatch("%S+") do longest = max(longest, textWidth(word, LuminaWidgets.titleFace(size))) end
    while size > LEAST and longest > w - U(2) do      -- (a very long word is not cut in two)
        longest = longest * (size - 1) / size
        size = size - 1
    end
    local face = LuminaWidgets.titleFace(size)
    if linesOf(title, face, w) > lines then title = cut(title, face, w, lines) or title end
    return box(title, face, w, lines)
end

function CoverTitle.picture(title, w, h)
    title = type(title) == "string" and title:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "") or ""
    local tall, lines = measure(w, h)
    if title == "" or tall == 0 then return nil end
    return Pictures.get(table.concat({ "cover title", w, tall, U(100), title }, "|"), nil, function()
        local bb = Pictures.canvas(w, tall, 0x00)
        local line, pad = U(EDGE), min(U(PAD), floor(w * 0.08))
        bb:paintRect(0, 0, w, line, WHITE)
        local text = fitted(title, w - 2 * pad, lines)
        text:paintTo(bb, pad, line + max(0, floor((tall - line - U(1) - text:getTextHeight()) / 2)))
        text:free()
        if Screen.night_mode then bb:invertRect(0, 0, w, tall) end      -- (the screen shows all of it inverted: black at night too)
        return bb
    end)
end

return CoverTitle
