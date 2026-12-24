-- lumina/ui/sleep_screen.lua — Lumina
-- What the screen shows while the device sleeps (Settings > Sleep screen):
--   cover     the cover of the book being read, big, with its title and how far it is
--   quote     a sentence the reader highlighted, one a day, and the book it is from
--   reading   the month as a calendar, darker the more was read, the days in a row and the book
--   rotate    the three of them, one after the other
--   koreader  KOReader's own sleep screen, untouched
--
-- Each one is drawn on a picture of the whole screen, held upright, that is handed to KOReader's own
-- sleep screen as if it were a cover: turning the screen, how it goes away on waking up and the
-- cleaning of the e-ink stay KOReader's. One that has nothing to show (no book, no highlight, no
-- statistics) gives its place to another; with none left KOReader's shows. So it does when the device
-- is turned off or restarted, and for a book the reader left out of the sleep screen in KOReader. The
-- books KOReader is told not to show the cover of (on hold, finished, or any while none is open) are
-- not shown: as if there were no book.
--
--   SleepScreen.picture()        -> the one to show now (a Blitbuffer) and KOReader's current screen, or
--                                nil when KOReader's own has to show (koreader_hooks.lua hands it over)
--   SleepScreen.render(id, no_book) -> the picture of one, and which one it was in the end; or nil
--   SleepScreen.hidesBook(ui)    whether those options of KOReader leave the current book out
--   SleepScreen.quotePicture(h)  the picture of one highlight, to save as an image
--   SleepScreen.thumb(id, w, h)  a small drawing of it, for the row in Settings

local Blitbuffer    = require("ffi/blitbuffer")
local Device        = require("device")
local Geom          = require("ui/geometry")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TextWidget    = require("ui/widget/textwidget")
local Widget        = require("ui/widget/widget")
local logger        = require("logger")
local _             = require("lumina.i18n")
local BigCover      = require("lumina.ui.big_cover")
local CurrentBook   = require("lumina.data.current_book")
local LuminaDates   = require("lumina.data.dates")
local LuminaPrefs   = require("lumina.data.prefs")
local LuminaStats   = require("lumina.data.stats")
local LuminaWidgets = require("lumina.ui.widgets")
local OptionSheet   = require("lumina.ui.option_sheet")

local Screen = Device.screen
local function U(n) return Screen:scaleBySize(n) end

local BLACK, WHITE = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE
local PANEL  = Blitbuffer.COLOR_GRAY_E or Blitbuffer.COLOR_LIGHT_GRAY
local TEXT   = Blitbuffer.Color8(0x33)   -- what goes with the main text
local TRACK  = Blitbuffer.Color8(0xC4)
local EDGE   = Blitbuffer.Color8(0xCC)
local MARK   = Blitbuffer.Color8(0x99)
-- The days of the calendar: a little reading, more, close to the daily goal, the goal reached.
local LEVELS = { Blitbuffer.Color8(0xDC), Blitbuffer.Color8(0xB4), Blitbuffer.Color8(0x77), Blitbuffer.Color8(0x22) }

local SleepScreen = {}

SleepScreen.ORDER = { "cover", "quote", "reading" }

-- ── Pieces, drawn straight on the picture ──

local function text(str, size, o)
    o = o or {}
    return TextWidget:new{
        text = str, face = o.title and LuminaWidgets.titleFace(size) or LuminaWidgets.face(size),
        bold = o.bold, fgcolor = o.color, max_width = o.max_w,
    }
end

-- Draws `widget` with its left edge at x (or its right one, or its middle: align) and lets go of it.
-- Returns its height and width.
local function put(bb, widget, x, y, align)
    local size = widget:getSize()
    local w, h = size.w, size.h
    if align == "center" then x = x - math.floor(w / 2) elseif align == "right" then x = x - w end
    widget:paintTo(bb, x, y)
    if widget.free then widget:free() end
    return h, w
end

local function lineHeight(size)
    local t = text("Ag", size)
    local h = t:getSize().h
    t:free()
    return h
end

-- A text in the serif of the titles at the biggest of `sizes` that takes at most `lines` lines; cut
-- at the smallest.
local function titleBox(str, sizes, w, lines, align, bg)
    local box
    for i, size in ipairs(sizes) do
        local args = {
            text = str, face = LuminaWidgets.titleFace(size), bold = true, width = w,
            alignment = align or "left", line_height = 0.15, bgcolor = bg or WHITE,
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

-- The bar with, under it, how much is read and the time left. Returns its height; what is turned
-- off in Settings is left out (`dry`: only the height).
local function progress(bb, book, x, y, w, size, dry)
    local show_pct, show_left = LuminaPrefs.get("sleep_percent"), LuminaPrefs.get("sleep_time_left")
    local pct = book.pct or 0
    local state = (book.done and _("Finished")) or (book.onhold and _("On hold"))
        or string.format("%d%%", math.floor(pct * 100 + 0.5))
    local left = show_left and book.seconds_left
        and string.format(_("%s left"), LuminaDates.duration(book.seconds_left)) or nil
    if not show_pct and not left then return 0 end
    local h = 0
    if show_pct then
        local bar = U(8)
        if not dry then
            bb:paintRoundedRect(x, y, w, bar, TRACK, math.floor(bar / 2))
            if pct > 0 then
                bb:paintRoundedRect(x, y, math.max(bar, math.floor(w * math.min(1, pct))), bar, BLACK, math.floor(bar / 2))
            end
        end
        h = bar + U(8)
    end
    if not dry then
        if show_pct then
            local _h, taken = put(bb, text(state, size, { bold = true }), x, y + h)
            if left then put(bb, text(left, size, { max_w = w - taken - U(10) }), x + w, y + h, "right") end
        else
            put(bb, text(left, size, { max_w = w }), x + math.floor(w / 2), y + h, "center")
        end
    end
    return h + lineHeight(size)
end

-- The battery at the foot, in the middle. Returns where the foot starts.
local function foot(bb, W, H)
    if not LuminaPrefs.get("sleep_battery") then return H - U(30) end
    local Battery = require("lumina.ui.battery")
    if not Battery.state() then return H - U(30) end
    local slot = U(26)
    local y = H - U(24) - slot
    put(bb, Battery:new{ size = slot, slot_h = slot, style = "percent" }, math.floor(W / 2), y, "center")
    return y
end

-- ── The screens. Each returns false when it has nothing to show, before drawing anything. ──

local DRAW = {}

function DRAW.cover(bb, W, H, book)
    if not book then return false end
    local bottom = foot(bb, W, H) - U(14)
    local top = U(34)
    local text_w = W - 2 * U(48)
    local title = titleBox(book.title, { 36, 32, 28, 24 }, text_w, 2, "center")
    local title_h = title:getSize().h
    local author_h = book.author and lineHeight(18) + U(5) or 0
    local bar_h = progress(bb, book, 0, 0, U(330), 15, true)
    local rest = U(26) + title_h + author_h + (bar_h > 0 and U(24) + bar_h or 0)
    local room = bottom - top - rest
    local cover_h = math.min(U(520), room)
    local cover_w = math.min(math.floor(cover_h / 1.5), math.floor(W * 0.62))
    local cover, cw, ch = BigCover.new(book.file, cover_w, cover_h)
    local y = top + math.max(0, math.floor((bottom - top - rest - ch) / 2))
    local mid = math.floor(W / 2)
    put(bb, cover, mid, y, "center")
    y = y + ch + U(26)
    put(bb, title, mid, y, "center")
    y = y + title_h
    if book.author then
        put(bb, text(book.author, 18, { color = TEXT, max_w = text_w }), mid, y + U(5), "center")
        y = y + author_h
    end
    local bar_w = math.max(cw, U(240))
    progress(bb, book, mid - math.floor(bar_w / 2), y + U(24), bar_w, 15)
end

-- "Highlighted on November 4", from the date KOReader keeps ("2026-11-04 21:15:00").
local function highlightDate(raw)
    local y, m, d = tostring(raw or ""):match("^(%d%d%d%d)%-(%d%d)%-(%d%d)")
    if not y then return nil end
    local ts = os.time{ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = 12 }
    local day = LuminaDates.format(_("%B %e"), ts):gsub("%s+", " "):gsub("^ ", "")
    -- (where the day goes first the name of the month is not a capital inside a sentence)
    if day:match("^%d") then day = day:gsub("%u", string.lower) end
    if y ~= os.date("%Y") then day = string.format(_("%s, %s"), day, y) end
    return string.format(_("Highlighted on %s"), day)
end

-- A highlight { file, text, date } and its book, down to `bottom`.
local function drawQuote(bb, W, h, bottom)
    local pad = U(56)
    local inner = W - 2 * pad

    -- the book, at the foot
    local book = CurrentBook.get(h.file)
    local cover, cw, ch = BigCover.new(h.file, U(88), U(132))
    local x, w = pad + cw + U(20), inner - cw - U(20)
    local title = titleBox(book.title, { 22, 20, 18 }, w, 2)
    local date = highlightDate(h.date)
    local small = lineHeight(16) + U(4)
    local texts_h = title:getSize().h + (book.author and small or 0) + (date and lineHeight(14) + U(8) or 0)
    local block_h = math.max(ch, texts_h)
    local y0 = bottom - block_h
    put(bb, cover, pad, y0 + math.floor((block_h - ch) / 2))
    local y = y0 + math.floor((block_h - texts_h) / 2)
    y = y + put(bb, title, x, y)
    if book.author then
        put(bb, text(book.author, 16, { color = TEXT, max_w = w }), x, y + U(4))
        y = y + small
    end
    if date then put(bb, text(date, 14, { color = TEXT, max_w = w }), x, y + U(8)) end
    local line_y = y0 - U(24)
    bb:paintRect(pad, line_y, inner, math.max(1, U(1.5)), MARK)

    -- the mark: the ink is at the top of its line, so the room it takes is less than its height
    local mark = TextWidget:new{ text = "\u{201C}", face = LuminaWidgets.titleFace(150), fgcolor = MARK, bold = true }
    local mark_h = mark:getSize().h
    local top = U(40)
    put(bb, mark, pad - U(8), top - math.floor(mark_h * 0.16))
    local y1 = top + math.floor(mark_h * 0.34)

    -- the sentence, as big as it fits, in the middle of what is left
    local room = line_y - U(24) - y1
    local box
    local sizes = { 40, 37, 34, 31, 28, 26, 24, 22, 20, 18, 16 }
    for i, size in ipairs(sizes) do
        local args = { text = h.text, face = LuminaWidgets.titleFace(size), width = inner, line_height = 0.35 }
        box = TextBoxWidget:new(args)
        if box:getSize().h <= room then break end
        box:free()
        if i == #sizes then
            args.height, args.height_adjust, args.height_overflow_show_ellipsis = room, true, true
            box = TextBoxWidget:new(args)
        end
    end
    put(bb, box, pad, y1 + math.floor(math.max(0, room - box:getSize().h) / 2))
end

function DRAW.quote(bb, W, H)
    local h = require("lumina.data.daily_highlight").pick()
    if not h then return false end
    drawQuote(bb, W, h, foot(bb, W, H) - U(26))
end

-- The picture of any highlight { file, text, date }, to save (ui/share_image.lua): no taller than 5:4, the
-- shape the pictures shared on a phone have.
function SleepScreen.quotePicture(h)
    local W = math.min(Screen:getWidth(), Screen:getHeight())
    local H = math.min(math.max(Screen:getWidth(), Screen:getHeight()), math.floor(W * 1.25))
    local bb = Blitbuffer.new(W, H, Screen.bb:getType())
    bb:fill(WHITE)
    drawQuote(bb, W, h, H - U(44))
    return bb
end

-- The seconds read on each day of this month, the total and the days with reading.
local function monthData(by_day)
    local now = os.date("*t")
    local days = os.date("*t", os.time{ year = now.year, month = now.month + 1, day = 0, hour = 12 }).day
    local first = os.date("*t", os.time{ year = now.year, month = now.month, day = 1, hour = 12 }).wday
    local m = { count = days, today = now.day, offset = (first - LuminaDates.weekStart()) % 7, total = 0, read = 0 }
    for d = 1, days do
        local s = by_day[string.format("%04d-%02d-%02d", now.year, now.month, d)] or 0
        m[d] = s
        m.total = m.total + s
        if s > 0 then m.read = m.read + 1 end
    end
    m.rows = math.ceil((m.offset + days) / 7)
    return m
end

local function paintCalendar(bb, m, x, y, cell_w, cell_h, gap)
    local goal = math.max(60, (tonumber(LuminaPrefs.get("goal_daily_min")) or 30) * 60)
    local radius = U(10)
    local thin, thick = math.max(1, U(1.5)), math.max(2, U(3))
    for d = 1, m.count do
        local slot = m.offset + d - 1
        local cx = x + (slot % 7) * (cell_w + gap)
        local cy = y + math.floor(slot / 7) * (cell_h + gap)
        local s = m[d]
        local level = s <= 0 and 0 or (s >= goal and 4) or math.floor(s / goal * 3) + 1
        local fill = LEVELS[level] or WHITE
        local line = (d == m.today and thick) or (level == 0 and thin) or 0
        bb:paintRoundedRect(cx, cy, cell_w, cell_h, line > 0 and (d == m.today and BLACK or EDGE) or fill, radius)
        if line > 0 then
            -- (a dark today keeps its edge apart with a white line)
            local inner = line
            if d == m.today and level == 4 then
                bb:paintRoundedRect(cx + line, cy + line, cell_w - 2 * line, cell_h - 2 * line, WHITE, radius - line)
                inner = line + math.max(1, U(2))
            end
            bb:paintRoundedRect(cx + inner, cy + inner, cell_w - 2 * inner, cell_h - 2 * inner, fill,
                math.max(1, radius - inner))
        end
        local t = text(tostring(d), 16, {
            color = (level >= 3 and WHITE) or (d > m.today and MARK) or BLACK, bold = d == m.today,
        })
        put(bb, t, cx + math.floor(cell_w / 2), cy + math.floor((cell_h - t:getSize().h) / 2), "center")
    end
end

local function capital(s)
    return (s:gsub("^%l", string.upper))
end

function DRAW.reading(bb, W, H, book)
    if not LuminaStats.exists() then return false end
    -- the pages of today are still in the memory of the statistics (it saves them when the device
    -- sleeps, a moment after this)
    LuminaStats.flushPending()
    local map = LuminaStats.hasData() and LuminaStats.heatmap(6)
    if not map then return false end
    local m = monthData(map.by_day)
    local bottom = foot(bb, W, H) - U(22)
    local pad = U(48)
    local inner = W - 2 * pad

    -- the book, in a grey card at the foot
    if book then
        local in_pad = U(16)
        local cover, cw, ch = BigCover.new(book.file, U(76), U(114))
        local x, w = pad + in_pad + cw + U(18), inner - 2 * in_pad - cw - U(18)
        local title = titleBox(book.title, { 22, 20, 18 }, w, 1, "left", PANEL)
        local bar_h = progress(bb, book, 0, 0, w, 14, true)
        local author_h = book.author and lineHeight(15) + U(2) or 0
        local title_h = title:getSize().h
        local texts_h = title_h + author_h + (bar_h > 0 and U(12) + bar_h or 0)
        local card_h = math.max(ch, texts_h) + 2 * in_pad
        local y0 = bottom - card_h
        bb:paintRoundedRect(pad, y0, inner, card_h, PANEL, U(16))
        put(bb, cover, pad + in_pad, y0 + math.floor((card_h - ch) / 2))
        local y = y0 + math.floor((card_h - texts_h) / 2)
        put(bb, title, x, y)
        y = y + title_h
        if book.author then
            put(bb, text(book.author, 15, { color = TEXT, max_w = w }), x, y + U(2))
            y = y + author_h
        end
        progress(bb, book, x, y + U(12), w, 14)
        bottom = y0 - U(20)
    end

    -- the month and its time, on the same line
    local top = U(46)
    local month = text(capital(LuminaDates.format("%B", os.time())), 40, { title = true, bold = true, max_w = math.floor(inner * 0.6) })
    local month_h, month_base = month:getSize().h, month:getBaseline()
    local _h, month_w = put(bb, month, pad, top)
    local total = text(string.format(_("%s of reading"), LuminaDates.duration(m.total)), 17,
        { color = TEXT, max_w = inner - month_w - U(16) })
    put(bb, total, W - pad, top + month_base - total:getBaseline(), "right")
    local y = top + month_h + U(18)

    -- the days in a row, over the card
    local streak = (LuminaStats.streaks() or {}).current or 0
    local number, words = streak, _("days reading in a row")
    if streak < 2 then number, words = m.read, m.read == 1 and _("day with reading this month") or _("days with reading this month") end
    local big = text(tostring(number), 52, { title = true, bold = true })
    local big_h, big_base = big:getSize().h, big:getBaseline()

    -- the calendar takes what is left, no taller than it looks well
    local gap = U(8)
    local cell_w = math.floor((inner - 6 * gap) / 7)
    local head_h = lineHeight(14) + U(8)
    local room = bottom - big_h - U(14) - y - head_h
    local cell_h = math.min(U(60), cell_w, math.floor((room - (m.rows - 1) * gap) / m.rows))
    local week_start = LuminaDates.weekStart()
    for i = 0, 6 do
        -- (January 4, 2026 was a Sunday)
        local name = LuminaDates.format("%a", os.time{ year = 2026, month = 1, day = 4 + week_start - 1 + i, hour = 12 })
        put(bb, text(name:match("^[%z\1-\127\194-\244][\128-\191]*"):upper(), 14, { color = TEXT }),
            pad + i * (cell_w + gap) + math.floor(cell_w / 2), y, "center")
    end
    y = y + head_h
    paintCalendar(bb, m, pad, y, cell_w, cell_h, gap)
    y = y + m.rows * (cell_h + gap) - gap

    y = y + math.max(U(8), math.floor((bottom - y - big_h) / 2))
    local _bh, big_w = put(bb, big, pad, y)
    local label = text(words, 19, { max_w = inner - big_w - U(12) })
    put(bb, label, pad + big_w + U(12), y + big_base - label:getBaseline())
end

-- ── The picture ──

local function drawOne(id, book)
    -- upright, whatever way the device is held
    local W = math.min(Screen:getWidth(), Screen:getHeight())
    local H = math.max(Screen:getWidth(), Screen:getHeight())
    local bb = Blitbuffer.new(W, H, Screen.bb:getType())
    bb:fill(WHITE)
    local ok, shown = pcall(DRAW[id], bb, W, H, book)
    if not ok then logger.warn("Lumina: the sleep screen", id, "failed:", tostring(shown)) end
    if ok and shown ~= false then return bb end
    bb:free()
end

local function placeOf(id)
    for i, other in ipairs(SleepScreen.ORDER) do
        if other == id then return i end
    end
    return 0
end

-- The picture of `id` or, when it has nothing to show, the one of the next that has. With `no_book`
-- the current book is left out of it.
function SleepScreen.render(id, no_book)
    local file = not no_book and CurrentBook.file()
    local book = file and CurrentBook.get(file) or nil
    local n, first = #SleepScreen.ORDER, placeOf(id)
    for i = 0, n - 1 do
        local this = SleepScreen.ORDER[(first - 1 + i) % n + 1]
        local bb = drawOne(this, book)
        if bb then return bb, this end
    end
end

local LAST = "lumina_sleep_last"     -- the one "rotate" showed last

-- What KOReader keeps about the current book, or nil when it was never opened.
local function bookSettings(ui)
    if ui.document then return ui.doc_settings end
    local file = CurrentBook.file()
    if not file then return nil end
    local ok, settings = pcall(function()
        local BookList = require("ui/widget/booklist")
        return BookList.hasBookBeenOpened(file) and BookList.getDocSettings(file)
    end)
    return ok and settings or nil
end

-- KOReader lets a book be left out of the sleep screen ("Exclude this book's content and cover").
local function excluded(ui)
    local settings = bookSettings(ui)
    return settings and settings:isTrue("exclude_screensaver")
end

function SleepScreen.hidesBook(ui)
    local function on(name) return G_reader_settings:isTrue("screensaver_" .. name) end
    if on("hide_cover_in_filemanager") then
        -- (a parked book is still open for KOReader, but it was left: a screen of Lumina is on show)
        local Park = package.loaded["lumina.ui.park"]
        if not ui.document or (Park and Park.isParked()) then return true end
    end
    local finished, on_hold = on("exclude_finished_books"), on("exclude_on_hold_books")
    local settings = (finished or on_hold) and bookSettings(ui)
    local summary = settings and settings:readSetting("summary")
    local status = type(summary) == "table" and summary.status
    return (finished and status == "complete") or (on_hold and status == "abandoned") or false
end

function SleepScreen.picture()
    local id = LuminaPrefs.get("sleep_screen")
    local rotate = id == "rotate"
    if rotate then
        id = SleepScreen.ORDER[placeOf(G_reader_settings:readSetting(LAST)) % #SleepScreen.ORDER + 1]
    end
    if not DRAW[id] then return nil end
    local ui = require("apps/reader/readerui").instance or require("apps/filemanager/filemanager").instance
    if not ui or excluded(ui) then return nil end
    local bb, shown = SleepScreen.render(id, SleepScreen.hidesBook(ui))
    if rotate and bb then G_reader_settings:saveSetting(LAST, shown) end
    -- KOReader shows a picture with its own colours in night mode, by turning it over before the
    -- screen does; this one is a page, which goes dark as the others (its covers do not).
    if bb and Screen.night_mode then bb:invertRect(0, 0, bb:getWidth(), bb:getHeight()) end
    return bb, ui
end

-- ── The drawings of Settings ──

local Thumb = Widget:extend{ width = 0, height = 0, id = nil }

function Thumb:init() self.dimen = Geom:new{ w = self.width, h = self.height } end
function Thumb:getSize() return self.dimen end

local GLYPHS = { rotate = "refresh-cw", koreader = "koreader" }
-- the days of the small calendar, by their level
local DAYS = { 1, 2, 0, 3, 2,  2, 3, 1, 0, 2,  3, 1, 2, 3, 3,  1, 2, 3, 2, 1 }
local TONES = { [0] = WHITE, Blitbuffer.Color8(0xCC), Blitbuffer.Color8(0x88), Blitbuffer.Color8(0x22) }
local INK = Blitbuffer.Color8(0x55)

function Thumb:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    local w, h = self.width, self.height
    bb:paintRoundedRect(x, y, w, h, PANEL, U(8))
    local mid = x + math.floor(w / 2)
    local function line(lw, ly)
        bb:paintRoundedRect(mid - math.floor(lw / 2), ly, lw, U(3), INK, math.floor(U(3) / 2))
    end
    if self.id == "cover" then
        local cw, ch = U(22), U(33)
        local top = y + math.floor((h - ch - U(10)) / 2)
        bb:paintRoundedRect(mid - math.floor(cw / 2), top, cw, ch, INK, U(2))
        line(cw, top + ch + U(7))
    elseif self.id == "quote" then
        local mark = TextWidget:new{ text = "\u{201C}", face = LuminaWidgets.titleFace(30), bold = true,
            fgcolor = Blitbuffer.Color8(0x77) }
        put(bb, mark, mid, y + U(8), "center")
        local top = y + math.floor(h * 0.52)
        line(U(28), top)
        line(U(28), top + U(6))
        line(U(18), top + U(12))
    elseif self.id == "reading" then
        local c, g = U(6), U(2)
        local left, top = mid - math.floor((5 * c + 4 * g) / 2), y + math.floor((h - 4 * c - 3 * g) / 2)
        for i, level in ipairs(DAYS) do
            bb:paintRect(left + ((i - 1) % 5) * (c + g), top + math.floor((i - 1) / 5) * (c + g), c, c, TONES[level])
        end
    else
        local size = U(26)
        put(bb, OptionSheet.iconWidget(GLYPHS[self.id], size), mid, y + math.floor((h - size) / 2), "center")
    end
end

function SleepScreen.thumb(id, w, h)
    return Thumb:new{ width = w, height = h, id = id }
end

return SleepScreen
