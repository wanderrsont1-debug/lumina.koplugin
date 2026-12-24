-- lumina/ui/home_quote.lua — Lumina
-- The Highlight card: a view of the top of Home (Settings > Home > Top of Home), off by default.
-- A sentence the reader highlighted, one a day (data/daily_highlight.lua), as on the page of a
-- book: a big quotation mark, the text in the serif of the titles and, small, where it is from.
--
--      “   It was one of those March days when the
--          sun shines hot and the wind blows cold.
--          Great Expectations  ·  Charles Dickens
--
-- With no highlight to show the view is left out (home.lua). Tapping it opens the annotations of
-- the book.
--
-- HomeQuote.build{ w, h, clear, highlight } returns the widget (w x h); `clear`: how much at the
-- top is taken by the marks of the views, at the right.

local Blitbuffer      = require("ffi/blitbuffer")
local Geom            = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local OverlapGroup    = require("ui/widget/overlapgroup")
local TextBoxWidget   = require("ui/widget/textboxwidget")
local TextWidget      = require("ui/widget/textwidget")
local LuminaWidgets   = require("lumina.ui.widgets")
local Kit             = require("lumina.ui.home_kit")

local U = Kit.U
local PANEL = Kit.PANEL

local HomeQuote = {}

function HomeQuote.signature()
    local h = require("lumina.data.daily_highlight").pick()
    return h and (h.file .. "|" .. h.text) or ""
end

-- "Title  ·  Author", cut at the end when it is too long.
local function source(file, max_w)
    local ok, meta = pcall(require("lumina.ui.library_shelf").bookMeta, file)
    meta = ok and type(meta) == "table" and meta or {}
    local title = (not meta.pending and meta.title) or (file:match("([^/]+)%.[^%.]+$") or file)
    local author = type(meta.authors) == "table" and meta.authors[1] or nil
    local name = Kit.text(title, 15, { bold = true, max_width = max_w })
    local left = max_w - name:getSize().w
    if not author or left < U(60) then return name end
    return HorizontalGroup:new{ align = "center", name, Kit.grey("  ·  " .. author, 15, left) }
end

-- The sentence alone in two lines, for the top of Home in one line (home_strip.lua).
function HomeQuote.line(w, _h, highlight)
    local probe = TextBoxWidget:new{ text = "A\nA", face = LuminaWidgets.titleFace(15), width = w }
    local max_h = probe:getSize().h
    probe:free()
    local args = { text = highlight.text, face = LuminaWidgets.titleFace(15), width = w, bgcolor = PANEL }
    local box = TextBoxWidget:new(args)
    if box:getSize().h <= max_h then return box end
    box:free()
    args.height, args.height_overflow_show_ellipsis = max_h, true
    return TextBoxWidget:new(args)
end

function HomeQuote.build(o)
    local W, H = o.w, o.h
    local narrow = W < U(330)      -- two cards side by side
    local mark = TextWidget:new{
        text = "\u{201C}", face = LuminaWidgets.titleFace(narrow and 48 or 72), fgcolor = Blitbuffer.COLOR_DARK_GRAY,
    }
    local mark_w = mark:getSize().w
    local x = mark_w + U(narrow and 8 or 12)
    local text_w = W - x - U(4)
    local from = source(o.highlight.file, text_w)
    local from_h = from:getSize().h
    local gap = U(8)
    local top = o.clear or 0
    local room = H - top - gap - from_h

    -- the biggest size that shows it whole; at the smallest it is cut
    local box
    local sizes = { 26, 24, 22, 20, 18, 17, 16, 15 }
    for i, size in ipairs(sizes) do
        local args = {
            text = o.highlight.text, face = LuminaWidgets.titleFace(size), width = text_w,
            line_height = 0.25, bgcolor = PANEL, alignment = "left",
        }
        box = TextBoxWidget:new(args)
        if box:getSize().h <= room then break end
        box:free()
        if i == #sizes then
            args.height, args.height_adjust, args.height_overflow_show_ellipsis = room, true, true
            box = TextBoxWidget:new(args)
        end
    end
    local box_h = box:getSize().h
    local y = top + math.floor(math.max(0, room - box_h) / 2)

    -- the ink of the mark is at the top of its line: it is put level with the first line
    mark.overlap_offset = { 0, y - math.floor(mark:getSize().h * 0.22) }
    box.overlap_offset = { x, y }
    from.overlap_offset = { x, y + box_h + gap }
    return OverlapGroup:new{ dimen = Geom:new{ w = W, h = H }, mark, box, from }
end

return HomeQuote
