-- lumina/ui/search_field.lua — Lumina
-- The search of a full-screen picker (icon_picker.lua, list_picker.lua): an outlined field with a magnifier, and
-- Lumina's keyboard, which comes up when the field is tapped. A letter shows at once, by itself; what it finds, when the typing pauses.
--
--   local search = SearchField.new{
--       screen      = self,               -- the InputContainer it is on
--       placeholder = "Search icons",
--       on_change   = function() end,     -- another text (search.query, nil when empty): find again
--       build       = function() end,     -- draw the screen again (nothing is refreshed: the field does it)
--       results_end = function() return y end,   -- where what follows the text ends
--       results_top = function() return y end,   -- optional: where it starts, when it is over the field
--   }
--   search:listen()                 in the init of the screen, before LuminaWidgets.registerBarDrag
--   search:box(x, y, w, h)          the field, to be put at x, y of the screen
--   search:room()                   the height the keyboard takes from the foot of the screen, or 0
--   search:layer(W, H)              the keyboard, to be put over the screen (an OverlapGroup), or nil
--   search:tap(pos), swipe(ges)     true when it was for the field or the keyboard
--   search:back()                   the Back key: puts the keyboard down; false when it was down
--   search:reset()                  no text and no keyboard (nothing is drawn)
--   search:free()                   when the screen closes

local Blitbuffer      = require("ffi/blitbuffer")
local Device          = require("device")
local FrameContainer  = require("ui/widget/container/framecontainer")
local Geom            = require("ui/geometry")
local GestureRange    = require("ui/gesturerange")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan  = require("ui/widget/horizontalspan")
local LeftContainer   = require("ui/widget/container/leftcontainer")
local LineWidget      = require("ui/widget/linewidget")
local TextWidget      = require("ui/widget/textwidget")
local UIManager       = require("ui/uimanager")
local VerticalGroup   = require("ui/widget/verticalgroup")
local VerticalSpan    = require("ui/widget/verticalspan")
local Keyboard        = require("lumina.ui.keyboard")
local LuminaWidgets   = require("lumina.ui.widgets")

local Screen = Device.screen
local C_OUTLINE     = Blitbuffer.Color8(0x99)
local C_PLACEHOLDER = Blitbuffer.Color8(0x77)

local function U(n) return Screen:scaleBySize(n) end

local SearchField = {}
SearchField.__index = SearchField

local function inside(r, pos)
    return r and pos.x >= r.x and pos.x < r.x + r.w and pos.y >= r.y and pos.y < r.y + r.h
end

-- Text with its first letters cut until it fits, so what is being typed always shows.
local function tail(text, face, max_w)
    local function width(s)
        local t = TextWidget:new{ text = s, face = face }
        local w = t:getSize().w
        t:free()
        return w
    end
    while text ~= "" and width(text) > max_w do
        local rest = text:gsub("^[%z\1-\127\194-\244][\128-\191]*", "", 1)
        if rest == text then break end
        text = rest
    end
    return text
end

function SearchField.new(o)
    local self = setmetatable(o, SearchField)
    self.query, self.pos, self.open = nil, nil, false     -- pos: the caret, a byte offset (nil: the end)
    self.kb = Keyboard.new{
        on_insert = function(text) self:insert(text) end,
        on_delete = function() self:delete() end,
        on_clear = function()
            local text, pos = self:text(), self:caret()
            self:set(text:sub(pos + 1), 0)
        end,
        on_hide = function() self:setOpen(false) end,
        is_empty = function() return self.query == nil end,
        on_move = function(delta) self.pos = Keyboard.moveCaret(self:text(), self:caret(), delta) end,
        on_late = function(...) if not self.freed then self:typed(...) end end,
    }
    return self
end

function SearchField:refresh(mode, region) UIManager:setDirty(self.screen, function() return mode, region end) end

function SearchField:keyboardRegion()
    return Geom:new{ x = 0, y = self.kb_y, w = Screen:getWidth(), h = Screen:getHeight() - self.kb_y }
end

function SearchField:fieldRegion()
    local r, n = self.rect, U(2)
    return Geom:new{ x = r.x - n, y = r.y - n, w = r.w + 2 * n, h = r.h + 2 * n }
end

-- ── The text ──
function SearchField:text() return self.query or "" end

function SearchField:caret() return math.max(0, math.min(self.pos or math.huge, #self:text())) end

function SearchField:set(text, pos)
    self.query, self.pos = text ~= "" and text or nil, pos
end

function SearchField:insert(c)
    local text, pos = self:text(), self:caret()
    self:set(text:sub(1, pos) .. c .. text:sub(pos + 1), pos + #c)
end

function SearchField:delete()
    local text, pos = self:text(), self:caret()
    if pos == 0 then return end
    local from = pos
    while from > 1 and text:byte(from) >= 0x80 and text:byte(from) < 0xC0 do from = from - 1 end
    self:set(text:sub(1, from - 1) .. text:sub(pos + 1), from - 1)
end

-- Looks for what was typed, if that was still waiting for a pause (see typed). True when it was.
function SearchField:settle()
    if not self.waiting then return false end
    UIManager:unschedule(self.waiting)
    self.waiting = nil
    self.on_change()
    return true
end

function SearchField:stopWaiting()
    if self.waiting then UIManager:unschedule(self.waiting) end
    self.waiting = nil
end

function SearchField:reset()
    self:stopWaiting()
    self.query, self.pos, self.open = nil, nil, false
end

function SearchField:setOpen(open)
    self:settle()
    self.open, self.pos = open, nil
    self.kb:reset(false)
    self.build()
    UIManager:setDirty(self.screen, "ui")
end

-- After a key: the letter is drawn at once, only inside the field; what is found is looked for and drawn a moment after the
-- last letter. And the keyboard, when the keys look different.
function SearchField:typed(text_changed, kb_changed)
    if not self.open or not (text_changed or kb_changed) then return end
    if kb_changed then
        self.build()
        self:refresh("ui", self:keyboardRegion())
    end
    if not text_changed then return end
    local r, edge = self.rect, U(4)
    self.slot[1] = self:draw(r.w, r.h)
    Keyboard.drawField(self.screen, self.slot, r, Geom:new{ x = r.x + U(18), y = r.y + edge, w = r.w - 2 * U(18), h = r.h - 2 * edge })
    self:stopWaiting()
    self.waiting = function()
        if self.freed or not self:settle() then return end
        self.build()
        local top = math.max(0, self.results_top and self.results_top() or self.rect.y - U(2))
        self:refresh("ui", Geom:new{ x = 0, y = top, w = Screen:getWidth(), h = self.results_end() - top })
    end
    UIManager:scheduleIn(Keyboard.PAUSE, self.waiting)
end

-- ── Drawing ──
function SearchField:box(x, y, w, h)
    self.rect = Geom:new{ x = x, y = y, w = w, h = h }
    self.slot = LuminaWidgets.fixed(w, h, self:draw(w, h))
    return self.slot
end

function SearchField:draw(w, h)
    local pad, line, icon = U(18), U(2), U(20)
    local inner_w, inner_h = w - 2 * pad - 2 * line, h - 2 * line
    local face = LuminaWidgets.face(17)
    local clear_w = self.query and icon + U(10) or 0
    local room = inner_w - icon - U(10) - clear_w - U(9)
    local row = HorizontalGroup:new{
        align = "center",
        LuminaWidgets.customIcon("search", icon, "appbar.search"), HorizontalSpan:new{ width = U(10) },
    }
    local used = icon + U(10)
    local function add(widget)
        row[#row + 1] = widget
        used = used + widget:getSize().w
    end
    local function caret()
        if not self.open then return end
        local sample = TextWidget:new{ text = "Ag", face = face }
        add(HorizontalSpan:new{ width = U(3) })
        add(LineWidget:new{ dimen = Geom:new{ w = U(2), h = sample:getSize().h }, background = Blitbuffer.COLOR_BLACK })
        sample:free()
    end
    if not self.query then
        caret()
        add(TextWidget:new{ text = self.placeholder, face = face, fgcolor = C_PLACEHOLDER, max_width = room })
    else
        local at = self.open and self:caret() or #self.query
        local before, after = self.query:sub(1, at), self.query:sub(at + 1)
        local start = used
        if before ~= "" then add(TextWidget:new{ text = tail(before, face, room), face = face }) end
        local left = room - (used - start)
        caret()
        if after ~= "" and left > U(8) then add(TextWidget:new{ text = after, face = face, max_width = left }) end
        row[#row + 1] = HorizontalSpan:new{ width = math.max(0, inner_w - used - icon) }
        row[#row + 1] = LuminaWidgets.icon("close", icon)
    end
    local x, y = self.rect.x, self.rect.y
    self.clear_rect = self.query and Geom:new{ x = x + w - pad - icon - U(14), y = y, w = pad + icon + U(14), h = h } or nil
    return FrameContainer:new{
        bordersize = line, color = C_OUTLINE, radius = math.floor(h / 2), background = Blitbuffer.COLOR_WHITE,
        padding = 0, padding_left = pad, padding_right = pad,
        LuminaWidgets.fixed(inner_w, inner_h, LeftContainer:new{ dimen = Geom:new{ w = inner_w, h = inner_h }, row }),
    }
end

function SearchField:room() return self.open and self.kb:height() + U(6) or 0 end

function SearchField:layer(W, H)
    if not self.open then
        self.kb_y = nil
        self.kb:free()
        return nil
    end
    self.kb_y = H - self.kb:height()
    return VerticalGroup:new{ align = "left", VerticalSpan:new{ width = self.kb_y }, self.kb:build(W) }
end

-- ── Touch ──
function SearchField:onKeys(pos) return self.open and self.kb_y ~= nil and pos.y >= self.kb_y end

function SearchField:tap(pos)
    if self:onKeys(pos) then
        local handled, text_changed, kb_changed = self.kb:tap(pos, self.kb_y)
        if handled then self:typed(text_changed, kb_changed) end
        return true
    end
    if inside(self.clear_rect, pos) then
        self:set("", nil)
        self:stopWaiting()
        self.on_change()
        self.build()
        UIManager:setDirty(self.screen, "ui")
        return true
    end
    if inside(self.rect, pos) then
        if not self.open then self:setOpen(true) end
        return true
    end
    return false
end

-- (a quick tap may come as a short swipe: see Keyboard:swipe)
function SearchField:swipe(ges)
    if self.kb:recentDrag() then return true end
    if not self:onKeys(ges.pos) then return false end
    local handled, text_changed, kb_changed = self.kb:swipe(ges, self.kb_y)
    if handled then self:typed(text_changed, kb_changed) end
    return handled
end

-- Holding the delete key, and sliding over the space bar.
function SearchField:listen()
    if not Device:isTouchDevice() then return end
    local screen = self.screen
    for _i, ges in ipairs({ "hold", "pan", "hold_pan", "pan_release", "hold_release" }) do
        screen.ges_events["Search_" .. ges] = { GestureRange:new{ ges = ges, range = screen.dimen } }
    end
    function screen.onSearch_hold(_screen, _args, ges)
        if not self:onKeys(ges.pos) then return false end
        local _handled, text_changed, kb_changed = self.kb:hold(ges.pos, self.kb_y)
        self:typed(text_changed, kb_changed)
        return true
    end
    function screen.onSearch_pan(_screen, _args, ges)
        if not (self.open and self.kb_y) then return false end
        local handled, moved = self.kb:pan(ges, self.kb_y)
        if moved then
            self.build()
            self:refresh(Keyboard.REFRESH, self:fieldRegion())
        end
        return handled
    end
    screen.onSearch_hold_pan = screen.onSearch_pan
    function screen.onSearch_pan_release()
        local was = self.kb:panEnd()
        if was and self.open then self:refresh("ui", self:fieldRegion()) end
        return was
    end
    screen.onSearch_hold_release = screen.onSearch_pan_release
end

function SearchField:back()
    if not self.open then return false end
    self:setOpen(false)
    return true
end

function SearchField:free()
    self.freed = true
    self:stopWaiting()
    self.kb:free()
end

return SearchField
