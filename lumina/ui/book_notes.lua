-- lumina/ui/book_notes.lua — Lumina
-- The annotations of a book: its bookmarks, highlights and notes (see data/annotations.lua, which reads them without opening
-- the book). What is here are methods of the window of the book (book_details.lua): self is the window.
--
--   openAnnotations()      the list: what to show at the top (all, highlights, notes, bookmarks), each one with its words and
--                          where it is, and "Export the annotations". A tap opens one. When the book has highlights of more
--                          than one style, a button in the title bar chooses the style
--   openAnnotation(i)      one of them: the whole quote, where it is and when it was made, its note, opening the book there,
--                          saving it as a picture, and the ones before and after it. A quote longer than the page is read by
--                          parts: a swipe up or down on it, or a tap
--
-- self.ann_all: all of them; ann_list: the ones on show, by ann_filter = { kind, style }; ann_starts: the first one of each
-- page of the list, as far as they are known (each row is as tall as its text); ann_page, ann_idx.

local Geom             = require("ui/geometry")
local HorizontalGroup  = require("ui/widget/horizontalgroup")
local ScrollTextWidget = require("ui/widget/scrolltextwidget")
local Widget           = require("ui/widget/widget")
local _                = require("lumina.i18n")
local Annotations      = require("lumina.data.annotations")
local BookKit          = require("lumina.ui.book_kit")
local FileActions      = require("lumina.ui.file_actions")
local LuminaWidgets    = require("lumina.ui.widgets")
local ShareImage       = require("lumina.ui.share_image")

local Screen = require("device").screen
local GREY = require("ffi/blitbuffer").Color8(0x99)

local U, floor, max, min = BookKit.U, math.floor, math.max, math.min
local text, quiet, icon, para = BookKit.text, BookKit.quiet, BookKit.icon, BookKit.para
local DOT = "  \u{00B7}  "

local Notes = {}

-- ── Words ──

local STYLE = {
    normal = { _("Highlight"), "type-outline" }, underline = { _("Underline"), "underline" },
    invert = { _("Invert"), "contrast" }, strikethrough = { _("Strikethrough"), "strikethrough" },
}
local STYLES = { "normal", "underline", "invert", "strikethrough" }

-- "Highlight (Yellow)", "Underline (Red)", "Invert", "Bookmark", "Note".
local function titleOf(e)
    if e.kind == "bookmark" then return e.note and _("Note") or _("Bookmark") end
    local name = (STYLE[e.style] or STYLE.normal)[1]
    if e.style ~= "invert" and e.color then name = name .. " (" .. Annotations.colorName(e.color) .. ")" end
    return name
end

local function oneLine(s) return (s:gsub("%s+", " ")) end

-- Where it is, on one line: "Chapter · page 96 · ...". A chapter with a long name is what is cut, never the page after it.
local function placeLine(e, size, w, chapter, ...)
    local rest = {}
    if e.page then rest[1] = string.format(_("page %s"), e.page) end
    for _i, more in pairs({ ... }) do rest[#rest + 1] = more end
    local tail = table.concat(rest, DOT)
    if not (chapter and e.chapter) then return quiet(tail, size, w) end
    if tail == "" then return quiet(oneLine(e.chapter), size, w) end
    local after = quiet(DOT .. tail, size, floor(w * 0.8))
    return HorizontalGroup:new{ quiet(oneLine(e.chapter), size, w - after:getSize().w), after }
end

local function quoteOf(e) return "\u{201C}" .. oneLine(e.text) .. "\u{201D}" end

-- ── The mark beside a quote ──
-- A line of the colour of the highlight; on a screen with no colour, where a yellow would hardly be seen, the same grey for all.

local Mark = Widget:extend{ w = 0, h = 0, color = nil }

function Mark:getSize() return Geom:new{ w = self.w, h = self.h } end

function Mark:paintTo(bb, x, y)
    if self.color and Screen:isColorEnabled() and bb.paintRectRGB32 then bb:paintRectRGB32(x, y, self.w, self.h, self.color)
    else bb:paintRect(x, y, self.w, self.h, self.color and GREY or BookKit.BLACK) end
end

local function markOf(e, w, h)
    return Mark:new{ w = floor(w), h = max(1, floor(h)), color = e.style ~= "invert" and Annotations.resolveColor(e.color or "gray") or nil }
end

-- ── The list ──

function Notes:loadAnnotations()
    self.ann_all = Annotations.load(self.file)
    self.ann_counts = Annotations.counts(self.ann_all)
    self.ann_filter = {}
    self:applyAnnotationFilter()
    self.ann_idx = 1
end

function Notes:openAnnotations()
    self:loadAnnotations()
    self.view = "annotations"
    self:refresh()
end

function Notes:closeAnnotations()
    self.view = "details"
    self:refresh()
end

function Notes:applyAnnotationFilter()
    self.ann_list = Annotations.filter(self.ann_all, self.ann_filter)
    self.ann_starts, self.ann_page = { 1 }, 1
end

function Notes:chooseKind(kind)
    self.ann_filter.kind = kind ~= "all" and kind or nil
    if kind == "bookmark" then self.ann_filter.style = nil end      -- (a bookmark has no style)
    self:applyAnnotationFilter()
    self:refresh()
end

function Notes:chooseStyle()
    local items = { { text = _("All"), selected = self.ann_filter.style == nil, action = function() self:setStyle(nil) end } }
    for _i, id in ipairs(STYLES) do
        if (self.ann_counts.styles[id] or 0) > 0 then
            items[#items + 1] = { text = STYLE[id][1], icon = STYLE[id][2], selected = self.ann_filter.style == id, action = function() self:setStyle(id) end }
        end
    end
    require("lumina.ui.more_menu").show{ anchor = self.style_rect, items = items, only = true }
end

function Notes:setStyle(id)
    self.ann_filter.style = id
    if id and self.ann_filter.kind == "bookmark" then self.ann_filter.kind = nil end
    self:applyAnnotationFilter()
    self:refresh()
end

local LINES, LETTERS = 3, 17

-- One row, at y; without `p` it is only measured. -> its height
local function row(p, e, x, y, w)
    local top, ix, iw = y, x + U(16), w - U(16)
    y = y + U(12)
    if e.text then
        local body = para(quoteOf(e), LETTERS, iw)
        local h, most = body:getSize().h, body:getLineHeight() * LINES
        if h > most then
            h = most
            if p then
                body:free()
                body = para(quoteOf(e), LETTERS, iw, most)
            end
        end
        if p then
            p:put(body, ix, y)
            p:put(markOf(e, U(5), h - U(8)), x, y + U(4))
        else
            body:free()
        end
        y = y + h
    else
        if p then
            p:put(icon("bookmark", 18), x - U(2), y)
            p:put(text(e.note and _("Note") or _("Bookmark"), LETTERS, { max_w = iw - U(8) }), ix + U(8), y - U(2))
        end
        y = y + U(26)
    end
    if e.note then
        if p then
            p:put(icon("pencil", 14), ix, y + U(4))
            p:put(text(oneLine(e.note), 15, { max_w = iw - U(24) }), ix + U(22), y + U(1))
        end
        y = y + U(24)
    end
    if p then
        local named = e.kind ~= "bookmark" and (e.style ~= "normal" or e.color ~= "gray")
        p:put(placeLine(e, 13, iw, true, named and titleOf(e) or nil), ix, y)
    end
    return y + U(18) + U(11) - top
end

function Notes:rowHeight(e, w)
    self.ann_heights = self.ann_heights or setmetatable({}, { __mode = "k" })
    local kept = self.ann_heights[e]
    if not kept or kept.w ~= w then
        kept = { w = w, h = row(nil, e, 0, 0, w) }
        self.ann_heights[e] = kept
    end
    return kept.h
end

-- The last one that fits on the page that starts with `first`.
function Notes:lastOnPage(first, w, room)
    local last = first
    for i = first, #self.ann_list do
        room = room - self:rowHeight(self.ann_list[i], w)
        if room < 0 and i > first then break end
        last = i
    end
    return last
end

function Notes:buildAnnotations()
    local p, c, f = BookKit.page(), self.ann_counts, self.ann_filter
    local y = p:bar(_("Annotations"), function() self:dismiss() end, function() self:closeAnnotations() end)
    self.style_rect = nil
    local styles = 0
    for _k, n in pairs(c.styles) do if n > 0 then styles = styles + 1 end end
    if styles >= 2 then
        local size, bx = U(38), p.right - U(26) - U(24) - U(38)
        local by = y - U(10) - U(48) + U(5)
        p:box(bx, by, size, size, f.style and 0 or nil, size / 2)
        p:middle(icon(f.style and STYLE[f.style][2] or "list-filter", 19, f.style ~= nil), bx, by, size, size)
        self.style_rect = p:spot("style", bx - U(6), by - U(6), size + U(12), size + U(12), function() self:chooseStyle() end)
        p:zone("style", bx, by, size, size, f.style)
    end
    if c.all == 0 then
        p:middle(icon("bookmark", 40), p.x, p.H * 0.36, p.w, U(40))
        p:middle(text(_("No annotations yet"), 18, { bold = true, max_w = p.w }), p.x, p.H * 0.36 + U(50), p.w, U(26))
        p:middle(LuminaWidgets.fitText(_("What you highlight in the book, and the pages you mark, will be here."), { 15, 14, 13, 12 }, p.w, { fgcolor = BookKit.QUIET }), p.x, p.H * 0.36 + U(78), p.w, U(24))
        return p:done(), p
    end

    local items = { { id = "all", text = _("Everything") .. " " .. c.all } }
    for _i, kind in ipairs({ { "highlight", _("Highlights") }, { "note", _("Notes") }, { "bookmark", _("Bookmarks") } }) do
        if c[kind[1]] > 0 then items[#items + 1] = { id = kind[1], text = kind[2] .. " " .. c[kind[1]] } end
    end
    if #items > 2 or #items == 2 and c.all ~= c[items[2].id] then
        p:choices{ name = "kind", x = p.x, y = y, w = p.w, h = U(38), items = items, id = f.kind or "all", pick = function(id) self:chooseKind(id) end }
        p:zone("kind", p.x, y, p.w, U(38), f.kind)
        y = y + U(38) + U(6)
    end

    local foot = p.H - U(p.wide and 58 or 74)
    p:button{ name = "export", x = p.x, y = foot, w = p.w, h = U(44), icon = "file-output", text = _("Export the annotations"), action = function() self:exportAnnotations() end }
    local n, room = #self.ann_list, foot - U(8) - y
    p:zone("list", 0, y, p.W, foot - U(4) - y, table.concat({ tostring(f.kind), tostring(f.style), self.ann_page, n }, "|"))
    if n == 0 then
        p:middle(quiet(_("No annotations like that."), 16, p.w), p.x, y, p.w, room)
        return p:done(), p
    end
    local paged = self:lastOnPage(1, p.w, room) < n
    if paged then room = room - U(44) end
    self.ann_room, self.ann_w = room, p.w
    local first = self.ann_starts[self.ann_page]
    local last = self:lastOnPage(first, p.w, room)
    self.ann_more = last < n
    if self.ann_more then self.ann_starts[self.ann_page + 1] = last + 1 end
    for i = first, last do
        local e = self.ann_list[i]
        local h = row(p, e, p.x, y, p.w)
        p:spot("note:" .. i, p.x, y, p.w, h, function() self:openAnnotation(i) end)
        y = y + h
        if i < last then p:line(p.x, y, p.w) end
    end
    if paged then
        require("lumina.ui.book_page").pager(p, self.ann_page, self.ann_more and self.ann_page + 1 or self.ann_page,
            function(step) self:stepAnnotationPage(step) end, foot - U(50), string.format(_("%d to %d of %d"), first, last, n))
    end
    return p:done(), p
end

function Notes:stepAnnotationPage(by)
    local page = (self.ann_page or 1) + by
    if page < 1 or not self.ann_starts[page] or by > 0 and not self.ann_more then return end
    self.ann_page = page
    self:refresh()
end

function Notes:exportAnnotations()
    FileActions.exportNotes(self.file, self:getFacts().title)
end

-- ── One of them ──

function Notes:openAnnotation(i)
    self.ann_idx, self.ann_part = i, 1
    self.view = "annotation"
    self:refresh()
end

-- Back to the list, on the page this one is on.
function Notes:closeAnnotation()
    local at = self.ann_idx or 1
    if self.ann_room then
        while self.ann_starts[#self.ann_starts] <= at do
            local last = self:lastOnPage(self.ann_starts[#self.ann_starts], self.ann_w, self.ann_room)
            if last >= #self.ann_list then break end
            self.ann_starts[#self.ann_starts + 1] = last + 1
        end
    end
    for page, first in ipairs(self.ann_starts) do if first <= at then self.ann_page = page end end
    self.view = "annotations"
    self:refresh()
end

function Notes:stepAnnotation(by)
    local to = max(1, min(#(self.ann_list or {}), (self.ann_idx or 1) + by))
    if to == self.ann_idx then return end
    self.ann_idx, self.ann_part = to, 1
    self:refresh()
end

function Notes:stepQuote(by)
    local part = max(1, min(self.ann_parts or 1, (self.ann_part or 1) + by))
    if part == self.ann_part then return end
    self.ann_part = part
    self:refresh()
end

local SIZES = { 26, 24, 22, 20, 18, 17 }

-- The quote in the biggest letters in which it is whole; when it is not in any, a part of it.
function Notes:drawQuote(p, e, y, room)
    local x, w = p.x + U(26), p.w - U(26)
    local body
    for _i, size in ipairs(SIZES) do
        if body then body:free() end
        body = para(quoteOf(e), size, w)
        if body:getSize().h <= room then break end
    end
    local h, line = body:getSize().h, body:getLineHeight()
    self.ann_parts = 1
    if h > room then
        local shown = max(1, floor(room / line))
        self.ann_parts = math.ceil(floor(h / line + 0.5) / shown)
        self.ann_part = min(self.ann_part or 1, self.ann_parts)
        body:free()
        h = shown * line
        body = BookKit.para(quoteOf(e), SIZES[#SIZES], w, h, { whole = true })
        for _i = 2, self.ann_part do body:scrollDown() end
        p:spot("quote", p.x, y, p.w, h, function() if self.ann_part < self.ann_parts then self:stepQuote(1) else self:stepQuote(-self.ann_parts) end end)
    end
    p:put(body, x, y)
    p:put(markOf(e, U(6), h - U(10)), p.x, y + U(5))
    p:zone("quote", 0, y, p.W, h, tostring(self.ann_idx) .. "|" .. (self.ann_part or 1))
    return y + h
end

function Notes:drawNote(p, note, y, room)
    local pad, w = U(16), p.w - 2 * U(16)
    local paper = require("ffi/blitbuffer").Color8(BookKit.PANEL)
    local inner = room - U(38) - U(14)
    local body = para(note, 17, w, nil, { face = LuminaWidgets.face, paper = paper })
    local h = body:getSize().h
    if h > inner then
        body:free()
        h = max(U(40), inner)
        body = ScrollTextWidget:new{ text = note, face = LuminaWidgets.face(17), width = w, height = h, dialog = self }
        -- (it has no way to be told what is under it, and is drawn on white)
        pcall(function()
            body.text_widget.bgcolor = paper
            body.text_widget:free(false)
            body.text_widget:_updateLayout()
        end)
        h = body:getSize().h
    end
    p:box(p.x, y, p.w, h + U(38) + U(14))
    p:put(quiet(_("Your note"), 14), p.x + pad, y + U(12))
    p:put(body, p.x + pad, y + U(38))
end

function Notes:buildAnnotation()
    local list = self.ann_list or {}
    self.ann_idx = max(1, min(self.ann_idx or 1, #list))
    local e, p = list[self.ann_idx], BookKit.page()
    local y = p:bar(titleOf(e), function() self:dismiss() end, function() self:closeAnnotation() end) + U(p.wide and 0 or 10)
    local paged = #list > 1
    local foot = p.H - U(p.wide and 16 or 24) - (paged and U(48) or 0) - U(50)

    -- the quote and the note share the page; when both are long the note gets two fifths
    local room = foot - U(20) - y - U(40)
    local note_h = 0
    if e.note then
        local probe = para(e.note, 17, p.w - U(32), nil, { face = LuminaWidgets.face })
        note_h = min(probe:getSize().h + U(52), e.text and max(U(110), floor(room * 0.42)) or room)
        probe:free()
    end
    if e.text then
        y = self:drawQuote(p, e, y, room - (note_h > 0 and note_h + U(14) or 0)) + U(10)
    else
        p:put(icon("bookmark", 26), p.x - U(2), y + U(2))
        p:put(LuminaWidgets.fitText(e.chapter and oneLine(e.chapter) or titleOf(e), { 24, 22, 20, 18 }, p.w - U(40), { title = true, bold = true }), p.x + U(36), y - U(2))
        y = y + U(46)
    end
    local part = self.ann_parts and self.ann_parts > 1 and e.text and string.format(_("part %d of %d"), self.ann_part, self.ann_parts)
    local x = p.x + (e.text and U(26) or U(36))
    local pw = part and p:ends(text(part, 14, { bold = true }), p.right, y) + U(14) or 0
    p:put(placeLine(e, 14, p.right - x - pw, e.text ~= nil, Annotations.formatDate(e.date)), x, y)      -- (a bookmark has its chapter above)
    p:zone("place", 0, y, p.W, U(30), tostring(self.ann_idx) .. "|" .. tostring(self.ann_part))
    y = y + U(30) + U(14)
    if e.note then self:drawNote(p, e.note, y, foot - U(16) - y) end
    p:zone("note", 0, y, p.W, foot - y, self.ann_idx)

    local open = e.page and string.format(_("Open at page %s"), e.page) or _("Open there")
    local w = e.text and floor((p.w - U(10)) / 2) or p.w
    p:button{ name = "open", x = p.x, y = foot, w = w, h = U(50), icon = "book-open", dark = true, text = open, action = function() self:openBook(e.item) end }
    if e.text then
        p:button{ name = "picture", x = p.right - w, y = foot, w = w, h = U(50), icon = "image", text = _("Save as image"), action = function() self:saveAnnotationImage() end }
    end
    if paged then require("lumina.ui.book_page").pager(p, self.ann_idx, #list, function(step) self:stepAnnotation(step) end, foot + U(54)) end
    p:zone("foot", 0, foot, p.W, p.H - foot, self.ann_idx)
    p:zone("title", 0, 0, p.W, U(80), self.ann_idx)
    return p:done(), p
end

-- The highlight on show as a picture, in the folder of the screenshots.
function Notes:saveAnnotationImage()
    local e = (self.ann_list or {})[self.ann_idx or 1]
    if not e or not e.text then return end
    local name = self.file:match("([^/]+)%.[^.]+$") or self.file:match("[^/]+$")
    if e.page then name = name .. " - " .. _("Page") .. " " .. e.page end
    return ShareImage.save(name, function()
        return require("lumina.ui.sleep_screen").quotePicture{ file = self.file, text = e.text, date = e.date }
    end)
end

return Notes
