-- lumina/ui/center_page.lua — Lumina
-- How the Action center looks: one outlined card for each subject, each with its title, always in this order.
--
--   20:27  Tuesday, December 29                         [battery] 82%
--   ( Turn on and off          ) ( Light                      )    switches, each with its name; brightness and warmth
--   ( Actions: icon and name, six in a row                    )    the reader's own; black while what it turns on is on
--   ( Device: Library, Settings, Sleep, Restart, Hide menu    )
--                         ----                                     closes the menu
--
-- With more than three switches, or without one of the two first cards, each of them takes the whole width.
--
--   CenterPage.build{ width, max_h, switches, sliders, actions, device, page, top }  -> widget, refs
--       switches   { icon = "lumina:wifi", name, say = "Home" or nil, on, hit = ... }
--       sliders    function(width) -> widget, one for each
--       actions    { c = action, on = true | false | nil }; page: the page of them that shows
--       device     { icon, name, hit = ... }
--       max_h      how tall it can be: the actions that do not fit go to other pages
--       top        room above the time, for when there is no bar over it
--   refs.hit(pos)      the `hit` of what is under a point of the screen, or nil
--   refs.strip         the actions: hit(pos) -> "prev", "next", one of `actions` or nil; scroll(dir, remember)

local Blitbuffer    = require("ffi/blitbuffer")
local Device        = require("device")
local Geom          = require("ui/geometry")
local TextWidget    = require("ui/widget/textwidget")
local UIManager     = require("ui/uimanager")
local Widget        = require("ui/widget/widget")
local ActionIcon    = require("lumina.ui.action_icon")
local Canvas        = require("lumina.ui.canvas")
local LuminaBattery = require("lumina.ui.battery")
local LuminaClock   = require("lumina.data.clock")
local LuminaWidgets = require("lumina.ui.widgets")
local Smooth        = require("lumina.ui.smooth")
local _             = require("lumina.i18n")

local Screen = Device.screen
local BLACK, WHITE = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE
local SOFT = Blitbuffer.Color8(0x44)
local OUTLINE, RULE, HANDLE = 0x66, 0xAA, 0x88
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
local function U(n) return Screen:scaleBySize(n) end

local CenterPage = {}

-- The widest of the names in the letters of `size`.
local function widest(names, size)
    local w = 0
    for _i, name in ipairs(names) do
        local t = TextWidget:new{ text = name, face = LuminaWidgets.face(size) }
        w = max(w, t:getSize().w)
        t:free()
    end
    return w
end

-- One size for all the names of a card: the first of `sizes` in which the widest fits, and whether it does.
local function sizeFor(names, sizes, room)
    for _i, size in ipairs(sizes) do
        if widest(names, size) <= room then return size, true end
    end
    return sizes[#sizes], false
end

local function inside(r, x, y) return x >= r.x and x < r.x + r.w and y >= r.y and y < r.y + r.h end

-- ── The actions ────────────────────────────────────────────────────────────
-- Fills its card. Icon and name; the ones that do not fit are on other pages, with arrows beside the title.
local Actions = Widget:extend{ list = nil, width = 0, head = 0, row_h = 0, cols = 6, rows = 1, page = 1 }

function Actions:init()
    self.per_page = self.cols * self.rows
    self.pages = max(1, ceil(#self.list / self.per_page))
    self.page = max(1, min(self.page, self.pages))
    self.dimen = Geom:new{ x = 0, y = 0, w = self.width, h = self.head + self.rows * self.row_h + U(4) }
    self.pad = U(8)
    self.cell_w = floor((self.width - 2 * self.pad) / self.cols)
    local names = {}
    for i, e in ipairs(self.list) do names[i] = e.c.name end
    self.size = sizeFor(names, { 13, 12, 11 }, self.cell_w - U(4))
    self.arrow = U(40)
    self:fill()
end

function Actions:getSize() return self.dimen end

function Actions:fill()
    self:free()
    self.cells = {}
    for i = 1, min(self.per_page, #self.list - (self.page - 1) * self.per_page) do
        local e = self.list[(self.page - 1) * self.per_page + i]
        local icon = ActionIcon.widget(e.c.icon, U(24))
        self.cells[i] = {
            entry = e, icon = e.on and LuminaWidgets.inverted(icon) or icon,
            label = TextWidget:new{
                text = e.c.name, face = LuminaWidgets.face(self.size), max_width = self.cell_w - U(4),
                fgcolor = e.on and WHITE or BLACK,
            },
        }
    end
    if self.pages > 1 then
        self.count = TextWidget:new{ text = string.format(_("%d of %d"), self.page, self.pages), face = LuminaWidgets.face(13) }
        self.prev = self.page > 1 and ActionIcon.widget("lumina:chevron-left", U(18)) or nil
        self.next = self.page < self.pages and ActionIcon.widget("lumina:chevron-right", U(18)) or nil
    end
end

function Actions:place(i)
    return self.pad + (i - 1) % self.cols * self.cell_w, self.head + floor((i - 1) / self.cols) * self.row_h
end

-- The arrows and "1 of 2", at the right end of the line of the title.
function Actions:arrows()
    local count = self.count:getSize()
    local right = self.width - U(4) - self.arrow
    return right - count.w - self.arrow, right, count
end

function Actions:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    for i, cell in ipairs(self.cells) do
        local cx, cy = self:place(i)
        local icon, label = cell.icon:getSize(), cell.label:getSize()
        if cell.entry.on then
            cell.back = cell.back or Smooth.picture(self.cell_w - U(4), self.row_h - U(2), function(ink)
                ink:rect(0, 0, ink.w, ink.h, 0x00, U(12))
            end, 0xFF)
            cell.back:paintTo(bb, x + cx + U(2), y + cy + U(1))
        end
        local top = y + cy + floor((self.row_h - icon.h - U(5) - label.h) / 2)
        cell.icon:paintTo(bb, x + cx + floor((self.cell_w - icon.w) / 2), top)
        cell.label:paintTo(bb, x + cx + floor((self.cell_w - label.w) / 2), top + icon.h + U(5))
    end
    if self.count then
        local left, right, count = self:arrows()
        local mid = y + U(20)
        self.count:paintTo(bb, x + left + self.arrow, mid - floor(count.h / 2))
        for _i, a in ipairs({ { self.prev, left }, { self.next, right } }) do
            if a[1] then
                local s = a[1]:getSize()
                a[1]:paintTo(bb, x + a[2] + floor((self.arrow - s.w) / 2), mid - floor(s.h / 2))
            end
        end
    end
end

function Actions:hit(pos)
    local x, y = pos.x - self.dimen.x, pos.y - self.dimen.y
    if x < 0 or y < 0 or x >= self.dimen.w or y >= self.dimen.h then return nil end
    if y < self.head then
        if self.count then
            local left, right = self:arrows()
            if self.prev and x >= left and x < left + self.arrow then return "prev" end
            if self.next and x >= right then return "next" end
        end
        return nil
    end
    for i, cell in ipairs(self.cells) do
        local cx, cy = self:place(i)
        if inside({ x = cx, y = cy, w = self.cell_w, h = self.row_h }, x, y) then return cell.entry end
    end
end

-- The next page (dir 1) or the one before (-1). `remember(page)` keeps where it is, for when the panel is made again.
function Actions:scroll(dir, remember)
    local target = self.page + dir
    if target < 1 or target > self.pages then return end
    self.page = target
    self:fill()
    if remember then remember(target) end
    UIManager:setDirty("all", function() return "ui", self.dimen end)
end

function Actions:free()
    for _i, cell in ipairs(self.cells or {}) do
        cell.icon:free()
        cell.label:free()
        if cell.back then cell.back:free() end
    end
    for _i, name in ipairs({ "count", "prev", "next" }) do
        if self[name] then self[name]:free() end
        self[name] = nil
    end
    self.cells = {}
end

-- ── The page ───────────────────────────────────────────────────────────────
-- The shapes go in one drawing with smooth edges; the texts and the icons, over it.
local Page = {}
Page.__index = Page

function Page:box(x, y, w, h, grey, r)
    x, y, w, h = floor(x), floor(y), floor(w), floor(h)
    self.shapes[#self.shapes + 1] = function(ink) ink:rect(x, y, w, h, grey, r or 0) end
end

function Page:put(widget, x, y) self.widgets[#self.widgets + 1] = { widget, floor(x), floor(y) } end

-- An icon in the middle of (x, y).
function Page:icon(spec, size, x, y)
    local icon = ActionIcon.widget(spec, size)
    local s = icon:getSize()
    self:put(icon, x - s.w / 2, y - s.h / 2)
end

-- A text whose line has its middle at y, from x on. o: title, bold, color, center (x is its middle then).
function Page:text(text, sizes, x, y, max_w, o)
    o = o or {}
    local t = LuminaWidgets.fitText(text, sizes, max_w, { title = o.title, bold = o.bold, fgcolor = o.color })
    local s = t:getSize()
    self:put(t, o.center and x - s.w / 2 or x, y - s.h / 2)
    return s.w
end

function Page:spot(x, y, w, h, hit) self.spots[#self.spots + 1] = { x = x, y = y, w = w, h = h, hit = hit } end

local HEAD, PAD, GAP, ROW = 34, 14, 10, 42   -- the line of a title, the air inside a card and between two, a row in it

function Page:card(x, y, w, h, title)
    local line = U(1)
    self:box(x, y, w, h, OUTLINE, U(16))
    self:box(x + line, y + line, w - 2 * line, h - 2 * line, 0xFF, U(16) - line)
    self:text(title, { 14, 13 }, x + U(PAD), y + U(20), w - 2 * U(PAD), { title = true, bold = true })
end

-- The time, the date and the battery. Returns its height.
function Page:header(y)
    local right = self.w
    local level = LuminaBattery.state()
    if level then
        local t = TextWidget:new{ text = floor(level + 0.5) .. "%", face = LuminaWidgets.face(15) }
        local s = t:getSize()
        self:put(t, right - s.w, y + U(19) - s.h / 2)
        local size = U(28)
        right = right - s.w - U(6) - size
        self:put(LuminaBattery:new{ size = size, slot_h = size, style = "fill" }, right, y + U(19) - size / 2)
    end
    local w = self:text(LuminaClock.timeText(), { 30, 26 }, 0, y + U(18), right, { title = true, bold = true })
    self:text(LuminaClock.dateText("wlong"), { 15, 14, 13 }, w + U(12), y + U(20), right - w - U(24), { color = SOFT })
    return U(46)
end

-- One switch: the whole row answers.
function Page:switch(s, x, y, w)
    local mid = y + U(ROW) / 2
    self:icon(s.icon, U(22), x + U(11), mid)
    local sw, sw_w = LuminaWidgets.switch(s.on)
    self:put(sw, x + w - sw_w, mid - sw:getSize().h / 2)
    local room = w - sw_w - U(38)
    if s.say then
        self:text(s.name, { 15, 14, 13 }, x + U(32), mid - U(8), room)
        self:text(s.say, { 12 }, x + U(32), mid + U(10), room, { color = SOFT })
    else
        self:text(s.name, { 15, 14, 13 }, x + U(32), mid, room)
    end
    self:spot(x - U(8), y, w + U(16), U(ROW), s.hit)
end

-- The switches, in `cols` columns.
function Page:switches(list, x, y, w, cols)
    local gap = U(36)
    local cw = floor((w - (cols - 1) * gap) / cols)
    for i, s in ipairs(list) do
        self:switch(s, x + (i - 1) % cols * (cw + gap), y + floor((i - 1) / cols) * U(ROW), cw)
    end
end

-- The sliders in `cols` columns, spread over the height h.
function Page:lights(list, x, y, w, h, cols, refs)
    local gap, lines = U(14), ceil(#list / cols)
    local cw = floor((w - (cols - 1) * gap) / cols)
    for i, make in ipairs(list) do
        local slider = make(cw)
        refs.sliders[i] = slider
        local line = h / lines
        self:put(slider, x + (i - 1) % cols * (cw + gap), y + floor((i - 1) / cols) * line + (line - slider:getSize().h) / 2)
    end
end

-- The row of the device: the icon beside the name, or over it when there are more than four or a long name.
local function devicePlan(list, w)
    local names = {}
    for i, d in ipairs(list) do names[i] = d.name end
    local cw = floor(w / #list)
    local size, fits = sizeFor(names, { 13, 12 }, cw - U(32))
    if #list <= 4 and fits then return { beside = true, size = size, cw = cw, h = U(36) } end
    return { size = (sizeFor(names, { 13, 12, 11 }, cw - U(6))), cw = cw, h = U(50) }
end

function Page:device(list, plan, x, y)
    for i, d in ipairs(list) do
        local cx = x + (i - 1) * plan.cw
        if plan.beside then
            local tw = widest({ d.name }, plan.size)
            local from = cx + (plan.cw - U(25) - tw) / 2
            self:icon(d.icon, U(18), from + U(9), y + plan.h / 2)
            self:text(d.name, { plan.size }, from + U(25), y + plan.h / 2, tw + 2)
        else
            self:icon(d.icon, U(19), cx + plan.cw / 2, y + U(15))
            self:text(d.name, { plan.size }, cx + plan.cw / 2, y + U(37), plan.cw - U(6), { center = true })
        end
        if i > 1 then self:box(cx, y + plan.h / 2 - U(9), max(1, U(1)), U(18), RULE) end
        self:spot(cx, y - U(4), plan.cw, plan.h + U(8), d.hit)
    end
end

-- The widget: it knows where it was painted, for the taps.
function Page:finish(h)
    local canvas, shapes = Canvas.of(self.w, h), self.shapes
    canvas:put(Smooth.picture(self.w, h, function(ink)
        for _i, shape in ipairs(shapes) do shape(ink) end
    end, 0xFF), 0, 0)
    for _i, p in ipairs(self.widgets) do canvas:put(p[1], p[2], p[3]) end
    local paint = canvas.paintTo
    function canvas:paintTo(bb, x, y)
        self.dimen.x, self.dimen.y = x, y
        paint(self, bb, x, y)
    end
    return canvas
end

-- How many columns n actions take: up to six are one row, up to twelve two even ones.
local function columns(n)
    if n <= 6 then return max(n, 4) end
    return min(6, ceil(n / 2))
end

function CenterPage.build(o)
    local page = setmetatable({ w = o.width, shapes = {}, widgets = {}, spots = {} }, Page)
    local refs = { sliders = {} }
    local w, gap, half = o.width, U(GAP), floor((o.width - U(GAP)) / 2)
    local switches, sliders, actions, device = o.switches, o.sliders, o.actions, o.device
    local y = o.top or 0
    y = y + page:header(y)

    if #switches > 0 and #switches <= 3 and #sliders > 0 then
        local rows = max(#switches, #sliders)
        local h = U(HEAD) + rows * U(ROW) + U(4)
        page:card(0, y, half, h, _("Turn on and off"))
        page:switches(switches, U(PAD), y + U(HEAD), half - 2 * U(PAD), 1)
        page:card(half + gap, y, w - half - gap, h, _("Light"))
        page:lights(sliders, half + gap + U(10), y + U(HEAD), w - half - gap - 2 * U(10), rows * U(ROW), 1, refs)
        y = y + h + gap
    else
        if #switches > 0 then
            local cols = max(2, floor(w / U(250)))
            local h = U(HEAD) + ceil(#switches / cols) * U(ROW) + U(4)
            page:card(0, y, w, h, _("Turn on and off"))
            page:switches(switches, U(PAD), y + U(HEAD), w - 2 * U(PAD), cols)
            y = y + h + gap
        end
        if #sliders > 0 then
            local h = U(HEAD) + U(ROW) + U(4)
            page:card(0, y, w, h, _("Light"))
            page:lights(sliders, U(10), y + U(HEAD), w - 2 * U(10), U(ROW), #sliders, refs)
            y = y + h + gap
        end
    end

    local plan = #device > 0 and devicePlan(device, w - 2 * U(6)) or nil
    local below = (plan and U(HEAD) + plan.h + U(6) + gap or 0) + U(24)
    if #actions > 0 then
        local cols, row_h = columns(#actions), U(58)
        local room = floor((o.max_h - y - gap - below - U(HEAD) - U(4)) / row_h)
        refs.strip = Actions:new{
            list = actions, width = w, head = U(HEAD), row_h = row_h, cols = cols,
            rows = max(1, min(ceil(#actions / cols), room)), page = o.page or 1,
        }
        local h = refs.strip:getSize().h
        page:card(0, y, w, h, _("Actions"))
        page:put(refs.strip, 0, y)
        y = y + h + gap
    end
    if plan then
        local h = U(HEAD) + plan.h + U(6)
        page:card(0, y, w, h, _("Device"))
        page:device(device, plan, U(6), y + U(HEAD))
        y = y + h + gap
    end

    -- the line that closes the menu
    page:box((w - U(44)) / 2, y + U(2), U(44), U(4), HANDLE, U(2))
    page:spot(w / 2 - U(90), y - gap / 2, U(180), U(30), { kind = "close" })
    local canvas = page:finish(y + U(14))
    function refs.hit(pos)
        local x0, y0 = pos.x - canvas.dimen.x, pos.y - canvas.dimen.y
        for _i, s in ipairs(page.spots) do
            if inside(s, x0, y0) then return s.hit end
        end
    end
    return canvas, refs
end

return CenterPage
