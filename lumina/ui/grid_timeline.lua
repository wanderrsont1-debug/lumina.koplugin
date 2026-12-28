-- lumina/ui/grid_timeline.lua — Lumina
-- The folders as a timeline, in the place of their usual grid, on Home and in the Library: each of the two chooses it with its
-- adjust button (LuminaPrefs.timeline). Nothing else is drawn like this. A line down the middle of the
-- page with what was read on both sides of it, the last first. The months are on the line, each with how many things it has; then
-- come the books that were never opened, on a line of dashes, and what has no date. The dates are of data/timeline.lua.
--
-- It is all black, white and two dark greys, and one page after the other: nothing scrolls. How many there are on a page comes
-- close to the covers per page chosen in Settings, as far as the covers can still be told apart and touched.
--
--   GridTimeline.measure(w, h, o)      what fits in w x h, as a table for draw; m.n: how many on a page. nil: there is no room for
--                                      it, and the usual grid is shown. o: { cols, rows }, the covers per page chosen in
--                                      Settings, nil when it is automatic
--   GridTimeline.draw(w, h, things, m, mark_size)   the page (a widget) and where each thing is in it ({ x, y, w, h })
--       things: a book   { file, title, pct, done, onhold, next, mark }     mark: the square of the selection mode
--               another  { group = { name, count, files, icon, progress, pinned, picture } }     a folder, or the case of a
--                                      series, which is what has a picture(w, h) of its own
--               when     of any of them: its mark of Timeline.arrange (the screen puts its list in that order)

local Blitbuffer    = require("ffi/blitbuffer")
local Device        = require("device")
local Geom          = require("ui/geometry")
local TextWidget    = require("ui/widget/textwidget")
local Widget        = require("ui/widget/widget")
local _             = require("lumina.i18n")
local LuminaDates   = require("lumina.data.dates")
local LuminaPrefs   = require("lumina.data.prefs")
local CoverBadge    = require("lumina.ui.cover_badge")
local GroupCard     = require("lumina.ui.group_card")
local GroupProgress = require("lumina.ui.group_progress")
local LuminaWidgets = require("lumina.ui.widgets")
local Marks         = require("lumina.ui.marks")
local PinMark       = require("lumina.ui.pin_mark")
local Rounded       = require("lumina.ui.rounded")
local VolumeTitle   = require("lumina.ui.volume_title")

local Screen = Device.screen
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
local function U(n) return Screen:scaleBySize(n) end

local RATIO = 1.5
local PILL, AIR = 22, 6                       -- dp: the name of a month, and what is left free over and under it
local LINE, ARM, DOT = 3, 2, 7                -- dp: the line, what goes from it to a cover, and half of the dot on it
local BLACK, WHITE, SOFT = 0, 0xFF, 0x55

local GridTimeline = {}

-- ── The line and its dots ──
local Dashes = Widget:extend{ w = 0, h = 0 }
function Dashes:getSize() return Geom:new{ w = self.w, h = self.h } end
function Dashes:paintTo(bb, x, y)
    local dash, gap, at = U(6), U(5), 0
    while at < self.h do
        bb:paintRect(x, y + at, self.w, min(dash, self.h - at), Blitbuffer.Color8(SOFT))
        at = at + dash + gap
    end
end

-- full: it was read. A ring: it was begun, or (in grey) not even that.
local Dot = Widget:extend{ size = 0, full = false, grey = BLACK }
function Dot:getSize() return Geom:new{ w = self.size, h = self.size } end
function Dot:paintTo(bb, x, y)
    local r = self.size / 2
    Marks.disc(bb, x + r, y + r, r, self.grey)
    if not self.full then Marks.disc(bb, x + r, y + r, r - U(LINE), WHITE) end
end

-- ── How much fits ──
function GridTimeline.measure(w, h, o)
    local half = floor(w / 2)
    local wide = half >= U(200)
    local arm = U(wide and 30 or 24)
    if half < U(110) then return nil end
    -- Two covers of the same side are two steps apart, and the name of a month goes between them.
    local between = U(PILL) + 2 * U(AIR)
    local cover_most = floor((half - arm) * 0.42)
    local least, usual = U(46), U(wide and 60 or 50)
    local most = max(usual, (cover_most * RATIO + between) / 2 + U(6))
    local function count(step) return (h + between) / step - 1 end
    local highest = floor(count(least))
    if highest < 2 then return nil end
    local n = max(min(o.cols and o.cols * o.rows or floor(count(usual)), highest), min(highest, ceil(count(most))))
    local step = (h + between) / (n + 1)
    local cover = min(cover_most, floor((2 * step - between) / RATIO))
    return { n = n, step = step, between = between, half = half, arm = arm, cover = cover, wide = wide, w = w, h = h,
        text = min(half - arm - cover - U(7), U(210)) }
end

-- ── The words ──
-- "dec", with the year when it is another one; and how many things there are in it.
local function partName(when)
    local name
    if when.part == "todo" then
        name = _("Not opened")
    elseif when.part == "none" then
        name = _("No date")
    else
        name = LuminaDates.inline((LuminaDates.format("%b", when.time):gsub("%.$", "")))
        if os.date("%Y", when.time) ~= os.date("%Y") then name = name .. " " .. os.date("%Y", when.time) end
    end
    return name .. "  \u{00B7}  " .. when.count
end

-- How the book or the folder is, and the day. A date that is only the one of the file is told as such.
local function words(t)
    local when, state = t.when, nil
    if t.group then
        state = GroupProgress.words(t.group.progress, t.group.count)
    elseif LuminaPrefs.progressLook() ~= "off" then
        if t.done then
            state = _("Read")
        elseif t.onhold then
            state = _("On hold")
        elseif t.pct and t.pct > 0 then
            state = max(1, floor(t.pct * 100 + 0.5)) .. "%"
        elseif t.next then
            state = _("Up next")
        end
    end
    if not when.time then return state or when.part == "todo" and _("To read") or _("Opened") end
    return state or _("Opened"), when.from == "file" and _("file date")
        or string.format(_("day %d"), tonumber(os.date("%d", when.time)))
end

local function isRead(t)
    if not t.group then return t.done and LuminaPrefs.progressLook() ~= "off" end
    local p = t.group.progress
    return p ~= nil and p.read == p.total
end

-- The title and, under it, how it is: in one line, or in two when they do not fit. Its middle is at `middle` and it is up to
-- `room` tall; the text of the left side ends where its cover starts.
local function text(f, t, x, middle, room, m, side)
    local w = m.text
    local state, day = words(t)
    local function line(str)      -- (with smaller letters rather than cut)
        for size = 12, 10, -1 do
            local widget = f:text(str, size, { soft = true })
            if widget:getSize().w <= w then return widget end
            widget:free()
        end
        return f:text(str, 10, { soft = true, max_width = w })
    end
    local lines = {}
    if day then
        local both = f:text(state .. ", " .. day, 12, { soft = true })
        if both:getSize().w <= w then
            lines[1] = both
        else
            both:free()
            lines[1], lines[2] = line(state), line(day)
        end
    else
        lines[1] = line(state)
    end
    local one = ceil(1.32 * LuminaWidgets.face(12).size)      -- (closer to each other than the widgets are tall)
    local name = t.group and t.group.name or t.title or ""
    local size = m.wide and m.cover >= U(50) and 15 or 13
    size = f:wholeWords(name, size, w - U(12), { bold = true, least = 10, cut = size })      -- (with room for a "…" after it)
    local face = LuminaWidgets.titleFace(size)
    local most = floor((room - #lines * one) / ceil((1 + VolumeTitle.SPREAD) * face.size))
    local title = VolumeTitle.box(name, face, w, max(1, min(4, most)), side)
    local y = floor(middle - (title:getSize().h + #lines * one) / 2)
    f.page:put(title, x, y)
    y = y + title:getSize().h
    for _i, widget in ipairs(lines) do
        local s = widget:getSize()
        f.page:put(widget, side == "right" and x + w - s.w or x, y + (one - s.h) / 2)
        y = y + one
    end
end

-- The cover of a book. How far it is goes beside it, whatever was chosen in Settings.
local function cover(f, t, x, y, w, h, mark_size)
    f.page:put(Rounded.cover(t.file, w, h, { fill = true }), x, y)
    if t.mark then
        f.page:put(CoverBadge.Overlay:new{
            w = w, h = h, rect = { x = 0, y = 0, w = w, h = h }, more = t.mark, more_size = mark_size,
        }, x, y)
    end
end

-- ── The page ──
function GridTimeline.draw(w, h, things, m, mark_size)
    local f = require("lumina.ui.home_pages").frame(w, h)
    local page, cx, places = f.page, m.half, {}
    local cover_h = floor(m.cover * RATIO)
    -- (one that comes with no mark has no date, rather than no page)
    for _i, t in ipairs(things) do t.when = t.when or { part = "none", count = #things } end
    local function middleOf(i) return floor(m.step * i - m.between / 2) end
    -- The line: whole for what has a date, of dashes for the rest. It goes on to the foot of a page that is full.
    local foot = #things >= m.n and m.h or min(m.h, middleOf(#things) + U(20))
    local cut = foot
    for i, t in ipairs(things) do
        if not t.when.time then
            cut = i == 1 and 0 or floor(middleOf(i) - m.step / 2)
            break
        end
    end
    local line = U(LINE)
    local lx = cx - floor(line / 2)
    if cut > 0 then page:box(lx, 0, line, cut, BLACK) end
    if cut < foot then page:put(Dashes:new{ w = line, h = foot - cut }, lx, cut) end
    -- (also at the top of a page, for the month that goes on)
    local function starts(i) return i == 1 or things[i] ~= nil and things[i].when.part ~= things[i - 1].when.part end
    local names = {}
    for i, t in ipairs(things) do
        local left, y = i % 2 == 1, middleOf(i)
        local grey = t.when.time and BLACK or SOFT
        local x = left and cx - m.arm - m.cover or cx + m.arm
        page:box(left and cx - m.arm or cx, y - floor(U(ARM) / 2), m.arm, U(ARM), grey)
        local top = floor(y - cover_h / 2)
        if t.group then
            local g = t.group
            local card = g.picture and g.picture(m.cover, cover_h) or GroupCard.build(g.name, g.count, g.files, m.cover, cover_h,
                { icon = g.icon, compact = true })
            page:put(g.pinned and PinMark.over(card, m.cover) or card, x, top)
        else
            cover(f, t, x, top, m.cover, cover_h, mark_size)
        end
        -- The text can be taller than the cover, but not where the name of a month is over or under it.
        local room = 2 * m.step - (((i > 1 and starts(i - 1)) or starts(i + 1)) and U(PILL) + U(4) or U(8))
        room = min(room, 2 * y, 2 * (m.h - y))
        text(f, t, left and x - U(7) - m.text or x + m.cover + U(7), y, room, m, left and "right" or "left")
        local r = U(DOT)
        page:put(Dot:new{ size = 2 * r, full = isRead(t), grey = grey }, cx - r, y - r)
        if starts(i) then names[#names + 1] = { name = partName(t.when), left = not left, y = y } end
        -- What answers to a tap is the whole side, but not where the name of a month can be.
        local from, to = max(0, y - floor(m.step - U(PILL) / 2)), min(m.h, y + floor(m.step - U(PILL) / 2))
        places[i] = { x = left and 0 or cx, y = from, w = left and cx or m.w - cx, h = to - from }
    end
    for _i, n in ipairs(names) do
        local pad, off = U(9), U(DOT) + U(5)
        local label = TextWidget:new{ text = n.name, face = LuminaWidgets.face(13), bold = true, fgcolor = Blitbuffer.COLOR_WHITE,
            max_width = m.half - off - 2 * pad }
        local size = label:getSize()
        local w, h = size.w + 2 * pad, U(PILL)
        local x = n.left and cx - off - w or cx + off
        page:box(x, n.y - floor(h / 2), w, h, BLACK, floor(h / 2))
        page:put(label, x + pad, n.y - size.h / 2)
    end
    return page, places
end

return GridTimeline
