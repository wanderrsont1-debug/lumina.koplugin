-- lumina/ui/end_of_book.lua — Lumina
-- The page that shows when a book ends, in place of KOReader's box of buttons (Settings > Reading a book >
-- End of book page): what it took to read it, five stars to rate it, the next volume of its series
-- and the ways out (Home, its highlights, and the rest in "More").
--
-- KOReader has a setting of its own for what to do at the end of a book (End of document action).
-- One that was chosen there (the next file, the book status...) is respected; this page takes the
-- place of its box, and of an action KOReader does not know: another plugin left it there, and
-- without that plugin nothing at all showed at the end of a book. (koreader_hooks.lua decides that.)
--
--   EndOfBook.show(ui)       opens it for the book in the reader (`ui`: ReaderUI)
--   EndOfBook.close()

local Blitbuffer     = require("ffi/blitbuffer")
local Device         = require("device")
local CenterContainer = require("ui/widget/container/centercontainer")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom           = require("ui/geometry")
local GestureRange   = require("ui/gesturerange")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local InputContainer = require("ui/widget/container/inputcontainer")
local OverlapGroup   = require("ui/widget/overlapgroup")
local TextBoxWidget  = require("ui/widget/textboxwidget")
local TextWidget     = require("ui/widget/textwidget")
local UIManager      = require("ui/uimanager")
local Widget         = require("ui/widget/widget")
local logger         = require("logger")
local _              = require("lumina.i18n")
local BigCover       = require("lumina.ui.big_cover")
local CurrentBook    = require("lumina.data.current_book")
local LuminaDates    = require("lumina.data.dates")
local LuminaStats    = require("lumina.data.stats")
local LuminaWidgets  = require("lumina.ui.widgets")
local OptionSheet    = require("lumina.ui.option_sheet")
local Review         = require("lumina.data.review")
local Rounded        = require("lumina.ui.rounded")

local Screen = Device.screen
local function U(n) return Screen:scaleBySize(n) end

local BLACK, WHITE = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE
local PANEL  = Blitbuffer.COLOR_GRAY_E or Blitbuffer.COLOR_LIGHT_GRAY
local TEXT   = Blitbuffer.Color8(0x33)
local LINE   = Blitbuffer.Color8(0xBB)
local BORDER = Blitbuffer.Color8(0x88)

local EndOfBook = {}

local Page = InputContainer:extend{
    name = "lumina_end_of_book",
    covers_fullscreen = true,
    dithered = true,
    ui = nil,        -- the reader
    book = nil,      -- see data/current_book.lua
}

local current    -- the page on screen

-- ── What it shows ──

-- { value, caption } for each figure: days, time and time a day (or pages, when it took one day).
local function figures(file, md5)
    LuminaStats.flushPending()     -- the last pages are still in the memory of the statistics
    local s = md5 and LuminaStats.exists() and LuminaStats.bookStats(md5)
    if not s or s.seconds < 60 or s.days < 1 then return nil end
    local out = {
        { tostring(s.days), s.days == 1 and _("day") or _("days") },
        { LuminaDates.duration(s.seconds), _("of reading") },
    }
    local pages = CurrentBook.pages(file)
    if s.days > 1 then
        out[3] = { LuminaDates.duration(s.seconds / s.days), _("a day") }
    elseif pages then
        out[3] = { tostring(pages), pages == 1 and _("page") or _("pages") }
    end
    return out
end

local function nextBook(file)
    local ok, b = pcall(function() return require("lumina.data.mybooks").nextInSeries(file) end)
    if not (ok and b) then return nil end
    local book = CurrentBook.get(b.file)
    local n = tonumber(book.series_index)
    if book.series and n then
        n = n == math.floor(n) and string.format("%d", n) or tostring(n)
        book.line = string.format(_("%s, book %s"), book.series, n)
    end
    return book
end

-- ── Pieces ──

local function text(str, size, o)
    o = o or {}
    return TextWidget:new{
        text = str, face = o.title and LuminaWidgets.titleFace(size) or LuminaWidgets.face(size),
        bold = o.bold, fgcolor = o.color, max_width = o.max_w,
    }
end

-- At the biggest of `sizes` that fits in `w`.
local function fitText(str, sizes, w, o)
    local t
    for i, size in ipairs(sizes) do
        t = text(str, size, { title = o.title, bold = o.bold, color = o.color, max_w = i == #sizes and w or nil })
        if t:getSize().w <= w then return t end
        if i < #sizes then t:free() end
    end
    return t
end

-- The title in the serif font, on `lines` lines at most.
local function titleBox(str, sizes, w, lines, align, bg)
    local box
    for i, size in ipairs(sizes) do
        local args = {
            text = str, face = LuminaWidgets.titleFace(size), bold = true, width = w,
            alignment = align, line_height = 0.15, bgcolor = bg or WHITE,
        }
        box = TextBoxWidget:new(args)
        local room = box:getLineHeight() * lines
        if box:getSize().h <= room then return box end
        box:free()
        if i == #sizes then
            args.height, args.height_adjust, args.height_overflow_show_ellipsis = room, true, true
            box = TextBoxWidget:new(args)
        end
    end
    return box
end

-- A rounded button w x h: white with an outline, or black.
local function button(label, w, h, black, icon)
    local line = black and 0 or math.max(1, U(1.5))
    local row = HorizontalGroup:new{ align = "center" }
    local room = w - U(20)
    if icon then
        row[1] = LuminaWidgets.inverted(OptionSheet.iconWidget(icon, U(18), BLACK))
        row[2] = HorizontalSpan:new{ width = U(8) }
        room = room - U(26)
    end
    row[#row + 1] = fitText(label, { 16, 15, 14, 13 }, room, { bold = black, color = black and WHITE or BLACK })
    return FrameContainer:new{
        bordersize = line, color = BORDER, padding = 0, margin = 0, radius = math.floor(h / 2),
        background = black and BLACK or WHITE,
        CenterContainer:new{ dimen = Geom:new{ w = w - 2 * line, h = h - 2 * line }, row },
    }
end

local Fill = Widget:extend{ w = 0, h = 0, color = LINE, radius = 0 }
function Fill:getSize() return Geom:new{ w = self.w, h = self.h } end
function Fill:paintTo(bb, x, y)
    if self.radius > 0 then
        bb:paintRoundedRect(x, y, self.w, self.h, self.color, self.radius)
    else
        bb:paintRect(x, y, self.w, self.h, self.color)
    end
end

-- ── The page ──

function Page:init()
    self.dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    if Device:isTouchDevice() then
        self.ges_events = {
            TapPage = { GestureRange:new{ ges = "tap", range = function() return self.dimen end } },
            SwipePage = { GestureRange:new{ ges = "swipe", range = function() return self.dimen end } },
        }
    end
    if Device:hasKeys() then
        self.key_events = { Close = { { Device.input.group.Back } } }
    end
    self.rating = Review.get(self.book.file).rating
    self.figures = figures(self.book.file, self.book.md5)
    self.next_book = nextBook(self.book.file)
    self:build()
end

function Page:build()
    local W, H = Screen:getWidth(), Screen:getHeight()
    self.dimen.w, self.dimen.h = W, H
    if self[1] then self[1]:free() end
    self.taps = {}
    local layer = OverlapGroup:new{ dimen = Geom:new{ w = W, h = H } }
    local function add(widget, x, y, align)
        local size = widget:getSize()
        if align == "center" then x = x - math.floor(size.w / 2) end
        widget.overlap_offset = { math.floor(x), math.floor(y) }
        layer[#layer + 1] = widget
        return size.h, size.w
    end
    local function onTap(x, y, w, h, run) self.taps[#self.taps + 1] = { x = x, y = y, w = w, h = h, run = run } end

    local wide = W > H
    local pad = U(44)
    -- where the column of texts goes: the whole page, or beside the cover on a screen held sideways
    local cover_room = wide and math.floor(W * 0.36) or 0
    local x0 = pad + (wide and cover_room + U(20) or 0)
    local inner = W - pad - x0
    local mid = x0 + math.floor(inner / 2)

    -- the height of each part first: what is left goes to the cover and to the air between them
    local book, nxt = self.book, self.next_book
    local head = text(_("You finished"), 18, { color = TEXT })
    local head_h = head:getSize().h
    local title = titleBox(book.title, { 38, 34, 30, 26, 22 }, inner - (wide and 0 or U(30)), 2, "center")
    local title_h = title:getSize().h
    local star, star_gap = U(44), U(12)
    local hint = text(self.rating > 0 and _("Your rating") or _("Tap to rate it"), 15, { color = TEXT })
    local stars_h = star + U(6) + hint:getSize().h
    local figures_h = 0
    local cells = {}
    if self.figures then
        local cell_w = math.floor(inner / #self.figures)
        for i, f in ipairs(self.figures) do
            local value = fitText(f[1], { 29, 27, 25, 23, 21, 19, 17 }, cell_w - U(16), { title = true, bold = true })
            local caption = fitText(f[2], { 15, 14, 13 }, cell_w - U(12), { color = TEXT })
            cells[i] = { value = value, caption = caption, w = cell_w }
            figures_h = math.max(figures_h, value:getSize().h + caption:getSize().h + U(2))
        end
    end
    local btn_h = U(46)
    local card_pad = U(16)
    local next_cw, next_ch = U(76), U(114)
    local card_h = nxt and next_ch + 2 * card_pad or 0

    local top, bottom = U(wide and 34 or 40), H - U(wide and 30 or 36)
    local fixed = head_h + U(4) + title_h + stars_h + btn_h
        + (figures_h > 0 and figures_h or 0) + (nxt and card_h + U(14) or 0)
    local gaps = 2 + (figures_h > 0 and 1 or 0)       -- the ones that stretch
    local room = bottom - top - fixed
    local cover_h = 0
    if not wide then
        gaps = gaps + 1
        cover_h = math.max(U(90), math.min(U(nxt and 260 or 380), room - gaps * U(20)))
        room = room - cover_h
    end
    local gap = math.max(U(8), math.min(U(34), math.floor(room / gaps)))
    -- what the gaps do not take is shared over and under
    local y = top + math.max(0, math.floor((room - gaps * gap) / 3))

    if wide then
        local cover, _cw, ch = BigCover.new(book.file, cover_room, H - 2 * U(44))
        add(cover, pad + math.floor(cover_room / 2), math.floor((H - ch) / 2), "center")
    end
    add(head, mid, y, "center")
    y = y + head_h + U(4)
    add(title, mid, y, "center")
    y = y + title_h + gap
    if not wide then
        local cover, _cw, ch = BigCover.new(book.file, math.floor(cover_h / 1.5), cover_h)
        add(cover, mid, y + math.floor((cover_h - ch) / 2), "center")
        y = y + cover_h + gap
    end
    if figures_h > 0 then
        for i, c in ipairs(cells) do
            local cx = x0 + (i - 1) * c.w
            local h = add(c.value, cx + math.floor(c.w / 2), y, "center")
            add(c.caption, cx + math.floor(c.w / 2), y + h + U(2), "center")
            if i > 1 then add(Fill:new{ w = math.max(1, U(1.5)), h = figures_h }, cx, y) end
        end
        y = y + figures_h + gap
    end

    -- the stars
    local stars_w = 5 * star + 4 * star_gap
    local sx = mid - math.floor(stars_w / 2)
    for i = 1, 5 do
        local x = sx + (i - 1) * (star + star_gap)
        add(OptionSheet.iconWidget(i <= self.rating and "img-folder-fav-filled" or "img-folder-fav", star, BLACK), x, y)
        onTap(x - math.floor(star_gap / 2), y - U(8), star + star_gap, star + U(16), function() self:rate(i) end)
    end
    add(hint, mid, y + star + U(6), "center")
    self.stars_rect = Geom:new{ x = x0, y = y, w = inner, h = stars_h }

    -- the foot: the next volume and the buttons
    local by = bottom - btn_h
    if nxt then
        local cy = by - U(14) - card_h
        add(Fill:new{ w = inner, h = card_h, color = PANEL, radius = U(18) }, x0, cy)
        local cover = Rounded.cover(nxt.file, next_cw, next_ch, { fill = true })
        add(cover, x0 + card_pad, cy + card_pad)
        local tx, tw = x0 + card_pad + next_cw + U(18), inner - 2 * card_pad - next_cw - U(18)
        local pill_h = U(44)
        local line = text(nxt.line or _("Next in the series"), 14, { color = TEXT, max_w = tw })
        local name = titleBox(nxt.title, { 23, 21, 19 }, tw, 1, "left", PANEL)
        local lh, nh = line:getSize().h, name:getSize().h
        local ty = cy + math.floor((card_h - lh - nh - U(10) - pill_h) / 2)
        add(line, tx, ty)
        add(name, tx, ty + lh)
        add(button((nxt.pct or 0) > 0 and _("Continue reading") or _("Read now"), tw, pill_h, true, "play"), tx, ty + lh + nh + U(10))
        onTap(x0, cy, inner, card_h, function() self:readNext() end)
    end
    local bgap = U(12)
    local free = inner - 2 * bgap
    local w1, w2 = math.floor(free * 0.46), math.floor(free * 0.34)
    local w3 = free - w1 - w2
    local bx = x0
    for _i, b in ipairs({
        { _("Back to Home"), w1, function() self:goHome() end },
        { _("See highlights"), w2, function() self:highlights() end },
        { _("More"), w3, function(rect) self:more(rect) end },
    }) do
        add(button(b[1], b[2], btn_h), bx, by)
        local rect = Geom:new{ x = bx, y = by, w = b[2], h = btn_h }
        onTap(bx, by - U(6), b[2], btn_h + U(12), function() b[3](rect) end)
        bx = bx + b[2] + bgap
    end

    -- the way back to the last page of the book
    local close = U(24)
    add(LuminaWidgets.icon("close", close), W - U(28) - close, U(28))
    onTap(W - U(72), 0, U(72), U(72), function() self:onClose() end)

    self[1] = FrameContainer:new{
        width = W, height = H, bordersize = 0, padding = 0, margin = 0, background = WHITE, layer,
    }
end

-- ── What it does ──

function Page:onTapPage(_ev, ges)
    local p = ges.pos
    for _i, t in ipairs(self.taps) do
        if p.x >= t.x and p.x < t.x + t.w and p.y >= t.y and p.y < t.y + t.h then
            t.run()
            break
        end
    end
    return true
end

-- Going back a page, as in the book, leaves the page.
function Page:onSwipePage(_ev, ges)
    if ges.direction == "east" or ges.direction == "south" then self:onClose() end
    return true
end

-- Tapping the rating it has takes it away, as in Book Details.
function Page:rate(n)
    local new = self.rating == n and 0 or n
    if not Review.setRating(self.book.file, new > 0 and new or nil) then
        require("lumina.ui.toast").error(_("The rating could not be saved."))
        return
    end
    self.rating = new
    self:build()
    UIManager:setDirty(self, "ui", self.stars_rect)
end

function Page:readNext()
    local file = self.next_book.file
    self:onClose()
    UIManager:nextTick(function()
        -- (no screen of Lumina to give: the one the book was opened from stays the one to go back to)
        require("lumina.ui.reader").open(nil, file)
    end)
end

function Page:goHome()
    local ui = self.ui
    self:onClose()
    UIManager:nextTick(function()
        if ui.lumina and ui.lumina.showHome then
            ui.lumina:showHome()
        else
            ui:handleEvent(require("ui/event"):new("Home"))
        end
    end)
end

-- Book Details over this page: what is changed there (the rating) shows here when it closes.
function Page:details(view)
    require("lumina.ui.book_details").show(self.book.file, nil, function()
        if current ~= self then return end
        self.rating = Review.get(self.book.file).rating
        self:build()
        UIManager:setDirty(self, "ui")
    end, false, view)
end

function Page:highlights() self:details("annotations") end

-- The rest of what KOReader's own box offers.
function Page:more(anchor)
    local ui, status = self.ui, self.ui.status
    local summary = ui.doc_settings:readSetting("summary") or {}
    local collate = G_reader_settings:readSetting("collate")
    local function leaving(fn)
        return function()
            self:onClose()
            UIManager:nextTick(fn)
        end
    end
    local items = {
        {
            text = summary.status == "complete" and _("Mark as reading") or _("Mark as finished"), icon = "book-open-text",
            action = function() Review.setStatus(ui.document.file, summary.status == "complete" and "reading" or "finished") end,
        },
        {
            text = _("View Details"), icon = "notepad-text",
            action = function() self:details() end,
        },
        { text = _("Go to beginning"), icon = "undo", action = leaving(function() ui.gotopage:onGoToBeginning() end) },
    }
    if collate ~= "access" and collate ~= "date" then
        items[#items + 1] = {
            text = _("Open next file"), icon = "arrow-right",
            action = leaving(function() status:onOpenNextOrPreviousFileInFolder() end),
        }
    end
    items[#items + 1] = { text = _("Delete file"), icon = "trash-2", danger = true, action = leaving(function() status:deleteFile() end) }
    require("lumina.ui.book_menu").show{ items = items, anchor = anchor }
end

function Page:onClose()
    UIManager:close(self, "full")
    return true
end

function Page:onCloseWidget()
    if current == self then current = nil end
end

-- The device was turned while it is on screen.
function Page:onSetDimensions()
    self:build()
    UIManager:setDirty(self, "ui")
end
Page.onScreenResize = Page.onSetDimensions

function EndOfBook.close()
    if current then UIManager:close(current) end
end

function EndOfBook.show(ui)
    if current then return true end
    local file = ui and ui.document and ui.document.file
    if not file then return false end
    local ok, page = pcall(function()
        return Page:new{ ui = ui, book = CurrentBook.get(file) }
    end)
    if not ok then
        logger.warn("Lumina: the end of book page failed:", tostring(page))
        return false
    end
    current = page
    UIManager:show(page, "full")
    return true
end

return EndOfBook
