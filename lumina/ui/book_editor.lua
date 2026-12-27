-- lumina/ui/book_editor.lua — Lumina
-- Writing one thing about a book: its review, or a field of its data. It takes the whole screen: Cancel, the name of what
-- is written and Save; the text; under it what can be picked from (what the library has already) and, over the keyboard
-- (keyboard.lua), "Search online". What is here are methods of the window of the book (book_details.lua): self is the window.
--
--   openEditor{ heading, value, placeholder, max, multiline, save, ... } opens it
--     save(text, number)   returns true when it saved (the editor then closes)
--     restore()            the same, for "Restore original"
--     chips                a list: every one a pill and, under them, the one being typed (the genres)
--     number = { value, max, label, placeholder }     a second, small box at the right (the volume of a series)
--     suggest(text, st)    -> { { name, text, count } } to pick from; suggest_title; pick(st, name): what a tap on one does
--     online(st)           "Search online"
--     hint(st)             a line that explains; save_text, always: the word on the pill, and whether it is always on
--
-- A text longer than its box is read by pages, as the lists of the Library: a bar on the right shows the page; a swipe up or
-- down on the box, a tap over or under the knob, or the page keys, and the whole text of the box changes. The caret does not
-- move with it; typing, or moving the caret, brings the view back to it.
--
-- After a key only what it changed is refreshed: the box and the count in the fastest mode, the key, the list when it is
-- not the same.

local Geom          = require("ui/geometry")
local Device        = require("device")
local UIManager     = require("ui/uimanager")
local _             = require("lumina.i18n")
local BookKit       = require("lumina.ui.book_kit")
local EditorText    = require("lumina.ui.editor_text")
local Keyboard      = require("lumina.ui.keyboard")
local Kit           = require("lumina.ui.home_kit")
local LuminaWidgets = require("lumina.ui.widgets")
local Review        = require("lumina.data.review")
local Toast         = require("lumina.ui.toast")

local Screen = Device.screen
local U, floor, max, min = BookKit.U, math.floor, math.max, math.min
local BLACK, WHITE, PALE = BookKit.BLACK, BookKit.WHITE, BookKit.PALE
local trim, ulen, measure = EditorText.trim, EditorText.ulen, EditorText.measure

local REVIEW_MAX = 2000   -- characters
local SIZE = 18           -- of the text that is written

local Editor = {}

-- Seconds, with decimals when the socket library has them.
local function clock()
    local ok, socket = pcall(require, "socket")
    if ok and socket and socket.gettime then return socket.gettime() end
    return os.time()
end

function Editor:editorCanSave()
    local st = self.editor
    if st ~= nil and st.always then
        -- a search: it can be done with the text as it comes, once there is a text
        return trim(EditorText.text(st)) ~= ""
    end
    return st ~= nil and EditorText.signature(st) ~= st.original
end

-- ── The drawing ──

-- The bar: Cancel, the name, the pill that saves (grey until there is something to save).
local function drawBar(p, st, can)
    local y, h = U(p.wide and 14 or 22), U(46)
    st.shown_can = can
    local cancel = p:lead(BookKit.text(_("Cancel"), 17), p.x, y, h)
    st.cancel_rect = Geom:new{ x = 0, y = 0, w = p.x + cancel + U(20), h = y + h }
    local label = BookKit.text(st.save_text or _("Save"), 16, { bold = true, color = can and WHITE or PALE })
    local w = label:getSize().w + U(38)
    p:box(p.right - w, y + U(3), w, h - U(6), can and 0 or BookKit.PANEL, (h - U(6)) / 2)
    p:middle(label, p.right - w, y, w, h)
    st.save_rect = Geom:new{ x = p.right - w - U(10), y = 0, w = p.W - p.right + w + U(10), h = y + h }
    local side = max(w, cancel) + U(12)
    p:middle(Kit.titleLine(st.heading or "", { 21, 19, 17, 16 }, p.w - 2 * side), p.x, y, p.w, h)
    return y + h + U(p.wide and 6 or 14)
end

local function drawCaret(p, x, y, h) p.canvas:box(x, y, U(2), h, 0) end

-- The box a text is written in: with a second one beside it, the one the keyboard writes in has a black line round it.
local function drawBox(p, r, outlined)
    if outlined then
        p:box(r.x, r.y, r.w, r.h, 0, U(16))
        p:box(r.x + U(2), r.y + U(2), r.w - 2 * U(2), r.h - 2 * U(2), BookKit.PANEL, U(14))
    else
        p:box(r.x, r.y, r.w, r.h)
    end
end

-- How wide the pill of a genre is.
local function pillWidth(st, text, most)
    st.pills = st.pills or {}
    if not st.pills[text] then
        local t = BookKit.text(text, 15, { bold = true })
        st.pills[text] = t:getSize().w
        t:free()
    end
    return min(most, st.pills[text] + U(46))
end

-- The genres: a black pill for each one (a tap takes it off) and, on a line of its own, the one being typed.
local function drawPills(p, st, r, pad, face, line_h, text_h)
    local w, gap, row_h = r.w - 2 * pad, U(8), U(34) + U(8)
    local x, row, rows = 0, 1, { {} }
    for i, text in ipairs(st.chips) do
        local cw = pillWidth(st, text, w)
        if x > 0 and x + cw > w then row, x, rows[row + 1] = row + 1, 0, {} end
        table.insert(rows[row], { i = i, text = text, x = x, w = cw })
        x = x + cw + gap
    end
    local fit = max(1, floor((r.h - 2 * pad - line_h - U(4)) / row_h))
    local y = r.y + pad
    st.chip_rects = {}
    for n = max(1, #rows - fit + 1), #rows do      -- (the last ones, when they do not fit)
        for _i, c in ipairs(rows[n]) do
            local cx = r.x + pad + c.x
            p:box(cx, y, c.w, U(34), 0, U(17))
            p:lead(BookKit.text(c.text, 15, { bold = true, color = WHITE, max_w = c.w - U(44) }), cx + U(12), y, U(34))
            p:tail(BookKit.icon("x", 13, true), cx + c.w - U(11), y, U(34))
            st.chip_rects[#st.chip_rects + 1] = { index = c.i, rect = Geom:new{ x = floor(cx), y = floor(y), w = floor(c.w), h = row_h } }
        end
        if #rows[n] > 0 then y = y + row_h end
    end
    y = y + U(4)
    local tx = r.x + pad + U(2)
    if st.value == "" then
        if st.kb_open then drawCaret(p, tx, y, text_h) end
        p:put(BookKit.text(st.placeholder or "", SIZE - 1, { secondary = true, color = PALE, max_w = w - U(12) }), tx + U(8), y)
        return
    end
    local shown = st.value      -- (a word too long for the line shows its end)
    while shown ~= "" and measure(st.cache, face, shown) > w - U(10) do
        local after = shown:find("[%z\1-\127\194-\244]", 2)
        shown = after and shown:sub(after) or ""
    end
    local tw = p:put(BookKit.text(shown, SIZE), tx, y)
    if st.kb_open then drawCaret(p, tx + tw + U(2), y, text_h) end
end

-- The text, from the line where the caret (or the page it was turned to) is seen.
local function drawText(p, st, r, pad, face, line_h, text_h, caret_on, lines, starts)
    local x, y = r.x + pad, r.y + pad
    if st.value == "" then
        if caret_on then drawCaret(p, x, y, text_h) end
        p:put(BookKit.text(st.placeholder or "", SIZE, { secondary = true, color = PALE, max_w = r.w - 2 * pad - U(8) }), x + U(6), y)
        return
    end
    local room = r.h - 2 * pad
    local shown = max(1, floor((room + U(4)) / line_h))
    local at = #lines      -- the line the caret is on
    for i = 1, #lines do
        if starts[i] <= st.pos then at = i else break end
    end
    local last_first = max(1, #lines - shown + 1)
    local f, first = st.first or 1, nil
    if st.free_scroll then      -- scrolled by hand: the caret is not followed
        f = max(1, min(f, last_first))
        first = f
    else                        -- only as far as the caret needs
        if at < f then f = at elseif at > f + shown - 1 then f = at - shown + 1 end
        f = max(1, min(f, last_first))
        first = st.kb_open and f or 1
    end
    st.first = f
    local last, pages = min(#lines, first + shown - 1), max(1, math.ceil(#lines / shown))
    local page = first >= last_first and pages or min(pages, math.ceil(first / shown))
    st.scroll = { total = #lines, vis = shown, first = first, max_first = last_first, pages = pages, page = page }
    for i = first, last do
        local ly = y + (i - first) * line_h
        if lines[i] ~= "" then p:put(BookKit.text(lines[i], SIZE, { max_w = r.w - 2 * pad + U(4) }), x, ly) end
        if caret_on and i == at then
            drawCaret(p, x + measure(st.cache, face, lines[i]:sub(1, min(#lines[i], st.pos - starts[i]))), ly, text_h)
        end
    end
    st.layout = { first = first, last = last, lines = lines, starts = starts, line_h = line_h, text_x = x, text_y = y, face = face }
    if #lines <= shown then return end
    local bar_h, bar_x = room, r.x + r.w - U(9)
    local knob = min(bar_h, max(U(28), floor(bar_h / pages)))
    local knob_y = pages > 1 and floor((page - 1) / (pages - 1) * (bar_h - knob) + 0.5) or 0
    p:box(bar_x, y, U(4), bar_h, BookKit.LINE, U(2))
    p:box(bar_x, y + knob_y, U(4), knob, 0x55, U(2))
    local strip = U(26)
    st.bar_rect = Geom:new{ x = r.x + r.w - strip, y = r.y, w = strip, h = r.h }
    st.bar_thumb = { y = y + knob_y, h = knob }
    st.bar_top, st.bar_h = y, bar_h
end

function Editor:buildEditor()
    local st, p = self.editor, BookKit.page()
    local y = drawBar(p, st, self:editorCanSave())
    local face, pad = LuminaWidgets.face(SIZE), U(15)
    local probe = BookKit.text("Ag", SIZE)
    local text_h = probe:getSize().h
    probe:free()
    local line_h = text_h + U(4)

    local kb_h = st.kb_open and self.kb:height() or 0
    st.kb_y = st.kb_open and (p.H - kb_h) or nil
    local bottom = p.H - kb_h - U(12)
    st.pos = max(0, min(st.pos or #st.value, #st.value))
    st.layout, st.chip_rects, st.scroll, st.bar_rect = nil, {}, nil, nil
    local online_h = st.online and U(42) + U(12) or 0

    -- how big the box is: a text of several lines with nothing to pick from takes all the room; the rest are as tall as
    -- what is written, up to a few lines
    if st.num then
        p:put(BookKit.quiet(st.main_label or "", 13), p.x + U(4), y)
        p:put(BookKit.quiet(st.num.label or "", 13), p.right - U(116), y)
        y = y + U(20)
    end
    local w = st.num and p.w - U(130) or p.w
    local lines, starts = EditorText.wrap(st.value, face, w - 2 * pad - U(5), st.cache)
    local most = bottom - y - U(26) - online_h
    local h
    if st.chips then
        local rows, x = #st.chips > 0 and 1 or 0, 0
        for _i, text in ipairs(st.chips) do
            local cw = pillWidth(st, text, w - 2 * pad)
            if x > 0 and x + cw > w - 2 * pad then rows, x = rows + 1, 0 end
            x = x + cw + U(8)
        end
        h = min(most, 2 * pad + min(rows, 3) * U(42) + U(4) + text_h)
    elseif st.multiline and not st.suggest then
        h = st.online and min(most, max(U(150), most)) or most
    else
        h = min(most, 2 * pad + max(st.multiline and 2 or 1, min(5, #lines)) * line_h - U(4))
    end
    h = floor(max(h, 2 * pad + text_h))
    local r = Geom:new{ x = floor(p.x), y = floor(y), w = floor(w), h = h }
    st.moved = st.field_rect ~= nil and st.field_rect.h ~= h      -- (what is under it is somewhere else now)
    st.field_rect = r
    drawBox(p, r, st.num and st.focus ~= "number")
    if st.chips then
        drawPills(p, st, r, pad, face, line_h, text_h)
    else
        drawText(p, st, r, pad, face, line_h, text_h, st.kb_open and st.focus ~= "number", lines, starts)
    end

    st.num_rect = nil
    if st.num then
        local box, on = Geom:new{ x = floor(p.right - U(120)), y = r.y, w = U(120), h = 2 * pad + text_h }, st.focus == "number"
        st.num_rect = box
        drawBox(p, box, on)
        local empty = st.num.value == ""
        local tw = p:put(empty and BookKit.text(st.num.placeholder or "", 16, { secondary = true, color = PALE, max_w = box.w - 2 * pad - U(8) })
            or BookKit.text(st.num.value, SIZE, { max_w = box.w - 2 * pad }), box.x + pad + (empty and U(6) or 0), box.y + pad)
        if on and st.kb_open then drawCaret(p, box.x + pad + (empty and 0 or tw + U(2)), box.y + pad, text_h) end
    end

    -- under it: what brings the original back, and how much of what fits is written
    y = r.y + r.h + U(4)
    local under = U(22)
    st.counter_rect = Geom:new{ x = floor(p.x), y = floor(y), w = floor(p.w), h = under }
    p:tail(BookKit.quiet(ulen(st.chips and EditorText.text(st) or st.value) .. " / " .. st.max, 13), p.right - U(4), y, under)
    st.restore_rect = nil
    if st.restore then
        local tw = p:lead(BookKit.text(_("Restore original"), 14, { bold = true }), p.x + U(4), y, under)
        st.restore_rect = Geom:new{ x = 0, y = floor(y), w = p.x + tw + U(24), h = under + U(8) }
    end
    y = y + under + U(6)
    local hint = st.hint
    if type(hint) == "function" then hint = hint(st) end
    if hint then
        p:put(BookKit.quiet(hint, 14, p.w), p.x + U(4), y)
        y = y + U(28)
    end

    -- over the keyboard, "Search online"; between them, what can be picked
    st.online_rect = nil
    if st.online then
        local oy = bottom - U(42)
        p:button{ name = "online", x = p.x, y = oy, w = p.w, h = U(42), icon = "globe", text = _("Search online") }
        st.online_rect = Geom:new{ x = floor(p.x), y = floor(oy), w = floor(p.w), h = U(42) }
        bottom = oy - U(10)
    end
    st.sug, st.sug_rects, st.sug_region = {}, {}, nil
    local list = st.suggest and st.suggest(st.value, st) or {}
    local key = {}
    y = y + U(4)
    local rows = floor((bottom - y - U(26) + U(8)) / U(44))
    if #list > 0 and rows >= 1 then
        p:heading(st.suggest_title or "", y, (st.chips or st.pick) and _("tap to add") or _("tap to use"))
        local shown = {}
        for i = 1, min(#list, 40) do shown[i] = { list[i].text or list[i].label or list[i].name, list[i].count } end
        local first = #p.spots
        local _y, n = p:chips(shown, p.x, y + U(28), p.w, { h = 36, size = 15, lines = rows, name = "pick", pick = function() end })
        for i = 1, n do
            st.sug[i], st.sug_rects[i] = list[i].name, p.spots[first + i].rect
            key[i] = list[i].name
        end
    end
    -- (kept also when the list is empty: what was there has to go)
    st.sug_region = Geom:new{ x = floor(p.x), y = floor(y), w = floor(p.w), h = max(0, floor(bottom - y)) }
    key = table.concat(key, "\n")
    st.sug_changed, st.sug_key = key ~= st.sug_key, key

    if st.kb_open then p:put(self.kb:build(p.W), 0, st.kb_y) elseif self.kb then self.kb:free() end
    p.spots, p.zones = {}, {}
    return p:done(), p
end

-- What is refreshed when the keyboard goes up or down, or the editor closes.
function Editor:editorRegion() return self.dimen end

function Editor:openEditor(opts)
    local value = opts.value or ""
    local st = {
        heading = opts.heading, placeholder = opts.placeholder,
        value = value, pos = #value,   -- the caret: a byte offset in the text
        max = opts.max or REVIEW_MAX, multiline = opts.multiline and true or false,
        save = opts.save, restore = opts.restore,
        save_text = opts.save_text,   -- the word of the Save pill ("Search")
        always = opts.always,         -- the pill is on whenever there is a text
        suggest = opts.suggest, suggest_title = opts.suggest_title,   -- a list of values to pick from
        online = opts.online,   -- function(st): the "Search online" row at the end of the list
        pick = opts.pick,   -- what tapping one does (by default it replaces the text)
        hint = opts.hint,   -- a line of explanation under the counter
        main_label = opts.main_label,   -- the name over the box, when there is a second one beside it
        back = self.view,   -- the screen it goes back to
        kb_open = true, cache = {},
    }
    if opts.chips then
        -- keywords: a list of pills and, apart, the word being typed
        st.chips = {}
        for _i, c in ipairs(opts.chips) do st.chips[#st.chips + 1] = c end
        st.value, st.pos = "", 0
        st.multiline = true   -- the keyboard gets its enter key: it makes the pill
    end
    if opts.number then
        -- a second, small box under the text (the series' number); the keyboard
        -- types in the one that was tapped last
        st.num = {
            value = tostring(opts.number.value or ""), max = opts.number.max or 10,
            label = opts.number.label, placeholder = opts.number.placeholder,
        }
        st.focus = "main"
    end
    st.original = EditorText.signature(st)
    self.editor = st
    self.kb = Keyboard.new{
        multiline = st.multiline,
        on_insert = function(c)
            st.free_scroll = nil   -- typing: the view goes back to the caret
            if st.num and st.focus == "number" then
                -- the number: digits and one point (a comma is a point)
                if c == "," then c = "." end
                local v = st.num.value
                local fits = c:match("^%d$") or (c == "." and v ~= "" and not v:find(".", 1, true))
                if not fits or #v >= st.num.max then return false end
                st.num.value = v .. c
                return
            end
            if st.chips then
                if c == "\n" or c == "," then
                    EditorText.commitChip(st)
                    return
                end
                st.pos = #st.value
            end
            if c == "\n" and not st.chips and not st.multiline then return end
            if ulen(st.value) >= st.max then return false end
            st.value = st.value:sub(1, st.pos) .. c .. st.value:sub(st.pos + 1)
            st.pos = st.pos + #c
        end,
        on_delete = function()
            st.free_scroll = nil
            if st.num and st.focus == "number" then
                st.num.value = st.num.value:sub(1, -2)
                return
            end
            if st.chips then
                st.pos = #st.value
                if st.value == "" then
                    table.remove(st.chips)   -- delete on an empty word takes the last pill off
                    return
                end
            end
            if st.pos > 0 then
                local i = EditorText.previous(st.value, st.pos)
                st.value = st.value:sub(1, i - 1) .. st.value:sub(st.pos + 1)
                st.pos = i - 1
            end
        end,
        on_clear = function()
            st.free_scroll = nil
            if st.num and st.focus == "number" then
                st.num.value = ""
                return
            end
            -- everything to the left of the caret goes; what is on its right stays
            -- (keywords always type at the end, so there it clears the whole word)
            if st.chips then st.pos = #st.value end
            local pos = math.max(0, math.min(st.pos or #st.value, #st.value))
            st.value, st.pos = st.value:sub(pos + 1), 0
        end,
        -- sliding over the space bar moves the caret (not in the number box,
        -- and not for keywords, where typing always goes to the end)
        on_move = function(delta)
            if (st.num and st.focus == "number") or st.chips then return end
            st.free_scroll = nil
            st.pos = Keyboard.moveCaret(st.value, st.pos, delta)
        end,
        on_hide = function() self:setEditorKeyboard(false) end,
        is_empty = function() return st.focus ~= "number" and st.value == "" end,
        -- a tapped key lets go: its darker look is drawn away, only that key refreshed
        on_redraw = function(rects)
            if self.view ~= "editor" or self.editor ~= st or not (st.kb_open and st.kb_y) then return end
            self[1] = self:build()
            for _i, r in ipairs(rects or {}) do
                UIManager:setDirty(self, function() return "ui", r end)
            end
        end,
        on_late = function(...) if self.editor == st then self:afterKey(...) end end,
    }
    self.kb:reset(st.value == "")
    self.view = "editor"
    self:refresh(self:editorRegion())
end

-- Back to the screen it came from. With `save`, the text goes to opts.save
-- first; when that does not return true (it said why) the editor stays open.
function Editor:closeEditor(save)
    local st = self.editor
    if not st then return end
    if save and st.save and st.save(EditorText.texts(st)) ~= true then return end
    local region = self:editorRegion()
    if self.kb then
        self.kb:free()
        self.kb = nil
    end
    self.editor = nil
    self.view = st.back or "edit"
    self:refresh(region)
    -- the same area once more when the panel is free, in case this update is
    -- lost (a lot of black changes back to white at once)
    require("lumina.ui.refresh").settle(self, function() return region end)
end

-- The review of the book: free text, several lines.
function Editor:openReview()
    self:openEditor{
        heading = _("Review"),
        placeholder = _("Write your review…"),
        value = (self.rv and self.rv.note) or "",
        max = REVIEW_MAX, multiline = true,
        save = function(text)
            if not Review.setNote(self.file, text) then
                Toast.error(_("The review could not be saved."))
                return false
            end
            self.rv.note = (text ~= "") and text or nil
            self.changed = true
            return true
        end,
    }
end

-- Keyboard up or down: the field grows or shrinks with it.
function Editor:setEditorKeyboard(open)
    local st = self.editor
    if not st or st.kb_open == open then return end
    st.kb_open = open
    if open then st.free_scroll = nil end
    self:resetEditorKeyboard()
    self:refresh(self:editorRegion())
end

-- The keyboard as it starts for the box being typed in: letters (with a capital
-- first when the text is empty), or numbers for the series' number.
function Editor:resetEditorKeyboard()
    local st = self.editor
    if not (st and self.kb) then return end
    if st.num and st.focus == "number" then
        self.kb:reset(false)
        self.kb.layer = "num"
    else
        self.kb:reset(st.value == "")
    end
end

-- With a number beside the text: the keyboard types in the other box (and
-- comes up if it was down).
function Editor:focusEditorField(which)
    local st = self.editor
    if not (st and st.num) then return end
    if st.focus == which and st.kb_open then return end
    st.focus = which
    st.kb_open = true
    self:resetEditorKeyboard()
    self:refresh(self:editorRegion())
end

-- After a key: only what it changed is refreshed. A letter changes the box and the count (and the pill that saves, when it
-- turns on or off, and the list to pick from when it is another one); a key changes its own pad, unless the keys look
-- different (shift, 123, accent), when the keyboard is drawn again.
function Editor:refreshEditorTyping(text_changed, kb_changed, rects, prev_can)
    local st = self.editor
    if not (st and st.kb_open and st.kb_y) then return self:refresh(self:editorRegion()) end
    local function grow(r, n) return Geom:new{ x = r.x - n, y = r.y - n, w = r.w + 2 * n, h = r.h + 2 * n } end
    local n = U(2)
    local fast, regions = {}, {}
    if text_changed then
        if st.moved then
            regions[1] = Geom:new{ x = 0, y = st.field_rect.y - n, w = Screen:getWidth(), h = st.kb_y - st.field_rect.y }
        else
            fast[#fast + 1] = grow(st.field_rect, n)
            fast[#fast + 1] = grow(st.counter_rect, n)
            if st.num_rect then fast[#fast + 1] = grow(st.num_rect, n) end
            if st.sug_changed then regions[#regions + 1] = grow(st.sug_region, n) end
        end
        if st.shown_can ~= prev_can then regions[#regions + 1] = st.save_rect end
    end
    if kb_changed then
        regions[#regions + 1] = Geom:new{ x = 0, y = st.kb_y, w = Screen:getWidth(), h = Screen:getHeight() - st.kb_y }
    else
        for _i, r in ipairs(rects or {}) do regions[#regions + 1] = r end
    end
    for _i, r in ipairs(regions) do UIManager:setDirty(self, function() return "ui", r end) end
    for _i, r in ipairs(fast) do UIManager:setDirty(self, function() return Keyboard.REFRESH, r end) end
end

function Editor:onEditorTap(pos)
    local st = self.editor
    if not st then return end
    -- asking the sources: a tap cancels (the one that started it does not)
    if self.online_busy then
        if clock() - (self.online_started or 0) >= 1 then self.online_cancel = true end
        return
    end
    if self.online_settle then return end
    if pos:intersectWith(st.cancel_rect) then return self:closeEditor(false) end
    if pos:intersectWith(st.save_rect) then
        if self:editorCanSave() then self:closeEditor(true) end
        return
    end
    if st.restore_rect and pos:intersectWith(st.restore_rect) then
        if st.restore() == true then self:closeEditor(false) end
        return
    end
    if st.online_rect and pos:intersectWith(st.online_rect) then return st.online(st) end
    for i, rect in ipairs(st.sug_rects or {}) do
        if pos:intersectWith(rect) then
            -- a picked value replaces the text (or, for keywords, becomes a
            -- pill); Save keeps it
            local prev_can = st.shown_can
            if st.pick then
                st.pick(st, st.sug[i])
            else
                st.value = st.sug[i]
                if st.chips then EditorText.commitChip(st) else st.pos = #st.value end
            end
            -- with a number to type next (the series), the keyboard moves on to it
            local kb_changed = false
            if st.num and st.focus == "main" then
                st.focus = "number"
                self:resetEditorKeyboard()
                kb_changed = true
            end
            self[1] = self:build()
            self:refreshEditorTyping(true, kb_changed, nil, prev_can)
            return
        end
    end
    if st.kb_open and st.kb_y and pos.y >= st.kb_y then
        local handled, text_changed, kb_changed, rects = self.kb:tap(pos, st.kb_y)
        if handled and self.editor == st and st.kb_open and (text_changed or kb_changed) then
            local prev_can = st.shown_can
            self[1] = self:build()
            self:refreshEditorTyping(text_changed, kb_changed, rects, prev_can)
        end
        return
    end
    if st.num_rect and pos:intersectWith(st.num_rect) then return self:focusEditorField("number") end
    if st.bar_rect and pos:intersectWith(st.bar_rect) then
        local th = st.bar_thumb
        return self:scrollEditorPage((th and pos.y < th.y) and -1 or 1)
    end
    if pos:intersectWith(st.field_rect) then
        if st.num and st.focus == "number" then return self:focusEditorField("main") end
        return self:onEditorFieldTap(pos)
    end
end

-- Where in the text a tap landed: the byte offset of the caret, between the
-- two letters nearest to the finger.
function Editor:caretFromTap(pos)
    local st = self.editor
    local L = st.layout
    if not (L and #L.lines > 0) then return #st.value end
    local idx = L.first + math.floor((pos.y - L.text_y) / L.line_h)
    idx = math.max(L.first, math.min(L.last, idx))
    local line, start = L.lines[idx], L.starts[idx]
    local n = #line
    local rel_x = pos.x - L.text_x
    local chosen = n
    local prev, i = 0, 1
    while i <= n do
        local j = i + 1
        while j <= n and line:byte(j) >= 0x80 and line:byte(j) < 0xC0 do j = j + 1 end
        local w = measure(st.cache, L.face, line:sub(1, j - 1))
        if w >= rel_x then
            chosen = (rel_x - prev < w - rel_x) and (i - 1) or (j - 1)
            break
        end
        prev = w
        i = j
    end
    -- the end of a full line is the start of the next one: stay before its spaces
    if L.starts[idx + 1] == start + n then
        chosen = math.min(chosen, #(line:gsub("%s+$", "")))
    end
    return start + chosen
end

-- A tap on the field: a pill goes off (keywords), or the caret goes where the
-- finger is (and the keyboard comes up if it was down).
function Editor:onEditorFieldTap(pos)
    local st = self.editor
    if st.chips then
        for _i, c in ipairs(st.chip_rects or {}) do
            if pos:intersectWith(c.rect) then
                local prev_can = st.shown_can
                table.remove(st.chips, c.index)
                self[1] = self:build()
                self:refreshEditorTyping(true, false, nil, prev_can)
                return
            end
        end
        if not st.kb_open then self:setEditorKeyboard(true) end
        return
    end
    st.pos = self:caretFromTap(pos)
    if st.kb_open then
        self[1] = self:build()
        local rect = st.field_rect
        UIManager:setDirty(self, function() return "ui", rect end)
    else
        self:setEditorKeyboard(true)
    end
end

-- After a key: the text and what follows from it are drawn again, or only the keys that changed.
function Editor:afterKey(text_changed, kb_changed, rects)
    local st = self.editor
    if not (st and st.kb_open and self.view == "editor") or not (text_changed or kb_changed) then return end
    local prev_can = st.shown_can
    self[1] = self:build()
    self:refreshEditorTyping(text_changed, kb_changed, rects, prev_can)
end

-- Holding a key: the accents of a letter, or on delete the whole text goes.
function Editor:onEditorHold(pos)
    local st = self.editor
    if not (st and st.kb_open and st.kb_y and pos.y >= st.kb_y) then return end
    local _handled, text_changed, kb_changed, rects = self.kb:hold(pos, st.kb_y)
    if self.editor == st then self:afterKey(text_changed, kb_changed, rects) end
end

-- Scrolls the text of the editor so that line `first` is the top one, without
-- touching the caret. True when the view moved.
function Editor:scrollEditorTo(first)
    local st = self.editor
    local sc = st and st.scroll
    if not (sc and sc.total > sc.vis) then return false end
    first = math.max(1, math.min(first, sc.max_first))
    -- compared with where the view is going: a redraw may still be pending
    local current = st.free_scroll and math.max(1, math.min(st.first or 1, sc.max_first)) or sc.first
    if first == current then return false end
    st.first, st.free_scroll = first, true
    return true
end

-- The field drawn again after it scrolled; `fast` while the finger is down.
function Editor:redrawEditorField(fast)
    local st = self.editor
    if not (st and st.field_rect) then return end
    self[1] = self:build()
    local rect = st.field_rect
    UIManager:setDirty(self, function() return fast and Keyboard.REFRESH or "ui", rect end)
end

-- Shows page `page` of the text in the field (the last page holds the last
-- lines, whole, so it may repeat some of the one before).
function Editor:goToEditorPage(page)
    local st = self.editor
    local sc = st and st.scroll
    if not (sc and sc.total > sc.vis) then return false end
    page = math.max(1, math.min(sc.pages, page))
    if page ~= sc.page and self:scrollEditorTo(math.min((page - 1) * sc.vis + 1, sc.max_first)) then
        self:redrawEditorField(false)
    end
    return true
end

-- A page of the text up or down (the page keys, a swipe on the field, a tap
-- on the bar): the whole text of the field changes.
function Editor:scrollEditorPage(dir)
    local st = self.editor
    local sc = st and st.scroll
    if not (sc and sc.total > sc.vis) then return false end
    return self:goToEditorPage(sc.page + dir)
end

-- The page bar that can be dragged now, for LuminaWidgets.registerBarDrag; nil when there is none.
function Editor:textBar()
    local st = self.view == "editor" and self.editor
    local sc = st and st.scroll
    if not (sc and sc.pages > 1 and st.bar_rect and st.bar_top) then return nil end
    return {
        rect = st.bar_rect, top = st.bar_top,
        opts = { w = st.bar_rect.w, h = st.bar_h, page = sc.page, pages = sc.pages, arrow = 0 },
        goTo = function(page) self:goToEditorPage(page) end,
    }
end

-- A swipe on the keyboard (in the text editor). The swipe that can close a
-- quick slide on the space bar is eaten; any other one that started on a key
-- is a tap (see Keyboard:swipe): typing fast, the touch driver sometimes reads
-- a tap as a short swipe, and the letter would be lost. A real swipe is not
-- handled here, so the zones under this one still get it.
function Editor:onEditorSwipe(ges)
    local es = self.editor
    if self.view == "editor" and es and es.scroll and es.field_rect and ges.pos
        and not self.online_busy and ges.pos:intersectWith(es.field_rect) then
        -- up shows the next page of the text, down the one before (as the lists)
        local dir = ges.direction
        if dir == "north" then return self:scrollEditorPage(1) end
        if dir == "south" then return self:scrollEditorPage(-1) end
    end
    if not self.kb then return false end
    if self.kb:recentDrag() then return true end
    local st = self.editor
    if not (self.view == "editor" and st and st.kb_open and st.kb_y) then return false end
    local handled, text_changed, kb_changed, rects = self.kb:swipe(ges, st.kb_y)
    if handled and self.editor == st and st.kb_open and (text_changed or kb_changed) then
        local prev_can = st.shown_can
        self[1] = self:build()
        self:refreshEditorTyping(text_changed, kb_changed, rects, prev_can)
    end
    return handled
end

return Editor
