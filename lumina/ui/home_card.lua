-- lumina/ui/home_card.lua — Lumina
-- What the new drawings of the cards at the top of Home share (home_fresh.lua, home_finish.lua, home_year.lua and
-- home_next.lua): one order for all of them, so two cards side by side are level.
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
--   Card.quiet(text, size, max_w), Card.strong(text, size, max_w)
--   Card.book(o)                      a card about a book: see there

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

function Card.wide(o) return o.w >= 2 * o.h or o.w >= U(420) end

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
local function title(text, sizes, w, h)
    for _i, size in ipairs(sizes) do
        local face = LuminaWidgets.titleFace(size)
        if widestWord(text, face) <= w then
            local box = TextBoxWidget:new{ text = text, face = face, bold = true, width = w, bgcolor = Kit.PANEL }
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
