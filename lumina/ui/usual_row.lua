-- lumina/ui/usual_row.lua — Lumina
-- The text of a book in the usual lists ("Normal"), on Home and in the Library: the title, the author, the series and how long
-- the book is with when it was opened, one under the other; and at the right, on its own, how the book is: a large percentage
-- with its bar and the time left, or about how long it takes when it was not begun. Beside the index of the folders, where the
-- row is narrow, that goes in one line under the text, so the title has the whole width. (The dense and the roomy rows are
-- in book_row.lua.)
--
--   UsualRow.fill(entries, books)   works out what the text of these list entries needs (see data/mybooks.lua). books: a
--                                   function that gives the whole library, for the pace of the reader; without it, only what
--                                   is known already: nothing is measured (while someone is typing)
--   UsualRow.facts(entry, begun)    { "300 pages", "opened today" }, the ones that are known
--   UsualRow.build(o)               the widget, o.w x o.h. o: title; author, series, series_index (or nil); facts; state
--                                   { pct, done, onhold, next } (or nil: not begun); left, the seconds to its end; time, the
--                                   seconds it takes; note, a few words in the place of the time; beside: is it beside the
--                                   index?
--   UsualRow.authorLine(o, w, first)   the author and the series on one line. o: author, series, series_index, soft (grey).
--                                   first: "author" or "series", the only one to tell when there is no room for both
--   UsualRow.group(o)               the text of an author, a series, a folder..., o.w x o.h. o: name; mark, the icon of a
--                                   genre; author, of a series; progress and total (see GroupProgress.line)
--
-- What does not fit in a low row goes, the least important first: the series shares the line of the author, the title has one
-- line, and then the pages.

local Blitbuffer      = require("ffi/blitbuffer")
local Device          = require("device")
local FrameContainer  = require("ui/widget/container/framecontainer")
local Geom            = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan  = require("ui/widget/horizontalspan")
local LeftContainer   = require("ui/widget/container/leftcontainer")
local TextWidget      = require("ui/widget/textwidget")
local VerticalGroup   = require("ui/widget/verticalgroup")
local VerticalSpan    = require("ui/widget/verticalspan")
local _               = require("lumina.i18n")
local BookState       = require("lumina.ui.book_state")
local Canvas          = require("lumina.ui.canvas")
local GroupCard       = require("lumina.ui.group_card")
local GroupProgress   = require("lumina.ui.group_progress")
local LuminaDates     = require("lumina.data.dates")
local LuminaWidgets   = require("lumina.ui.widgets")
local Pictures        = require("lumina.ui.pictures")
local ReadingTime     = require("lumina.data.reading_time")
local VolumeTitle     = require("lumina.ui.volume_title")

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
    ReadingTime.fill(fresh, books, books and MEASURE or -1)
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

-- What a book is in order of, by rating or by length: its stars or its pages (nil when they are not known). The second value is
-- false in the other orders.
function UsualRow.sortNote(sort, e)
    if sort == "rating" then
        return e.rating and (floor(e.rating) .. " \u{2605}") or _("Not rated"), true
    elseif sort == "shortest" or sort == "longest" then
        return e.length and string.format(e.length_approx and _("about %d pages") or _("%d pages"), e.length) or nil, true
    end
    return nil, false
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
    local look = BookState.look("rows")
    if look == "on_cover" then
        -- (the cover tells it: here is only the time)
        local time = st.next and ReadingTime.text(o.time)
        if time then add(large(time)) end
        add(small(under or time and _("to read") or nil))
        return out
    elseif look ~= "tags" then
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

-- The same in one line, at most `w` wide: it goes under the text, beside the index. What does not fit is left out, the last
-- first. nil: nothing to tell.
local function stateLine(o, w)
    local row, used = HorizontalGroup:new{ align = "center" }, 0
    local function add(widget, gap)
        if not widget then return end
        gap = #row > 0 and gap or 0
        local wide = widget:getSize().w
        if #row > 0 and used + gap + wide > w then widget:free() return end
        if gap > 0 then row[#row + 1] = HorizontalSpan:new{ width = gap } end
        row[#row + 1] = widget
        used = used + gap + wide
    end
    local function figure(str) return text(str, LuminaWidgets.face(13), { bold = true }) end
    local function small(str) return str and text(str, LuminaWidgets.secondaryFace(13), { soft = true }) end
    local st = o.state
    local pct = st and st.pct and st.pct > 0 and st.pct or nil
    local reading = pct and not (st.done or st.onhold)
    local under = o.note or reading and o.left and string.format(_("%s left"), ReadingTime.text(o.left)) or nil
    local time = ReadingTime.text(o.time)
    if not (st and (pct or st.done or st.onhold or st.next)) then
        add(time and figure(time))
        add(small(o.note or time and _("to read") or nil), U(5))
    elseif BookState.look("rows") == "on_cover" then
        add(st.next and time and figure(time))
        add(small(under), U(8))
    elseif not BookState.usual("rows") then
        add(BookState.widget({ pct = pct or 0, done = st.done, onhold = st.onhold, next = st.next }, w))
        add(small(under), U(8))
    else
        if st.done then add(tag(_("Read"))) elseif st.onhold then add(tag(_("On hold"))) elseif st.next then add(tag(_("Up next"))) end
        if reading and not st.next then add(Bar:new{ w = U(54), h = max(3, U(5)), pct = pct }) end
        if st.next then add(time and figure(time), U(8)) elseif pct and not st.done then add(figure(floor(pct * 100 + 0.5) .. "%"), U(8)) end
        add(small(under), U(8))
    end
    return #row > 0 and row or nil
end

-- The author and the series on one line: when there is no room for both, their names are cut and the number stays. With very
-- little room, only the author. first: see UsualRow.authorLine.
local function both(o, face, w, first)
    local function piece(str, room) return text(str, face, { w = room, soft = o.soft }) end
    if not o.series then return piece(o.author, w) end
    local number = o.series_index and " \u{00B7} " .. ("%g"):format(o.series_index) or ""
    local whole = piece((o.author and o.author .. DOT or "") .. o.series .. number)
    if whole:getSize().w <= w then return whole end
    whole:free()
    if first and o.author then
        if first == "author" then return piece(o.author, w) end
        return both({ series = o.series, series_index = o.series_index, soft = o.soft }, face, w)
    end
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

function UsualRow.authorLine(o, w, first) return both(o, LuminaWidgets.secondaryFace(14), w, first) end

-- The ones that fit, the last one first: it is what changes.
local function factsLine(facts, face, w)
    local tries = { table.concat(facts, DOT), facts[#facts] }
    for i, str in ipairs(tries) do
        local t = text(str, face, { soft = true, w = i == #tries and w or nil })
        if i == #tries or t:getSize().w <= w then return t end
        t:free()
    end
end

local UNDER = 260       -- dp: with less than this beside the index, how the book is goes under the text
local NARROW = 170      -- dp: with less than this for the text (beside the index of the folders), a long title gets up to three lines
local LONG = { { 3, "both" }, { 2, "both" } }
local PLANS = {      -- how many lines the title may have, and what goes under it: the first one that fits
    { 2, "author", "series", "facts" }, { 2, "both", "facts" }, { 1, "author", "series", "facts" }, { 1, "both", "facts" },
    { 1, "both" }, { 1, "author" }, { 1 },
}

-- The letters of a title, `w` wide: smaller when a word would be broken in two.
local function titleFace(title, w)
    local face
    for _i, size in ipairs({ 18, 16, 14 }) do
        face = LuminaWidgets.titleFace(size)
        local wide = 0
        for word in title:gmatch("%S+") do
            if #word > 7 then      -- (a shorter one always fits)
                local t = text(word, face, { bold = true })
                wide = max(wide, t:getSize().w)
                t:free()
            end
        end
        if wide <= w then break end
    end
    return face
end

function UsualRow.build(o)
    local page = Canvas.of(o.w, o.h)
    local narrow = o.beside and o.w < U(UNDER)
    -- the right
    local parts = narrow and {} or column(o, min(U(COLUMN), floor(o.w * 0.3)), min(U(COLUMN), floor(o.w * 0.36)))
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
    local title_face, main, second = titleFace(o.title, w), LuminaWidgets.secondaryFace(14), LuminaWidgets.secondaryFace(13)
    local titles = {}
    local function title(lines)
        titles[lines] = titles[lines] or VolumeTitle.box(o.title, title_face, w, lines)
        return titles[lines]
    end
    local foot, room = narrow and stateLine(o, w) or nil, o.h
    if foot then
        room = o.h - foot:getSize().h - U(5)
        if title(1):getSize().h > room then      -- (a very low row: only the title)
            foot:free()
            foot, room = nil, o.h
        end
    end
    local has = { author = o.author, series = o.series, both = o.author or o.series, facts = not narrow and o.facts and o.facts[1] }
    local line = { author = Canvas.lineHeight(main), series = Canvas.lineHeight(second) }
    line.both, line.facts = line.author, line.series
    local function heightOf(plan)
        local h = title(plan[1]):getSize().h
        for k = 2, #plan do if has[plan[k]] then h = h + line[plan[k]] + U(1) end end
        return h
    end
    local chosen, used
    if narrow or w < U(NARROW) then
        for _i, plan in ipairs(LONG) do
            if not chosen and title(plan[1]):getSize().h > title(plan[1] - 1):getSize().h and heightOf(plan) <= room then chosen = plan end
        end
        -- (with room for the pages too, the first plan that fits has all of it)
        if chosen == LONG[2] and heightOf(PLANS[2]) <= room then chosen = PLANS[2] end
        used = chosen and heightOf(chosen)
    end
    for i, plan in ipairs(PLANS) do
        if chosen then break end
        used = heightOf(plan)
        if used <= room or i == #PLANS then chosen = plan end
    end
    for lines, t in pairs(titles) do if lines ~= chosen[1] then t:free() end end
    y = max(0, floor((room - used) / 2))
    local _w, h = page:put(title(chosen[1]), 0, y - U(1))
    y = y + h
    for k = 2, #chosen do
        local what = chosen[k]
        if has[what] then
            local widget
            if what == "both" then widget = both(o, main, w)
            elseif what == "author" then widget = text(o.author, main, { w = w })
            elseif what == "series" then widget = both({ series = o.series, series_index = o.series_index, soft = true }, second, w)
            else widget = factsLine(o.facts, second, w) end
            page:put(widget, 0, y + U(1))
            y = y + line[what] + U(1)
        end
    end
    if foot then page:put(foot, 0, y + U(5)) end
    return page
end

-- What a low row does without, one after the other: the second line of the name, the air between the lines, the author.
local GROUPS = { { lines = 2, gap = 4, author = true }, { lines = 1, gap = 4, author = true }, { lines = 1, gap = 0, author = true }, { lines = 1, gap = 2 } }

function UsualRow.group(o)
    local face = LuminaWidgets.titleFace(17)
    local block
    for i, plan in ipairs(GROUPS) do
        block = VerticalGroup:new{ align = "left", GroupCard.named(o.mark, 18, o.w, function(w)
            return VolumeTitle.box(o.name, face, w, plan.lines)
        end, 1.1 * face.size) }
        local function add(widget)
            block[#block + 1] = VerticalSpan:new{ width = U(plan.gap) }
            block[#block + 1] = widget
        end
        if o.author and plan.author then add(text(o.author, LuminaWidgets.secondaryFace(14), { w = o.w, soft = true })) end
        add(GroupProgress.line(o.progress, o.total, o.w))
        if i == #GROUPS or block:getSize().h <= o.h then break end
        block:free()
    end
    return LeftContainer:new{ dimen = Geom:new{ w = o.w, h = o.h }, block }
end

return UsualRow
