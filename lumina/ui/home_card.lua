-- lumina/ui/home_card.lua — Lumina
-- What the new drawings of the cards at the top of Home share (home_fresh.lua, home_finish.lua, home_year.lua,
-- home_next.lua, home_series.lua, home_month.lua and home_streak.lua): one order for all of them, so two cards side by side are level.
--
--   what it is about           a detail
--        the thing that matters
--   something more           and another
--
--   local p = Card.page(o)            o: { w, h, pager_w }. pager_w: the marks of the views are at the top right corner
--   p:head(text, detail)              the first line; detail: a text or a widget
--   p:foot(left, right, strong)       the last one (strong: the left one in bold). Left out when there is no height for it:
--                                     true when it is there
--   p.top, p.bottom                   what is free between them
--   p:put(widget, x, y), p:right(widget, x, y), p:middle(widget, cx, cy)      -> the size of it
--   p:picture(x, y, w, h, draw)       see smooth.lua
--   p:part(x, w)                      the same page from x on, with a head and a foot of its own
--   p:done()                          the widget
--   Card.wide(o)                      is it so wide that things go side by side?
--   Card.broad(o)                     and with a lot to say on both sides? (Not a pair of them on a screen lying down)
--   Card.quiet(text, size, max_w), Card.strong(text, size, max_w), Card.serif(text, size, max_w)
--   Card.title(text, sizes, w, h, air)    the title of a book in the first of `sizes` that fits; cut when none does
--   Card.mini(p, file, part, x, y, w, h, bar, under)    a small cover on `p` (a page or a sheet), with how much was read under it
--   Card.book(o)                      a card about a book: see there
--
-- A card beside another one is drawn on the whole of its grey block, up to the edges, each thing at its place:
--   local s = Card.sheet(o)           o.edge: { x, y, w, h }, how far the edges of the block are from the inside, and its size
--   s.w, s.h                          the size of the block; everything below is counted from its top left corner
--   s.n(v)                            a length of the drawing in pixels of this one. A drawing is made on a block of 265 x 198 or,
--                                     with o.size (see home_slots.lua), "small": 265 x 100, "tall": 173 x 211
--   s.y(v)                            how far down that is, with what a taller block has to spare over and under the drawing
--   s:text(text, size, x, y, o)       standing on the line y. o: bold, title (in the letters of the titles), color, max_w,
--                                     sizes (smaller ones, for when it is too wide), align ("right", "middle": x is there),
--                                     whole (nothing in place of a text that would be cut). -> its width
--   s:lines(text, size, x, y, w, o)   in as many lines as it takes, from y down (o.up: its foot is there); o.bold. -> its height
--   s:title(text, sizes, x, y, w, h)  the title of a book in the first of `sizes` that fits; cut at the last one
--   s:figures(text, size, x, y, max_w)    "3 h 6 min", "42%": the numbers big, what goes with them half as big. -> width
--   s:bar(x, y, w, part)              how much was read, 0 to 1
--   s:cover(file, w)                  the cover fills the left of the block, and its shadow falls on the rest of it
--   s:icon(name, x, y)                before a text of 14 that stands on y. -> how far to its right the text goes
--   s:put(widget, x, y), s:picture(x, y, w, h, draw), s:done()

local Geom          = require("ui/geometry")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TextWidget    = require("ui/widget/textwidget")
local Blitbuffer    = require("ffi/blitbuffer")
local Canvas        = require("lumina.ui.canvas")
local Kit           = require("lumina.ui.home_kit")
local LuminaWidgets = require("lumina.ui.widgets")
local Rounded       = require("lumina.ui.rounded")
local Smooth        = require("lumina.ui.smooth")

local U = Kit.U
local floor, max, min = math.floor, math.max, math.min

local QUIET = Blitbuffer.Color8(0x44)
local SIZE = 14                       -- of the first and the last line

local Card = {
    TRACK = Kit.TRACK_GREY, BAR = 0xA8, SOFT = 0xBE, BLACK = 0x00,      -- the greys of the drawings
}

function Card.quiet(text, size, max_w) return Kit.text(text, size or SIZE, { secondary = true, color = QUIET, max_width = max_w }) end

function Card.strong(text, size, max_w) return Kit.text(text, size or SIZE, { bold = true, max_width = max_w }) end

function Card.serif(text, size, max_w)
    return TextWidget:new{ text = text, face = LuminaWidgets.titleFace(size), bold = true, max_width = max_w }
end

function Card.wide(o) return o.w >= 2 * o.h or o.w >= U(420) end

function Card.broad(o) return o.w >= U(420) or o.w >= 2 * o.h and o.h < U(130) end

local function lineHeight()
    local t = Card.quiet("Ag")
    local h = t:getSize().h
    t:free()
    return h
end

local Page = {}
Page.__index = Page

function Card.page(o)
    return setmetatable({
        canvas = Canvas.of(o.w, o.h), x = 0, w = o.w, h = o.h, top = 0, bottom = o.h, line = lineHeight(), marks = o.pager_w,
    }, Page)
end

function Page:part(x, w)
    return setmetatable({
        canvas = self.canvas, x = self.x + x, w = w, h = self.h, top = 0, bottom = self.h, line = self.line,
        marks = x + w >= self.w and self.marks or nil,
    }, Page)
end

function Page:done() return self.canvas end

function Page:put(widget, x, y) return self.canvas:put(widget, self.x + x, y) end

function Page:right(widget, x, y) return self:put(widget, x - widget:getSize().w, y) end

function Page:middle(widget, cx, cy)
    local s = widget:getSize()
    return self:put(widget, cx - s.w / 2, cy - s.h / 2)
end

function Page:picture(x, y, w, h, draw) self:put(Smooth.picture(w, h, draw), x, y) end

function Page:head(text, detail)
    local edge = self.w - (self.marks and self.marks + U(10) or 0)
    if type(detail) == "string" then detail = Card.strong(detail) end
    local taken = detail and detail:getSize().w + U(10) or 0
    if taken > edge * 0.7 then      -- (no room for both)
        detail:free()
        detail, taken = nil, 0
    end
    self:put(Card.quiet(text, SIZE, edge - taken), 0, -U(2))
    if detail then self:right(detail, edge, -U(2)) end
    self.top = self.line + U(5)
end

function Page:foot(left, right, strong)
    if self.h - self.top < U(98) or not (left or right) then return false end
    local y = self.h - self.line + U(2)
    local a = left and (strong and Card.strong or Card.quiet)(left, SIZE, self.w)
    local b = right and Card.quiet(right, SIZE, self.w)
    if a then self:put(a, 0, y) end
    if b then
        if a and a:getSize().w + b:getSize().w + U(10) > self.w then b:free() else self:right(b, self.w, y) end
    end
    self.bottom = y - U(7)
    return true
end

-- ── The whole block ──

local Sheet = {}
Sheet.__index = Sheet

local BLOCKS = { small = { 265, 100, 0.6 }, tall = { 173, 211, 0.6 } }      -- its width, its height and the least scale
local BLOCK = { 265, 198, 0.7 }

function Card.sheet(o)
    local edge = o.edge or { x = 0, y = 0, w = o.w, h = o.h }
    local block = BLOCKS[o.size] or BLOCK
    -- (U() rounds up, so it is asked for the whole block and not for each length)
    local scale = max(block[3], min(1.1, edge.w / U(block[1]), edge.h / U(block[2])))
    local unit = scale * U(1000) / 1000
    local over = (edge.h - block[2] * unit) / 2
    return setmetatable({
        canvas = Canvas.of(o.w, o.h), edge = edge, w = edge.w, h = edge.h, scale = scale,
        n = function(v) return floor(v * unit + 0.5) end,
        y = function(v) return floor(over + v * unit + 0.5) end,
    }, Sheet)
end

function Sheet:done() return self.canvas end

function Sheet:put(widget, x, y) return self.canvas:put(widget, x - self.edge.x, y - self.edge.y) end

function Sheet:picture(x, y, w, h, draw) self:put(Smooth.picture(w, h, draw), x, y) end

function Sheet:bar(x, y, w, part)
    self:picture(x, y, w, self.n(4), function(ink)
        ink:rect(0, 0, ink.w, ink.h, Card.TRACK, ink.h / 2)
        if part > 0 then ink:rect(0, 0, max(ink.h, ink.w * min(1, part)), ink.h, Card.BLACK, ink.h / 2) end
    end)
end

function Sheet:cover(file, w)
    self:put(Rounded.shadow(w, self.h, U(16)), 0, 0)
    self:put(LuminaWidgets.makeCover(file, w, self.h, { fill = true, outline = false }), 0, 0)
    local line = LuminaWidgets.outlineWidth()
    if line > 0 then self:put(Kit.edge(line, self.h), w - line, 0) end
end

function Sheet:icon(name, x, y)
    self:put(Kit.icon(name, self.n(18)), x - self.n(2), y - self.n(14))
    return self.n(19)
end

function Sheet:size(size) return max(9, floor(size * self.scale + 0.5)) end

function Sheet:text(text, size, x, y, o)
    o = o or {}
    local sizes = { self:size(size) }
    for _i, s in ipairs(o.sizes or {}) do sizes[#sizes + 1] = self:size(s) end
    local t
    for i, s in ipairs(sizes) do
        local last = i == #sizes
        t = TextWidget:new{
            text = text, face = LuminaWidgets[o.title and "titleFace" or o.bold and "face" or "secondaryFace"](s), bold = o.bold or o.title,
            fgcolor = o.color or not (o.bold or o.title) and QUIET or nil, max_width = last and not o.whole and o.max_w or nil,
        }
        if not o.max_w or t:getSize().w <= o.max_w then break end
        if last and o.whole then t:free() return 0 end
        if not last then t:free() end
    end
    local w = t:getSize().w
    self:put(t, x - (o.align == "right" and w or o.align == "middle" and w / 2 or 0), y - t:getBaseline())
    return w
end

function Sheet:lines(text, size, x, y, w, o)
    local bold = o and o.bold
    local box = TextBoxWidget:new{
        text = text, face = LuminaWidgets[bold and "face" or "secondaryFace"](self:size(size)), bold = bold, width = w,
        fgcolor = not bold and QUIET or nil, bgcolor = Kit.PANEL, line_height = 0.1,
    }
    local h = box:getSize().h
    self:put(box, x, o and o.up and y - h or y)
    return h
end

function Sheet:figures(text, size, x, y, max_w)
    local pieces, at = {}, 1
    while at <= #text do
        local number = text:match("^%d+", at)
        local piece = number or text:match("^[^%d]+", at)
        at = at + #piece
        local word = number or piece:match("^%s*(.-)%s*$")
        if word ~= "" then pieces[#pieces + 1] = { text = word, number = number ~= nil } end
    end
    while true do
        local w = 0
        for i, p in ipairs(pieces) do
            p.widget = TextWidget:new{ text = p.text, face = LuminaWidgets.titleFace(self:size(p.number and size or size / 2)), bold = true }
            p.gap = i > 1 and self.n(size * (p.number and 0.24 or p.text:match("^%p") and 0.03 or 0.08)) or 0
            w = w + p.gap + p.widget:getSize().w
        end
        if w <= max_w or size <= 14 then break end
        for _i, p in ipairs(pieces) do p.widget:free() end
        size = size - 2
    end
    local w = 0
    for _i, p in ipairs(pieces) do
        self:put(p.widget, x + w + p.gap, y - p.widget:getBaseline())
        w = w + p.gap + p.widget:getSize().w
    end
    return w
end

function Card.mini(p, file, part, x, y, w, h, bar, under)
    p:put(Rounded.cover(file, w, h, { fill = true }), x, y)
    p:picture(x, y + h + under, w, bar, function(ink)
        ink:rect(0, 0, ink.w, bar, Card.SOFT, bar / 2)
        if part > 0 then ink:rect(0, 0, max(bar, ink.w * part), bar, Card.BLACK, bar / 2) end
    end)
end

-- ── A book ──

local function widestWord(text, face)
    local widest = 0
    for word in text:gmatch("%S+") do
        local t = TextWidget:new{ text = word, face = face, bold = true }
        widest = max(widest, t:getSize().w)
        t:free()
    end
    return widest
end

-- The title at the first of `sizes` that fits `w` x `h` with no word broken, or nil.
local function title(text, sizes, w, h, air)
    for _i, size in ipairs(sizes) do
        local face = LuminaWidgets.titleFace(size)
        if widestWord(text, face) <= w then
            local box = TextBoxWidget:new{ text = text, face = face, bold = true, width = w, bgcolor = Kit.PANEL, line_height = air }
            if box:getSize().h <= h then return box end
            box:free()
        end
    end
end

-- The same, whatever it takes: cut, small enough to have no word broken when that can be.
local function anyTitle(text, w, h)
    local size = 16
    while size > 12 and widestWord(text, LuminaWidgets.titleFace(size)) > w do size = size - 1 end
    local face = LuminaWidgets.titleFace(size)
    local probe = TextBoxWidget:new{ text = "A", face = face, bold = true, width = w }
    local line = probe:getSize().h
    probe:free()
    return (Kit.title(text, { { size, max(1, floor(h / line)) } }, w))
end

function Card.title(text, sizes, w, h, air) return title(text, sizes, w, h, air) or anyTitle(text, w, h) end

function Sheet:title(text, sizes, x, y, w, h)
    for i, size in ipairs(sizes) do sizes[i] = self:size(size) end
    local box = title(text, sizes, w, h, 0.16) or TextBoxWidget:new{
        text = text, face = LuminaWidgets.titleFace(sizes[#sizes]), bold = true, width = w, bgcolor = Kit.PANEL, line_height = 0.16,
        height = h, height_overflow_show_ellipsis = true,
    }
    self:put(box, x, y)
end

-- o: w, h, pager_w; file, title, authors (a text);
--    part (0 to 1): a bar with how much was read; left (in bold), right: under it;
--    label, value: two short lines at the foot of the cover ("in the chapter", "8 min"), when there is room;
--    instead: when there is none, this goes in the place of the author, in bold
-- Returns the card and where the cover is: { x, y, w, h }.
function Card.book(o)
    local W, H = o.w, o.h
    local p = Card.page{ w = W, h = H }
    local beside = W >= 2 * H
    local bar = o.part and U(8) or 0

    -- The foot: under the cover, or beside it on a wide card.
    local cover_h = beside and H or nil
    local cover_w = beside and floor(min(H / 1.5, W * 0.34)) or nil
    local gap = U(beside and 18 or 14)
    local x = beside and cover_w + gap or 0
    local under = beside and p:part(x, W - x) or p
    local y = H - p.line + U(2)
    local right = o.right and Card.quiet(o.right, SIZE, under.w)
    local left = Card.strong(o.left or "", SIZE, under.w)
    under:put(left, 0, y)
    if right then
        if left:getSize().w + right:getSize().w + U(10) > under.w then right:free() else under:right(right, under.w, y) end
    end
    local floor_y = y - U(5)
    if o.part then
        floor_y = floor_y - bar
        under:picture(0, floor_y, under.w, bar, function(ink)
            ink:rect(0, 0, ink.w, bar, Card.TRACK, bar / 2)
            if o.part > 0 then ink:rect(0, 0, max(bar, ink.w * min(1, o.part)), bar, Card.BLACK, bar / 2) end
        end)
        floor_y = floor_y - U(9)
    end
    if not beside then
        cover_w = floor(min(floor_y / 1.5, W * 0.46))
        cover_h = floor(cover_w * 1.5)
        x = cover_w + gap
    end

    local cw, ch = LuminaWidgets.coverBox(o.file, cover_w, cover_h)
    cw, ch = min(cw or cover_w, cover_w), min(ch or cover_h, cover_h)
    local cover_y = beside and floor((H - ch) / 2) or 0
    p:put(Rounded.cover(o.file, cover_w, cover_h), 0, cover_y)
    x = cw + gap

    -- Beside it: the title, the author and, level with its foot, the two short lines.
    local w = W - x
    local room = beside and floor_y or min(floor_y, ch)
    local second = (o.authors or "") ~= "" and Card.quiet(o.authors, SIZE, w) or nil
    local second_h = second and p.line + U(1) or 0
    local low = o.value and (beside and p.line or 2 * p.line - U(2)) + U(8) or 0
    local sizes = beside and { 26, 24, 22, 20, 18 } or { 21, 19, 17 }
    local box = low > 0 and title(o.title, sizes, w, room - second_h - low)
    if not box then
        low = 0
        if o.instead then
            if second then second:free() end
            second = Card.strong(o.instead, SIZE, w)
            second_h = p.line + U(1)
        end
        for _i, size in ipairs({ 16, 15 }) do sizes[#sizes + 1] = size end
        box = title(o.title, sizes, w, room - second_h) or anyTitle(o.title, w, room - second_h)
    end
    local _w, th = p:put(box, x, -U(3))
    if second then p:put(second, x, th + U(1)) end
    if low > 0 then
        if beside then
            local value = Card.strong(o.value, SIZE, w)
            local label = o.label and Card.quiet(o.label .. "  ·  ", SIZE, w - value:getSize().w) or nil
            local ly = room - p.line
            local lw = label and p:put(label, x, ly) or 0
            p:put(value, x + lw, ly)
        else
            p:put(Card.strong(o.value, SIZE, w), x, room - p.line + U(2))
            if o.label then p:put(Card.quiet(o.label, 13, w), x, room - 2 * p.line + U(4)) end
        end
    end
    return p:done(), Geom:new{ x = 0, y = cover_y, w = cw, h = ch }
end

return Card
