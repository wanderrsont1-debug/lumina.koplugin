-- lumina/ui/book_kit.lua — Lumina
-- What the pages of the window of a book share (book_page.lua, book_edit.lua, book_online.lua, book_cover.lua,
-- book_notes.lua): a white page as big as the screen, and the pieces that go on it. Each thing is put at a place that was
-- worked out, and says on the way what a tap on it does and which part of the screen it is.
--
--   local p = BookKit.page()
--   p.x, p.w, p.right            the column where things go; p.W, p.H: the screen; p.wide: it is held sideways
--   p:put(widget, x, y)          -> its width and height
--   p:ends(widget, right, y)     with its right edge there
--   p:lead(widget, x, y, h), p:tail(widget, right, y, h), p:middle(widget, x, y, w, h)   centred in that height -> width
--   p:box(x, y, w, h, grey, radius), p:line(x, y, w), p:post(x, y, h)     a grey block, a thin line, a thin upright one
--   p:spot(name, x, y, w, h, action)       what a tap there does (the last one put wins)
--   p:zone(name, x, y, w, h, key)          a part of the page: when only its key changes, only that part is drawn on the
--                                panel (see BookKit.changed)
--   p:cover(file, x, y, w, h)    the cover of the book. p.cover_drawn: where, and which version of it (see data/covers.lua)
--   p:done()                     the widget. p.spots and p.zones are kept by the window
--
--   p:bar(title, close, back)              the title bar, as in Statistics -> y under it
--   p:heading(text, y, detail)             the name of a block, with something at the right -> y under it
--   p:button{ name, x, y, w, h, text, icon, dark, off, action, sizes }    a pill
--   p:choices{ name, x, y, w, h, items = { { id, text } }, id, pick }     pills side by side, one of them black
--   p:tiles(list, y, h)                    { { name, icon, text, count, action } } in one block, an icon over each word
--   p:figures(list, x, y, w)               { { value, caption } } side by side
--   p:chips(list, x, y, w, o)              -> y under them, and which ones did not fit. See there
--
--   BookKit.text(text, size, o)  o: bold, color, max_w;  BookKit.quiet(text, size, max_w)   the dark grey of what explains
--   BookKit.icon(name, size, white), BookKit.para(text, size, w, h, o)
--   BookKit.changed(before, after)         the rects to refresh between two { zones }, nil when it is the whole page

local Blitbuffer     = require("ffi/blitbuffer")
local Device         = require("device")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom           = require("ui/geometry")
local TextBoxWidget  = require("ui/widget/textboxwidget")
local Canvas         = require("lumina.ui.canvas")
local Kit            = require("lumina.ui.home_kit")
local LuminaWidgets  = require("lumina.ui.widgets")

local Screen = Device.screen
local U = Kit.U
local floor, max, min = math.floor, math.max, math.min

local BookKit = {
    PANEL = 0xEE, LINE = 0xC8, U = U,
    BLACK = Blitbuffer.COLOR_BLACK, WHITE = Blitbuffer.COLOR_WHITE,
    QUIET = Blitbuffer.Color8(0x44),      -- what explains
    PALE  = Blitbuffer.Color8(0x77),      -- what is not there yet, or cannot be done now
    SPINE = 1.5,                          -- how much taller than wide a cover is drawn
}
local PANEL, LINE, BLACK, WHITE = BookKit.PANEL, BookKit.LINE, BookKit.BLACK, BookKit.WHITE
local MARGIN, MOST, MOST_WIDE = 30, 720, 1100

-- ── Texts and icons ──

function BookKit.text(text, size, o)
    o = o or {}
    return Kit.text(text, size, { bold = o.bold, secondary = o.secondary, color = o.color, max_width = o.max_w })
end

function BookKit.quiet(text, size, max_w)
    return Kit.text(text, size, { secondary = true, color = BookKit.QUIET, max_width = max_w })
end

function BookKit.icon(name, size, white) return Kit.icon(name, U(size), white) end

-- A text of several lines; h: cut there, with "…" (o.whole: not cut, it is read by pages: see TextBoxWidget:scrollDown).
-- o: paper (what is under it), face, color, bold
function BookKit.para(text, size, w, h, o)
    o = o or {}
    return TextBoxWidget:new{
        text = text, face = (o.face or LuminaWidgets.titleFace)(size), width = floor(w), line_height = 0.42,
        height = h, height_overflow_show_ellipsis = h and not o.whole or nil, bgcolor = o.paper or WHITE, fgcolor = o.color, bold = o.bold,
    }
end

-- ── The page ──

local Page = {}
Page.__index = Page

function BookKit.page()
    local W, H = Screen:getWidth(), Screen:getHeight()
    local wide = W > H
    local w = min(W - 2 * U(MARGIN), U(wide and MOST_WIDE or MOST))
    local x = floor((W - w) / 2)
    return setmetatable({ canvas = Canvas.of(W, H), W = W, H = H, x = x, w = w, right = x + w, wide = wide, spots = {}, zones = {} }, Page)
end

function Page:put(widget, x, y) return self.canvas:put(widget, x, y) end

function Page:ends(widget, right, y)
    local s = widget:getSize()
    self.canvas:put(widget, right - s.w, y)
    return s.w, s.h
end

function Page:lead(widget, x, y, h)
    local s = widget:getSize()
    self.canvas:put(widget, x, y + (h - s.h) / 2)
    return s.w
end

function Page:tail(widget, right, y, h)
    local s = widget:getSize()
    self.canvas:put(widget, right - s.w, y + (h - s.h) / 2)
    return s.w
end

function Page:middle(widget, x, y, w, h)
    local s = widget:getSize()
    self.canvas:put(widget, x + (w - s.w) / 2, y + (h - s.h) / 2)
    return s.w
end

function Page:box(x, y, w, h, grey, radius) self.canvas:box(x, y, w, h, grey or PANEL, floor(radius or U(16))) end

function Page:line(x, y, w) self.canvas:box(x, y, w, max(1, U(1)), LINE) end

function Page:post(x, y, h) self.canvas:box(x, y, max(1, U(1)), h, LINE) end

local function rect(x, y, w, h)
    x, y = floor(x), floor(y)
    return Geom:new{ x = max(0, x), y = max(0, y), w = floor(w), h = floor(h) }
end

function Page:spot(name, x, y, w, h, action)
    local spot = { name = name, rect = rect(x, y, w, h), action = action }
    self.spots[#self.spots + 1] = spot
    return spot.rect
end

function Page:zone(name, x, y, w, h, key) self.zones[name] = { rect = rect(x, y, w, h), key = tostring(key) } end

function Page:cover(file, x, y, w, h)
    self:put(require("lumina.ui.rounded").cover(file, w, h), x, y)
    self.cover_drawn = { rect = rect(x, y, w, h), version = require("lumina.data.covers").version(file) }
end

function Page:done()
    return FrameContainer:new{ width = self.W, height = self.H, bordersize = 0, padding = 0, background = WHITE, self.canvas }
end

-- ── Pieces ──

function Page:bar(title, close, back)
    local y, h, x = U(self.wide and 22 or 32), U(48), self.x
    if back then
        self:lead(BookKit.icon("chevron-left", 24), x - U(5), y, h)
        x = x + U(28)
    end
    local tw = self:lead(Kit.titleLine(title, { 26, 24, 22 }, self.right - x - U(60)), x, y, h)
    if back then self:spot("back", 0, 0, x + tw + U(20), y + h, back) end
    self:tail(LuminaWidgets.icon("close", U(26)), self.right, y, h)
    self:spot("close", self.right - U(44), 0, self.W - self.right + U(44), y + h, close)
    return y + h + U(10)
end

function Page:heading(text, y, detail)
    local tw = self:put(BookKit.text(text, 15, { bold = true, max_w = self.w }), self.x, y)
    if detail then self:ends(BookKit.quiet(detail, 13, self.w - tw - U(16)), self.right, y + U(1)) end
    return y + U(26)
end

function Page:button(o)
    local h = o.h or U(44)
    self:box(o.x, o.y, o.w, h, o.dark and not o.off and 0 or PANEL, h / 2)
    local white = o.dark and not o.off
    local icon_w = o.icon and U(18) + U(8) or 0
    local label = LuminaWidgets.fitText(o.text, o.sizes or { 16, 15, 14, 13 }, o.w - icon_w - U(20), {
        bold = o.dark, fgcolor = o.off and BookKit.PALE or white and WHITE or BLACK,
    })
    local x = o.x + (o.w - icon_w - label:getSize().w) / 2
    if o.icon then
        local icon = BookKit.icon(o.icon, 18, white)
        self:lead(o.off and LuminaWidgets.faded(icon) or icon, x, o.y, h)
    end
    self:lead(label, x + icon_w, o.y, h)
    if o.action and not o.off then self:spot(o.name, o.x, o.y, o.w, h, o.action) end
end

function Page:choices(o)
    local h, inset = o.h or U(40), U(3)
    self:box(o.x, o.y, o.w, h, PANEL, h / 2)
    local cell = (o.w - 2 * inset) / #o.items
    for i, item in ipairs(o.items) do
        local x, on = o.x + inset + (i - 1) * cell, item.id == o.id
        if on then self:box(x, o.y + inset, cell, h - 2 * inset, 0, (h - 2 * inset) / 2) end
        self:middle(LuminaWidgets.fitText(item.text, { 16, 15, 14, 13, 12 }, cell - U(8), { bold = on, fgcolor = on and WHITE or BLACK }), x, o.y, cell, h)
        self:spot(o.name .. ":" .. tostring(item.id), x, o.y, cell, h, function() o.pick(item.id) end)
    end
end

function Page:tiles(list, y, h, x, w)
    x, w = x or self.x, w or self.w
    local cell = w / #list
    self:box(x, y, w, h)
    for i, item in ipairs(list) do
        local cx = x + (i - 1) * cell
        if i > 1 then self:post(cx, y + U(12), h - U(24)) end
        local label = LuminaWidgets.fitText(item.text, { 14, 13, 12, 11 }, cell - U(6), {})
        local lh = label:getSize().h
        local top = y + max(U(4), (h - U(21) - U(3) - lh) / 2)
        self:middle(BookKit.icon(item.icon, 21), cx, top, cell, U(21))
        self:middle(label, cx, top + U(24), cell, lh)
        if (item.count or 0) > 0 then
            self:put(BookKit.text(tostring(item.count), 13, { bold = true }), cx + cell / 2 + U(15), top - U(4))
        end
        self:spot(item.name, cx, y, cell, h, item.action)
    end
end

-- In columns of the same width; where one of them does not fit like that, each gets what it needs, in letters that are the same
-- for all of them.
function Page:figures(list, x, y, w)
    local gap, equal = U(10), w / #list
    local values, captions, needs
    for _i, size in ipairs({ { 20, 13 }, { 19, 13 }, { 18, 12 }, { 17, 12 }, { 16, 11 }, { 15, 11 } }) do
        values, captions, needs = {}, {}, {}
        local total, widest = 0, 0
        for i, f in ipairs(list) do
            values[i] = BookKit.text(f[1], size[1], { bold = true, max_w = w })
            captions[i] = BookKit.quiet(f[2], size[2], w)
            needs[i] = max(values[i]:getSize().w, captions[i]:getSize().w) + gap
            total, widest = total + needs[i], max(widest, needs[i])
        end
        if widest <= equal then
            for i = 1, #list do needs[i] = equal end
            break
        end
        if total <= w + gap then
            local spare = (w + gap - total) / #list
            for i = 1, #list do needs[i] = needs[i] + spare end
            break
        end
        if size[1] > 15 then for i = 1, #list do values[i]:free() captions[i]:free() end end
    end
    local cx = x
    for i = 1, #list do
        self:put(values[i], cx, y)
        self:put(captions[i], cx, y + U(27))
        cx = cx + needs[i]
    end
end

-- Words in pills, one after the other. list: texts, or { text, count }.
--   o.lines   how many lines there is room for; o.h, o.size; o.dark: black, with an x at the end
--   o.name, o.pick(i)   what a tap on one does
-- -> the y under them, how many were put, and where the last line ends
function Page:chips(list, x, y, w, o)
    o = o or {}
    local h, gap, line, cx = U(o.h or 30), U(8), 1, x
    for i, item in ipairs(list) do
        local text, count = item, nil
        if type(item) == "table" then text, count = item[1], item[2] end
        local n = count and count > 0 and BookKit.quiet(tostring(count), 12)
        local extra = U(24) + (n and n:getSize().w + U(7) or 0) + (o.dark and U(18) or 0)
        local label = BookKit.text(text, o.size or 14, { color = o.dark and WHITE or BLACK, bold = o.dark, max_w = w - extra })
        local cw = label:getSize().w + extra
        if cx > x and cx + cw > x + w then
            if o.lines and line >= o.lines then
                label:free()
                if n then n:free() end
                return y + h, i - 1, cx
            end
            line, cx, y = line + 1, x, y + h + gap
        end
        self:box(cx, y, cw, h, o.dark and 0 or o.paper or PANEL, h / 2)
        local tw = self:lead(label, cx + U(12), y, h)
        if n then self:lead(n, cx + U(12) + tw + U(7), y, h) end
        if o.dark then self:tail(BookKit.icon("x", 13, true), cx + cw - U(10), y, h) end
        if o.pick then self:spot(o.name .. ":" .. i, cx, y - gap / 2, cw, h + gap, function() o.pick(i) end) end
        cx = cx + cw + gap
    end
    return y + h, #list, cx
end

-- ── What to refresh ──

-- A part that is only on one of the two pages counts as changed. Many parts, or a good deal of the page: one rect with
-- all of them (many small updates one after the other are slower on a panel than one). nil: the pages have nothing to do
-- with each other.
function BookKit.changed(before, after)
    if not before or not after or not next(before) or not next(after) then return nil end
    local out, seen = {}, {}
    local function add(r)
        local id = table.concat({ r.x, r.y, r.w, r.h }, ",")
        if not seen[id] and r.w > 0 and r.h > 0 then
            seen[id] = true
            out[#out + 1] = r
        end
    end
    for name, zone in pairs(after) do
        local old = before[name]
        if not old then
            add(zone.rect)
        elseif old.key ~= zone.key or old.rect ~= zone.rect then
            add(old.rect)
            add(zone.rect)
        end
    end
    for name, zone in pairs(before) do if not after[name] then add(zone.rect) end end
    if #out <= 2 then return out end
    local x, y, right, bottom = math.huge, math.huge, 0, 0
    for _i, r in ipairs(out) do
        x, y, right, bottom = min(x, r.x), min(y, r.y), max(right, r.x + r.w), max(bottom, r.y + r.h)
    end
    return { Geom:new{ x = x, y = y, w = right - x, h = bottom - y } }
end

return BookKit
