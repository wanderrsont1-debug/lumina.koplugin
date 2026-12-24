-- lumina/ui/year_review.lua — Lumina
-- "Your year of reading": a year on one screen, opened from the Year tab of the statistics. The year
-- in big, the books read, the hours and the days with reading, the twelve months as bars with the
-- best one in black, and the covers of the books finished in it. The arrows (or a swipe) go to the
-- years before; "Save as image" keeps it as a picture.
--
--   YearReview.show(back)   `back`: how many years ago (0, this one)
--
-- The numbers are the ones of the Year tab (LuminaStats.general).

local Blitbuffer      = require("ffi/blitbuffer")
local Device          = require("device")
local FrameContainer  = require("ui/widget/container/framecontainer")
local Geom            = require("ui/geometry")
local GestureRange    = require("ui/gesturerange")
local InputContainer  = require("ui/widget/container/inputcontainer")
local OverlapGroup    = require("ui/widget/overlapgroup")
local TextBoxWidget   = require("ui/widget/textboxwidget")
local TextWidget      = require("ui/widget/textwidget")
local UIManager       = require("ui/uimanager")
local Widget          = require("ui/widget/widget")
local _               = require("lumina.i18n")
local LuminaDates     = require("lumina.data.dates")
local LuminaStats     = require("lumina.data.stats")
local LuminaWidgets   = require("lumina.ui.widgets")
local Rounded         = require("lumina.ui.rounded")
local ShareImage      = require("lumina.ui.share_image")

local Screen = Device.screen
local function U(n) return Screen:scaleBySize(n) end

local BLACK, WHITE = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE
local BAND = Blitbuffer.Color8(0x1C)
local TEXT = Blitbuffer.Color8(0x33)
local LINE = Blitbuffer.Color8(0xBB)
local BAR  = Blitbuffer.Color8(0xB8)
local DIM  = Blitbuffer.Color8(0x77)     -- an arrow with no year to go to

local MAX_COLS = 16     -- of covers: past them they would be too small to tell

local YearReview = {}

local Page = InputContainer:extend{
    name = "lumina_year_review",
    covers_fullscreen = true,
    dithered = true,
    back = 0,
    export = false,     -- to be saved as an image: nothing to tap on it
}

-- ── Pieces ──

local function text(str, size, o)
    o = o or {}
    return TextWidget:new{
        text = str, face = o.title and LuminaWidgets.titleFace(size) or LuminaWidgets.face(size),
        bold = o.bold, fgcolor = o.color, max_width = o.max_w,
    }
end

-- At the biggest of `sizes` that fits in `w`; cut at the smallest.
local function fitText(str, sizes, w, o)
    for i, size in ipairs(sizes) do
        local last = i == #sizes
        local t = text(str, size, { title = o.title, bold = o.bold, color = o.color, max_w = last and w or nil })
        if last or t:getSize().w <= w then return t end
        t:free()
    end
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

-- "‹" or "›" in lines of one colour (an icon would come out black on the black band).
local Arrow = Widget:extend{ size = 0, left = true, color = WHITE }
function Arrow:getSize() return Geom:new{ w = self.size, h = self.size } end
function Arrow:paintTo(bb, x, y)
    local half, thick = math.floor(self.size * 0.3), math.max(2, U(3))
    local cx, cy = x + math.floor(self.size / 2), y + math.floor(self.size / 2)
    for i = -half, half do
        local dx = math.abs(i) - math.floor(half / 2)
        bb:paintRect(cx + (self.left and dx or -dx) - math.floor(thick / 2), cy + i, thick, 1, self.color)
    end
end

local Cross = Widget:extend{ size = 0, color = WHITE }
function Cross:getSize() return Geom:new{ w = self.size, h = self.size } end
function Cross:paintTo(bb, x, y)
    local n, thick = math.floor(self.size * 0.62), math.max(2, U(2.5))
    local off = math.floor((self.size - n) / 2)
    for i = 0, n do
        bb:paintRect(x + off + i - math.floor(thick / 2), y + off + i, thick, 1, self.color)
        bb:paintRect(x + off + n - i - math.floor(thick / 2), y + off + i, thick, 1, self.color)
    end
end

local function hoursText(seconds)
    if seconds < 3600 then return LuminaDates.duration(seconds) end
    return string.format(_("%d h"), math.floor(seconds / 3600 + 0.5))
end

local function capital(s) return (s:gsub("^%l", string.upper)) end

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
    self:build()
end

-- How many columns and rows show `n` covers, as big as they come, in w x h: columns, rows, width
-- and height of a cover. Never more than `least` to a row unless they do not all fit.
local function wall(n, w, h, gap, least)
    local cols, rows, cw, ch
    for c = math.min(least, math.max(4, n)), MAX_COLS do
        cols = c
        cw = math.floor((w - (c - 1) * gap) / c)
        ch = math.floor(cw * 1.5)
        rows = math.floor((h + gap) / (ch + gap))
        if c * rows >= n then break end
    end
    return cols, rows, cw, ch
end

function Page:build()
    local W, H = Screen:getWidth(), Screen:getHeight()
    self.dimen.w, self.dimen.h = W, H
    if self[1] then self[1]:free() end
    self.taps = {}
    local layer = OverlapGroup:new{ dimen = Geom:new{ w = W, h = H } }
    local function add(widget, x, y, align)
        local size = widget:getSize()
        if align == "center" then x = x - math.floor(size.w / 2) elseif align == "right" then x = x - size.w end
        widget.overlap_offset = { math.floor(x), math.floor(y) }
        layer[#layer + 1] = widget
        return size.h, size.w
    end
    local function onTap(x, y, w, h, run) self.taps[#self.taps + 1] = { x = x, y = y, w = w, h = h, run = run } end

    local d = LuminaStats.exists() and LuminaStats.hasData() and LuminaStats.general("year", true, self.back) or nil
    local year = d and d.year or tonumber(os.date("%Y")) - self.back
    self.year = year
    self.can_prev, self.can_next = d ~= nil and year > (d.min_year or year), self.back > 0

    -- the black band: at the top, or at the left on a screen held sideways
    local wide = W > H
    local pad = U(44)
    local band_w = wide and math.floor(W * 0.36) or W
    local label = text(_("Your year of reading"), 18, { color = WHITE, max_w = band_w - pad - (wide and U(20) or U(80)) })
    local arrow, arrow_gap = U(38), U(14)
    local arrows_w = 2 * arrow + arrow_gap
    local number = fitText(tostring(year), { 112, 100, 88, 76, 64 }, band_w - pad - (wide and U(20) or arrows_w + pad + U(16)),
        { title = true, bold = true, color = WHITE })
    local number_h = number:getSize().h
    local top = U(wide and 44 or 32)
    -- (the ink of the figures is shorter than the line they are on)
    local number_y = top + label:getSize().h - math.floor(number_h * 0.08)
    local band_h = wide and H or number_y + math.floor(number_h * 0.92) + U(14)
    add(Fill:new{ w = band_w, h = band_h, color = BAND }, 0, 0)
    add(label, pad, top)
    add(number, pad, number_y)
    local ax, ay
    if wide then
        ax, ay = pad - U(8), H - U(44) - arrow
    else
        ax, ay = W - pad - arrows_w + U(8), number_y + math.floor((number_h - arrow) / 2)
    end
    if not self.export and (self.can_prev or self.can_next) then
        add(Arrow:new{ size = arrow, left = true, color = self.can_prev and WHITE or DIM }, ax, ay)
        add(Arrow:new{ size = arrow, left = false, color = self.can_next and WHITE or DIM }, ax + arrow + arrow_gap, ay)
        onTap(ax - U(8), ay - U(12), arrow + arrow_gap / 2 + U(8), arrow + U(24), function() self:go(1) end)
        onTap(ax + arrow + arrow_gap / 2, ay - U(12), arrow + arrow_gap / 2 + U(12), arrow + U(24), function() self:go(-1) end)
    end
    local close = U(30)
    if not self.export then
        add(Cross:new{ size = close, color = wide and BLACK or WHITE }, W - U(24) - close, U(22))
        onTap(W - U(72), 0, U(72), U(68), function() self:onClose() end)
        if d and d.seconds > 0 then
            local save = text(_("Save as image"), 15, { bold = true, color = wide and WHITE or BLACK })
            local ss, bh = save:getSize(), U(32)
            local bw = ss.w + 2 * U(14)
            local bx, by = W - U(80) - bw, U(22) + math.floor((close - bh) / 2)
            add(Fill:new{ w = bw, h = bh, color = wide and BAND or WHITE, radius = math.floor(bh / 2) }, bx, by)
            add(save, bx + U(14), by + math.floor((bh - ss.h) / 2))
            onTap(bx - U(8), 0, bw + U(16), U(64), function() self:saveImage() end)
        end
    end

    local x0 = wide and band_w + U(36) or pad
    local inner = W - x0 - (wide and U(36) or pad)
    local y = wide and U(64) or band_h + U(24)
    local bottom = H - U(30)

    if not d or d.seconds <= 0 then
        local message = d and string.format(_("No reading in %d."), year)
            or _("There are no reading statistics yet. Read a little with KOReader's Reading statistics turned on and they will show here.")
        local box = TextBoxWidget:new{ text = message, face = LuminaWidgets.face(17), fgcolor = TEXT, width = inner, alignment = "center" }
        add(box, x0, y + math.floor((bottom - y) / 3))
    else
        -- books, hours, days
        local n = d.finished or 0
        local cells = {
            { tostring(n), n == 1 and _("book read") or _("books read") },
            { hoursText(d.seconds), _("of reading") },
            { tostring(d.days), d.days == 1 and _("day with reading") or _("days with reading") },
        }
        local cell_w, tall = math.floor(inner / 3), 0
        for i, c in ipairs(cells) do
            local x = x0 + (i - 1) * cell_w + (i > 1 and U(18) or 0)
            local room = cell_w - U(i > 1 and 24 or 10)
            local value = fitText(c[1], { 40, 36, 32, 28, 24 }, room, { title = true, bold = true })
            local vh = add(value, x, y)
            local ch = add(fitText(c[2], { 15, 14, 13 }, room, { color = TEXT }), x, y + vh)
            tall = math.max(tall, vh + ch)
        end
        for i = 2, 3 do
            add(Fill:new{ w = math.max(1, U(1.5)), h = tall - U(8) }, x0 + (i - 1) * cell_w, y + U(6))
        end
        y = y + tall + U(24)

        -- the best month, in words and among the others
        local best
        for _i, b in ipairs(d.buckets) do
            if not best or b.seconds > best.seconds then best = b end
        end
        local before, after = _("%s was the month you read the most"):match("^(.-)%%s(.*)$")
        local month = LuminaDates.format("%B", best.ts)
        local x = x0
        for _i, part in ipairs({ { before or "", false }, { before == "" and capital(month) or month, true }, { after or "", false } }) do
            if part[1] ~= "" and x0 + inner - x > U(20) then
                local _h, w = add(text(part[1], 17, { bold = part[2], max_w = x0 + inner - x }), x, y)
                x = x + w
            end
        end
        y = y + U(24) + U(10)

        local bars_h = U(wide and 70 or 80)
        local gap = U(8)
        local bw = math.floor((inner - 11 * gap) / 12)
        local note = text(hoursText(best.seconds), 13, { color = TEXT })
        local note_h = note:getSize().h
        local base = y + note_h + U(2) + bars_h
        local letters_h = 0
        for i, b in ipairs(d.buckets) do
            local bx = x0 + (i - 1) * (bw + gap)
            local h = b.seconds > 0 and math.max(U(3), math.floor(bars_h * b.seconds / best.seconds)) or math.max(1, U(1.5))
            local r = math.min(U(5), math.floor(bw / 2))
            if h > 2 * r then
                add(Fill:new{ w = bw, h = h, color = b == best and BLACK or BAR, radius = r }, bx, base - h)
                -- square at the foot
                add(Fill:new{ w = bw, h = r, color = b == best and BLACK or BAR }, bx, base - r)
            else
                add(Fill:new{ w = bw, h = h, color = b == best and BLACK or BAR }, bx, base - h)
            end
            if b == best then
                local nx = math.max(x0, math.min(x0 + inner - note:getSize().w, bx + math.floor((bw - note:getSize().w) / 2)))
                add(note, nx, base - h - note_h - U(2))
            end
            local name = LuminaDates.format("%b", b.ts):match("^[%z\1-\127\194-\244][\128-\191]*"):upper()
            letters_h = add(text(name, 14, { color = b == best and BLACK or TEXT, bold = b == best }), bx + math.floor(bw / 2), base + U(4), "center")
        end
        y = base + U(4) + letters_h + U(22)

        -- the covers, the last book finished first
        local list = d.finished_books or {}
        local room = bottom - y
        if #list == 0 then
            add(text(string.format(_("No books finished in %d yet."), year), 15, { color = TEXT, max_w = inner }), x0, y + math.floor(room / 3))
        elseif room > U(40) then
            local cgap = U(#list > 18 and 8 or 11)
            local cols, rows, cw, ch = wall(#list, inner, room, cgap, 6)
            if rows < 1 then rows, ch, cw = 1, room, math.floor(room / 1.5) end
            local shown = math.min(#list, cols * rows)
            local used = math.ceil(shown / cols)
            local cy = y + math.max(0, math.floor((room - used * (ch + cgap) + cgap) / (used == 1 and 3 or 2)))
            for i = 1, shown do
                local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
                local ok, cover = pcall(Rounded.cover, list[i].file, cw, ch, { fill = true })
                if ok and cover then add(cover, x0 + col * (cw + cgap), cy + row * (ch + cgap)) end
            end
        end
    end

    self[1] = FrameContainer:new{
        width = W, height = H, bordersize = 0, padding = 0, margin = 0, background = WHITE, layer,
    }
end

-- The page as a picture, without what is there to be tapped.
function Page:saveImage()
    return ShareImage.save(_("Your year of reading") .. " " .. self.year, function()
        local page = Page:new{ back = self.back, export = true }
        local bb = Blitbuffer.new(page.dimen.w, page.dimen.h, Screen.bb:getType())
        page:paintTo(bb, 0, 0)
        page:free()
        return bb
    end)
end

-- `n` years back (or forward, -1).
function Page:go(n)
    if (n > 0 and not self.can_prev) or (n < 0 and not self.can_next) then return end
    self.back = self.back + n
    self:build()
    UIManager:setDirty(self, "full")
end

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

function Page:onSwipePage(_ev, ges)
    if ges.direction == "east" then self:go(1)
    elseif ges.direction == "west" then self:go(-1)
    elseif ges.direction == "south" then self:onClose() end
    return true
end

function Page:onClose()
    UIManager:close(self, "full")
    return true
end

function Page:onSetDimensions()
    self:build()
    UIManager:setDirty(self, "ui")
end
Page.onScreenResize = Page.onSetDimensions

function YearReview.show(back)
    local page = Page:new{ back = math.max(0, math.floor(tonumber(back) or 0)) }
    UIManager:show(page, "full")
    return page
end

return YearReview
