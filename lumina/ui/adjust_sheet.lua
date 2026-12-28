-- lumina/ui/adjust_sheet.lua — Lumina
-- The sheet of the adjust button (Home, Library, a new collection): short, at the foot of the screen. What it has inside is
-- given by view_sheet.lua.
--
-- It has pages: the first one tells what is chosen now, and a line with an arrow opens the page where that is changed, in
-- the same place. Nothing around it is darkened, so opening it refreshes only its own area: on e-ink the darkening was a
-- refresh of the whole screen, twice, before the sheet could be used.
--
--   AdjustSheet.show{ pages = { main = function() return rows end, sort = ... } }
--
-- A page is worked out again after each tap, so it always tells how things are. Its rows, from the top:
--
--   { title = "Library" }                   the name of the first page, with the button that closes the sheet
--   { title = "Sort", back = true, link = "Clear", id = , run = }     and of the others: back, and an underlined button or none
--   { choices = { { id, label, icon } }, selected = id, pick = function(id) end, small = true }     one of a few, side by side;
--                                           more than three are in two lines
--   { label = "Status", chips = { { id, label, icon } }, selected = id, pick = function(id or nil) end }  one or none, under a name
--   { id = , name = , icon = , value = , to = "sort" }      a line that opens a page
--   { id = , name = , checked = bool, run = , back = true } a line to choose; back: and the first page shows again
--   { id = , name = , icon = , on = bool, run = }           a line with a switch
--   { id = , name = , icon = , run = , link = "Undo" }      a line that does something (link: only its button does it);
--                                                           without run it only tells something
--
-- For the tests, sheet.zones is what can be tapped now: { id, x, y, w, h, selected, run }, in the sheet.

local Blitbuffer     = require("ffi/blitbuffer")
local Device         = require("device")
local Geom           = require("ui/geometry")
local GestureRange   = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local TextWidget     = require("ui/widget/textwidget")
local UIManager      = require("ui/uimanager")
local Canvas         = require("lumina.ui.canvas")
local LuminaWidgets  = require("lumina.ui.widgets")
local OptionSheet    = require("lumina.ui.option_sheet")
local Refresh        = require("lumina.ui.refresh")

local Screen = Device.screen
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
local function U(n) return Screen:scaleBySize(n) end

local BLACK, WHITE = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE
local IDLE, LINE, SOFT = 0xE4, 0xDD, Blitbuffer.Color8(0x55)

local MARGIN = 24
-- dp: the usual sizes, and the least they get when a page would be taller than the screen (many orders, held sideways)
local USUAL = { title = 46, line = 48, choice = 42, small = 36, chip = 36, gap = 10 }
local LEAST = { title = 38, line = 34, choice = 34, small = 32, chip = 32, gap = 6 }

local Sheet = InputContainer:extend{ name = "lumina_adjust_sheet", pages = nil, at = "main" }

function Sheet:init()
    self.dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    self.ges_events = {
        TapSheet   = { GestureRange:new{ ges = "tap",   range = self.dimen } },
        SwipeSheet = { GestureRange:new{ ges = "swipe", range = self.dimen } },
    }
    self.key_events = self.key_events or {}
    if Device:hasKeys() then self.key_events.AnyKeyPressed = { { Device.input.group.Any } } end
    self:build()
end

local function text(str, size, o)
    o = o or {}
    return TextWidget:new{
        text = str, face = o.title and LuminaWidgets.titleFace(size) or LuminaWidgets.face(size), bold = o.bold,
        fgcolor = o.white and WHITE or o.soft and SOFT or nil, max_width = o.max and max(1, floor(o.max)) or nil,
    }
end

local function icon(name, size, white)
    local w = OptionSheet.iconWidget(name, size, BLACK)
    return white and LuminaWidgets.inverted(w) or w
end

-- ── The rows ──
-- Each one draws itself at `y` of the page and gives its height. p: { page, w, m (margin), size }.
local draw = {}

local function middle(p, widget, x, y, h) return p.page:put(widget, x, y + (h - widget:getSize().h) / 2) end

-- An underlined button that ends at `right`. Returns where it starts.
local function link(self, p, str, right, y, h, id, run)
    local t = text(str, 14)
    local s = t:getSize()
    local x = right - s.w
    middle(p, t, x, y, h)
    p.page:box(x, y + (h + s.h) / 2, s.w, max(1, U(1)), 0)
    self:zone(id, x - U(14), y, s.w + U(14) + p.w - right, h, run)
    return x
end

function draw.title(self, p, r, y)
    local h = p.size.title
    local right = p.w - p.m
    local x = p.m
    if r.back then
        middle(p, icon("chevron-left", U(22)), x - U(6), y, h)
        x = x + U(22)
        if r.link then right = link(self, p, r.link, right, y, h, r.id, r.run) - U(14) end
        self:zone("back", 0, y, min(right, floor(p.w * 0.6)), h, function() self.at = "main" end)
    else
        middle(p, icon("x", U(20)), right - U(20), y, h)
        self:zone("close", right - U(38), y, U(38) + p.m, h, function() return self:dismiss() end)
        right = right - U(38)
    end
    middle(p, text(r.title, 18, { title = true, bold = true, max = right - x }), x, y, h)
    return h + U(4)
end

local function choicesLine(self, p, r, y, h, choices)
    local inner, n = p.w - 2 * p.m, #choices
    p.page:box(p.m, y, inner, h, IDLE, floor(h / 2))
    for i, o in ipairs(choices) do
        local x, on = p.m + floor((i - 1) * inner / n), r.selected == o.id
        local w = p.m + floor(i * inner / n) - x
        if on then p.page:box(x, y, w, h, 0, floor(h / 2)) end
        local side = o.icon and U(18) + U(9) or 0
        local t = text(o.label, r.small and 13 or 14, { white = on, bold = on, max = w - side - U(16) })
        local from = x + floor((w - side - t:getSize().w) / 2)
        if o.icon then middle(p, icon(o.icon, U(18), on), from, y, h) end
        middle(p, t, from + side, y, h)
        self:zone(o.id, x, y, w, h, function() if not on then r.pick(o.id) end end, on)
    end
end

function draw.choices(self, p, r, y)
    local h, n = r.small and p.size.small or p.size.choice, #r.choices
    local each, tall = n > 3 and ceil(n / 2) or n, 0
    for from = 1, n, each do
        local some = {}
        for i = from, min(n, from + each - 1) do some[#some + 1] = r.choices[i] end
        choicesLine(self, p, r, y + tall, h, some)
        tall = tall + h + (from + each <= n and floor(p.size.gap / 2) or p.size.gap)
    end
    return tall
end

function draw.chips(self, p, r, y)
    local h, x, from = p.size.chip, p.m, y
    if r.label then
        local _w, th = p.page:put(text(r.label, 13, { bold = true, soft = true, max = p.w - 2 * p.m }), x, y)
        y = y + th + U(6)
    end
    for _i, o in ipairs(r.chips) do
        local on = r.selected == o.id
        local side = o.icon and U(16) + U(6) or 0
        local t = text(o.label, 14, { white = on, bold = on, max = p.w - 2 * p.m - U(28) - side })
        local w = t:getSize().w + U(28) + side
        if x > p.m and x + w > p.w - p.m then x, y = p.m, y + h + U(8) end
        p.page:box(x, y, w, h, on and 0 or IDLE, floor(h / 2))
        if o.icon then middle(p, icon(o.icon, U(16), on), x + U(13), y, h) end
        middle(p, t, x + U(14) + side, y, h)
        self:zone(o.id, x, y, w, h, function() r.pick(not on and o.id or nil) end, on)
        x = x + w + U(8)
    end
    return y + h + p.size.gap + U(2) - from
end

function draw.name(self, p, r, y, next_is_line)
    local h = p.size.line
    local x, right = p.m, p.w - p.m
    if r.icon then
        local i = icon(r.icon, U(20))
        middle(p, r.quiet and LuminaWidgets.faded(i) or i, x, y, h)
        x = x + U(34)
    end
    if next_is_line then p.page:box(x, y + h - max(1, U(1)), right - x, max(1, U(1)), LINE) end
    local run = r.run
    if r.to then
        middle(p, icon("chevron-right", U(17)), right - U(17), y, h)
        right = right - U(24)
        run = function() self.at = r.to end
    elseif r.on ~= nil then
        local switch, w = LuminaWidgets.switch(r.on)
        middle(p, switch, right - w, y, h)
        right = right - w - U(14)
    elseif r.checked then
        middle(p, icon("check", U(20)), right - U(20), y, h)
        right = right - U(30)
    elseif r.link then
        right = link(self, p, r.link, right, y, h, r.id, run) - U(14)
        run = nil
    end
    local name = text(r.name, 15, { bold = r.checked, soft = r.quiet, max = right - x })
    middle(p, name, x, y, h)
    if r.value then
        local room = right - x - name:getSize().w - U(16)
        if room >= U(40) then
            local value = text(r.value, 14, { soft = true, max = room })
            middle(p, value, right - value:getSize().w, y, h)
        end
    end
    if run then
        self:zone(r.id, 0, y, p.w, h, function()
            local done = run()
            if r.back then self.at = "main" end
            return done
        end, r.checked or r.on or nil)
    end
    return h
end

function Sheet:zone(id, x, y, w, h, run, selected)
    self.zones[#self.zones + 1] = { id = id, x = floor(x), y = floor(y), w = floor(w), h = floor(h), run = run, selected = selected }
end

function Sheet:build(tight)
    if self.page then self.page:free() end
    self.zones = {}
    local size = {}
    for name, n in pairs(tight and LEAST or USUAL) do size[name] = U(n) end
    local p = { page = Canvas.of(self.dimen.w, self.dimen.h), w = self.dimen.w, m = U(MARGIN), size = size }
    local rows, y = self.pages[self.at](), U(8)
    for i, r in ipairs(rows) do
        local kind = r.title and "title" or r.choices and "choices" or r.chips and "chips" or "name"
        y = y + draw[kind](self, p, r, y, rows[i + 1] and rows[i + 1].name ~= nil)
    end
    self.page, self.height = p.page, y + U(12)
    if not tight and self.height > self.dimen.h - U(24) then return self:build(true) end
    self.height = min(self.height, self.dimen.h)
    self.top = self.dimen.h - self.height
end

function Sheet:region() return Geom:new{ x = 0, y = self.top, w = self.dimen.w, h = self.height } end

function Sheet:paintTo(bb, x, y)
    bb:paintRect(x, y + self.top, self.dimen.w, self.height, WHITE)
    bb:paintRect(x, y + self.top, self.dimen.w, U(2), BLACK)
    self.page:paintTo(bb, x, y + self.top)
end

-- ── What it answers to ──
function Sheet:dismiss()
    UIManager:close(self)
    return true
end

function Sheet:onTapSheet(_ev, ges)
    local x, y = ges.pos.x, ges.pos.y - self.top
    if y < 0 then return self:dismiss() end
    for _i, z in ipairs(self.zones) do
        if x >= z.x and x < z.x + z.w and y >= z.y and y < z.y + z.h then
            if z.run() then return true end
            local before = self:region()
            self:build()
            local now = self:region()
            local lower = now.h < before.h      -- (what was behind it shows again)
            UIManager:setDirty(lower and "all" or self, "ui", lower and before or now)
            return true
        end
    end
    return true
end

function Sheet:onSwipeSheet(_ev, ges)
    if ges.direction == "south" then return self:dismiss() end
    return true
end

function Sheet:onAnyKeyPressed() return self:dismiss() end

function Sheet:onShow()
    UIManager:setDirty(self, "ui", self:region())
    -- Once more when the panel is free, in case this first update is lost (see refresh.lua): only its own area.
    Refresh.settle(self, function() return self:region() end)
    return true
end

function Sheet:onCloseWidget()
    self.closed = true
    self.page:free()
    UIManager:setDirty(nil, "ui", self:region())
end

local AdjustSheet = {}

function AdjustSheet.show(o)
    local sheet = Sheet:new{ pages = o.pages }
    UIManager:show(sheet)
    return sheet
end

return AdjustSheet
