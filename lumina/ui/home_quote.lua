-- lumina/ui/home_quote.lua — Lumina
-- The Highlight card: a view of the top of Home (Settings > Home > Top of Home), off by default.
-- A sentence the reader highlighted, one a day (data/daily_highlight.lua), as on the page of a
-- book: a big quotation mark, the text in the serif of the titles and, small, where it is from.
--
--      “   It was one of those March days when the
--          sun shines hot and the wind blows cold.
--          Great Expectations  ·  Charles Dickens
--
-- Settings > Home > Top of Home > Highlight of the day can change it ("quote_look"): the cover of the book
-- "beside" the sentence, or the same card in "black" (home.lua paints it).
--
-- With no highlight to show the view is left out (home.lua). Tapping it opens the annotations of
-- the book.
--
-- HomeQuote.build{ w, h, clear, pager_w, highlight } returns the widget; `clear`: how much at the
-- top is taken by the marks of the views, at the right, and `pager_w` how wide they are.

local Blitbuffer      = require("ffi/blitbuffer")
local Geom            = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local OverlapGroup    = require("ui/widget/overlapgroup")
local TextBoxWidget   = require("ui/widget/textboxwidget")
local TextWidget      = require("ui/widget/textwidget")
local VerticalGroup   = require("ui/widget/verticalgroup")
local LuminaPrefs     = require("lumina.data.prefs")
local LuminaWidgets   = require("lumina.ui.widgets")
local Rounded         = require("lumina.ui.rounded")
local Kit             = require("lumina.ui.home_kit")
local Fresh           = require("lumina.ui.home_fresh")

local U = Kit.U
local PANEL = Kit.PANEL

local HomeQuote = {}

function HomeQuote.signature()
    local h = require("lumina.data.daily_highlight").pick()
    return h and (h.file .. "|" .. h.text) or ""
end

-- "Title  ·  Author", cut at the end when it is too long; the author under the title when `stacked`.
local function source(file, max_w, stacked)
    local ok, meta = pcall(require("lumina.ui.library_shelf").bookMeta, file)
    meta = ok and type(meta) == "table" and meta or {}
    local title = (not meta.pending and meta.title) or (file:match("([^/]+)%.[^%.]+$") or file)
    local author = type(meta.authors) == "table" and meta.authors[1] or nil
    local name = Kit.text(title, 15, { bold = true, max_width = max_w })
    if stacked then return VerticalGroup:new{ align = "left", name, author and Kit.grey(author, 14, max_w) or nil } end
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

-- The sentence at the biggest of the sizes that shows it whole in `room`; at the smallest it is cut.
local function sentence(text, w, room)
    for _i, size in ipairs({ 26, 24, 22, 20, 18, 17, 16, 15 }) do
        local args = {
            text = text, face = LuminaWidgets.titleFace(size), width = w,
            line_height = 0.25, bgcolor = PANEL, alignment = "left",
        }
        local box = TextBoxWidget:new(args)
        if box:getSize().h <= room then return box end
        box:free()
        if size == 15 then
            args.height, args.height_adjust, args.height_overflow_show_ellipsis = room, true, true
            return TextBoxWidget:new(args)
        end
    end
end

-- With a big quotation mark (the black card too: home.lua turns its greys around).
local function withMark(o)
    local W, H = o.w, o.h
    local narrow = W < U(330)      -- two cards side by side
    local mark = TextWidget:new{
        text = "\u{201C}", face = LuminaWidgets.titleFace(narrow and 48 or 72), fgcolor = Blitbuffer.COLOR_DARK_GRAY,
    }
    local x = mark:getSize().w + U(narrow and 8 or 12)
    local text_w = W - x - U(4)
    local from = source(o.highlight.file, text_w)
    local gap, top = U(8), o.clear or 0
    local room = H - top - gap - from:getSize().h
    local box = sentence(o.highlight.text, text_w, room)
    local box_h = box:getSize().h
    local y = top + math.floor(math.max(0, room - box_h) / 2)

    -- the ink of the mark is at the top of its line: it is put level with the first line
    mark.overlap_offset = { 0, y - math.floor(mark:getSize().h * 0.22) }
    box.overlap_offset = { x, y }
    from.overlap_offset = { x, y + box_h + gap }
    return OverlapGroup:new{ dimen = Geom:new{ w = W, h = H }, mark, box, from }
end

-- (a sentence that starts with one of these has its own marks)
local OPENS = { ['"'] = true, ["\u{201C}"] = true, ["\u{2018}"] = true, ["\u{00AB}"] = true }

-- With the cover of its book: at the left, as tall as the card, or on a narrow one small and under the
-- sentence, with the title and the author beside it.
local function withCover(o)
    local W, H, top = o.w, o.h, o.clear or 0
    local file, text = o.highlight.file, o.highlight.text
    if not OPENS[text:match("^[%z\1-\127\194-\244][\128-\191]*")] then text = "\u{201C}" .. text .. "\u{201D}" end
    local under = W < U(330) and H >= U(130)
    local cover_w = under and U(40) or math.floor(math.min(H / 1.5, W * 0.34))
    local cover_h = math.floor(cover_w * 1.5)
    local cw, ch = LuminaWidgets.coverBox(file, cover_w, cover_h)
    cw, ch = math.min(cw, cover_w), math.min(ch, cover_h)
    local cover = Rounded.cover(file, cover_w, cover_h)

    local gap = U(10)
    local x = cw + U(under and 12 or W < U(330) and 14 or 20)
    local from = source(file, W - x, under)
    local foot = under and math.max(ch, from:getSize().h) or from:getSize().h
    local left = under and 0 or x
    local box = sentence(text, W - left, H - top - gap - foot)
    local y = math.max(top, math.floor((H - box:getSize().h - gap - foot) / 2))
    local foot_y = y + box:getSize().h + gap
    box.overlap_offset = { left, y }
    cover.overlap_offset = { 0, under and foot_y or math.floor((H - ch) / 2) }
    from.overlap_offset = { x, foot_y + math.floor((foot - from:getSize().h) / 2) }
    return OverlapGroup:new{ dimen = Geom:new{ w = W, h = H }, cover, box, from }
end

function HomeQuote.build(o)
    if Fresh.on() then return Fresh.quote(o) end
    -- On a very low card (the screen held sideways) the marks of the views go beside the sentence, not over it:
    -- that is one more line.
    if o.pager_w and o.h < U(100) and o.w > U(420) then
        o = { w = o.w - o.pager_w - U(12), h = o.h, highlight = o.highlight }
    end
    return (LuminaPrefs.choice("quote_look") == "beside" and withCover or withMark)(o)
end

return HomeQuote
