-- lumina/ui/usual_row.lua — Lumina
-- The text of a book in the usual lists ("Normal"), on Home and in the Library: the title, the author, the series and how long
-- the book is with when it was opened, one under the other; and at the right, on its own, how the book is: a large percentage
-- with its bar and the time left, or about how long it takes when it was not begun. (The dense and the roomy rows are in
-- book_row.lua.)
--
--   UsualRow.fill(entries, books)   works out what the text of these list entries needs (see data/mybooks.lua). books: a
--                                   function that gives the whole library, for the pace of the reader
--   UsualRow.facts(entry, begun)    { "300 pages", "opened today" }, the ones that are known
--   UsualRow.build(o)               the widget, o.w x o.h. o: title; author, series, series_index (or nil); facts; state
--                                   { pct, done, onhold, next } (or nil: not begun); left, the seconds to its end; time, the
--                                   seconds it takes; note, a few words in the place of the time
--
-- What does not fit in a low row goes, the least important first: the series shares the line of the author, the title has one
-- line, and then the pages.

local Blitbuffer      = require("ffi/blitbuffer")
local Device          = require("device")
local FrameContainer  = require("ui/widget/container/framecontainer")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local TextBoxWidget   = require("ui/widget/textboxwidget")
local TextWidget      = require("ui/widget/textwidget")
local _               = require("lumina.i18n")
local BookState       = require("lumina.ui.book_state")
local Canvas          = require("lumina.ui.canvas")
local LuminaDates     = require("lumina.data.dates")
local LuminaWidgets   = require("lumina.ui.widgets")
local Pictures        = require("lumina.ui.pictures")
local ReadingTime     = require("lumina.data.reading_time")

local Screen = Device.screen
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
local function U(n) return Screen:scaleBySize(n) end

local SOFT = Blitbuffer.Color8(0x55)
local DOT = "  \u{00B7}  "
local COLUMN = 92      -- dp: the bar at the right, and the most the words there take
local MEASURE = 0.3    -- seconds a page may spend on the length of books that were never measured

local UsualRow = {}

-- ── What it tells ──
local function lastOpened()
    local when = {}
    local ok, history = pcall(require, "readhistory")
    for _i, h in ipairs(ok and history.hist or {}) do
        if h.file and (h.time or 0) > (when[h.file] or 0) then when[h.file] = h.time end
    end
    return when
end

function UsualRow.fill(entries, books)
    local when, fresh = lastOpened(), {}
    for _i, e in ipairs(entries) do
        e.last_opened = when[e.file]
        -- (the pages of a book that was opened are known: the others have to be measured)
        if e.status == "unread" or not e.pages then fresh[#fresh + 1] = e end
    end
    ReadingTime.fill(fresh, books, MEASURE)
    return entries
end

function UsualRow.facts(e, begun)
    local out = {}
    local pages, about = begun and tonumber(e.pages) or nil, nil
    if not pages then pages, about = tonumber(e.length), e.length_approx end
    if pages and pages > 1 then out[1] = string.format(about and _("about %d pages") or _("%d pages"), pages) end
    if begun and e.last_opened then out[#out + 1] = LuminaDates.opened(e.last_opened) end
    return out
end

-- ── The drawing ──
local Bar = require("ui/widget/widget"):extend{ w = 0, h = 0, pct = 0 }
function Bar:getSize() return { w = self.w, h = self.h } end
function Bar:paintTo(bb, x, y)
    local r = floor(self.h / 2)
    bb:paintRoundedRect(x, y, self.w, self.h, Blitbuffer.Color8(Pictures.tone(0xC4)), r)
    local fill = floor(self.w * max(0, min(1, self.pct)))
    if fill > 0 then bb:paintRoundedRect(x, y, max(fill, self.h), self.h, Blitbuffer.COLOR_BLACK, r) end
end

local function text(str, face, o)
    return TextWidget:new{ text = str, face = face, bold = o and o.bold, max_width = o and o.w and max(1, floor(o.w)) or nil,
        fgcolor = o and o.soft and SOFT or nil }
end

local function tag(str)
    return FrameContainer:new{
        bordersize = 0, margin = 0, radius = U(7), background = Blitbuffer.Color8(Pictures.tone(0xDD)),
        padding_left = U(10), padding_right = U(10), padding_top = U(2), padding_bottom = U(2),
        text(str, LuminaWidgets.face(13)),
    }
end

-- What goes at the right, from the top: { widget, the air over it }. w: how wide the bar is; most: and the words.
local function column(o, w, most)
    local out = {}
    local function add(widget, air) if widget then out[#out + 1] = { widget, air or 0 } end end
    -- (a figure is never cut: in a narrow row it is smaller)
    local function large(str)
        local t
        for _i, size in ipairs({ 20, 17, 14 }) do
            if t then t:free() end
            t = text(str, LuminaWidgets.face(size), { bold = true })
            if t:getSize().w <= most then break end
        end
        return t
    end
    -- (words that are cut say nothing: without them, then)
    local function small(str)
        local t = str and text(str, LuminaWidgets.secondaryFace(13), { soft = true })
        if t and t:getSize().w > most then
            t:free()
            t = nil
        end
        return t
    end
    local st = o.state
    local pct = st and st.pct and st.pct > 0 and st.pct or nil
    local reading = pct and not (st.done or st.onhold)
    local under = o.note or reading and o.left and string.format(_("%s left"), ReadingTime.text(o.left)) or nil
    if not (st and (pct or st.done or st.onhold or st.next)) then
        local time = ReadingTime.text(o.time)
        if time then add(large(time)) end
        add(small(o.note or time and _("to read") or nil))
        return out
    end
    if not BookState.usual() then
        add(BookState.widget({ pct = pct or 0, done = st.done, onhold = st.onhold, next = st.next }, w, true))
        add(small(under), U(4))
        return out
    end
    if st.done then
        add(tag(_("Read")))
    elseif st.next then
        local time = ReadingTime.text(o.time)
        if time then add(large(time)) end
        add(tag(_("Up next")), time and U(3))
    else
        if pct then add(large(floor(pct * 100 + 0.5) .. "%")) end
        if st.onhold then add(tag(_("On hold")), pct and U(3)) elseif pct then add(Bar:new{ w = w, h = max(3, U(5)), pct = pct }, U(3)) end
    end
    add(small(under), U(6))
    return out
end

-- The author and the series on one line: when there is no room for both, their names are cut and the number stays. With very
-- little room, only the author.
local function both(o, face, w)
    local function piece(str, room) return text(str, face, { w = room, soft = o.soft }) end
    if not o.series then return piece(o.author, w) end
    local number = o.number or ""
    local whole = piece((o.author and o.author .. DOT or "") .. o.series .. number)
    if whole:getSize().w <= w then return whole end
    whole:free()
    local last = number ~= "" and piece(number) or nil
    local rest = w - (last and last:getSize().w or 0)
    local author, dot
    if o.author then
        author, dot = piece(o.author, floor(w * 0.45)), piece(DOT)
        rest = rest - author:getSize().w - dot:getSize().w
    end
    if rest >= U(24) then
        local row = HorizontalGroup:new{ align = "center" }
        for _i, t in ipairs({ author or false, dot or false, piece(o.series, rest), last or false }) do
            if t then row[#row + 1] = t end
        end
        return row
    end
    for _i, t in ipairs({ author or false, dot or false, last or false }) do if t then t:free() end end
    return piece(o.author or o.series, w)
end

-- The ones that fit, the last one first: it is what changes.
local function factsLine(facts, face, w)
    local tries = { table.concat(facts, DOT), facts[#facts] }
    for i, str in ipairs(tries) do
        local t = text(str, face, { soft = true, w = i == #tries and w or nil })
        if i == #tries or t:getSize().w <= w then return t end
        t:free()
    end
end

local NARROW = 170      -- dp: with less than this for the text (beside the index of the folders), a long title gets up to three lines
local LONG = { { 3, "both" }, { 2, "both" } }
local PLANS = {      -- how many lines the title may have, and what goes under it: the first one that fits
    { 2, "author", "series", "facts" }, { 2, "both", "facts" }, { 1, "author", "series", "facts" }, { 1, "both", "facts" },
    { 1, "both" }, { 1, "author" }, { 1 },
}

function UsualRow.build(o)
    local page = Canvas.of(o.w, o.h)
    -- the right
    local parts = column(o, min(U(COLUMN), floor(o.w * 0.3)), min(U(COLUMN), floor(o.w * 0.36)))
    local right, tall = 0, 0
    for _i, p in ipairs(parts) do
        local s = p[1]:getSize()
        right, tall = max(right, s.w), tall + s.h + p[2]
    end
    while tall > o.h and #parts > 1 do
        local last = table.remove(parts)
        tall = tall - last[1]:getSize().h - last[2]
        last[1]:free()
    end
    local y = max(0, floor((o.h - tall) / 2))
    for _i, p in ipairs(parts) do
        y = y + p[2]
        local _w, h = page:put(p[1], o.w - p[1]:getSize().w, y)
        y = y + h
    end
    -- the text
    local w = right > 0 and o.w - right - U(16) or o.w
    local n = o.series_index
    o.number = n and (" \u{00B7} " .. ("%g"):format(n)) or nil
    local title_face, main, second = LuminaWidgets.titleFace(18), LuminaWidgets.secondaryFace(14), LuminaWidgets.secondaryFace(13)
    local titles = {}
    local function title(lines)
        titles[lines] = titles[lines] or TextBoxWidget:new{
            text = o.title, face = title_face, bold = true, width = w, alignment = "left", line_height = 0.1,
            bgcolor = Blitbuffer.Color8(Pictures.paper()),
            height = lines * ceil(1.1 * title_face.size) + 1, height_adjust = true, height_overflow_show_ellipsis = true,
        }
        return titles[lines]
    end
    local has = { author = o.author, series = o.series, both = o.author or o.series, facts = o.facts and o.facts[1] }
    local line = { author = Canvas.lineHeight(main), series = Canvas.lineHeight(second) }
    line.both, line.facts = line.author, line.series
    local function heightOf(plan)
        local h = title(plan[1]):getSize().h
        for k = 2, #plan do if has[plan[k]] then h = h + line[plan[k]] + U(1) end end
        return h
    end
    local chosen, used
    if w < U(NARROW) then
        for _i, plan in ipairs(LONG) do
            if not chosen and title(plan[1]):getSize().h > title(plan[1] - 1):getSize().h and heightOf(plan) <= o.h then chosen = plan end
        end
        -- (with room for the pages too, the first plan that fits has all of it)
        if chosen == LONG[2] and heightOf(PLANS[2]) <= o.h then chosen = PLANS[2] end
        used = chosen and heightOf(chosen)
    end
    for i, plan in ipairs(PLANS) do
        if chosen then break end
        used = heightOf(plan)
        if used <= o.h or i == #PLANS then chosen = plan end
    end
    for lines, t in pairs(titles) do if lines ~= chosen[1] then t:free() end end
    y = max(0, floor((o.h - used) / 2))
    local _w, h = page:put(title(chosen[1]), 0, y - U(1))
    y = y + h
    for k = 2, #chosen do
        local what = chosen[k]
        if has[what] then
            local widget
            if what == "both" then widget = both(o, main, w)
            elseif what == "author" then widget = text(o.author, main, { w = w })
            elseif what == "series" then widget = both({ series = o.series, number = o.number, soft = true }, second, w)
            else widget = factsLine(o.facts, second, w) end
            page:put(widget, 0, y + U(1))
            y = y + line[what] + U(1)
        end
    end
    return page
end

return UsualRow
