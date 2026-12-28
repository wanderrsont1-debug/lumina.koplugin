-- lumina/ui/home_kit.lua — Lumina
-- What the cards at the top of Home share: Daily goal, Your week and Reading calendar
-- (home_goal.lua, home_week.lua, home_calendar.lua) and the Highlight (home_quote.lua).
--
--   Kit.U(n)                       dp to pixels
--   Kit.text(str, size, opts)      a text (opts: bold, secondary, color, max_width)
--   Kit.grey(str, size, max_w)     a quiet one
--   Kit.fit(str, sizes, max_w, opts)   at the biggest size that fits
--   Kit.big(str, max_w)            the number that matters, in bold
--   Kit.duration(seconds), Kit.days(n)   "1 h 5 min", "3 days"
--   Kit.message(w, h, message)     a card with only a message
--   Kit.nothing(w, h)              the one of a card with no reading to show
--   Kit.split(o, chart, rows)      a drawing at the left and a column of texts beside it (over it, on a
--                                  card that is not wide)
--   Kit.pill(w, h, color, child), Kit.bar(w, h, frac)   a rounded box; how far something is
--   Kit.ring(size, thick, frac, child)                  the same as a ring, with something inside
--   Kit.icon(name, size, white)    an icon
--   Kit.edge(w, h, color)          a plain rectangle; the grey of the outline of the covers
--   Kit.title(str, tries, w, align)   a title in the first of { size, lines } that shows it whole
--   Kit.middle(h, child)           centred in the height, at the left
--   Kit.baseline(gap, a, b)        two texts of different sizes standing on the same line
--   Kit.ends(w, a, b)              one at the left and one at the right
--   Kit.dotted(bb, x, y, w)        the dotted line of a goal, painted
--   Kit.statsSignature()           changes when the numbers of a card may have

local Blitbuffer      = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device          = require("device")
local FrameContainer  = require("ui/widget/container/framecontainer")
local Geom            = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan  = require("ui/widget/horizontalspan")
local LeftContainer   = require("ui/widget/container/leftcontainer")
local OverlapGroup    = require("ui/widget/overlapgroup")
local RightContainer  = require("ui/widget/container/rightcontainer")
local TextBoxWidget   = require("ui/widget/textboxwidget")
local TextWidget      = require("ui/widget/textwidget")
local VerticalGroup   = require("ui/widget/verticalgroup")
local VerticalSpan    = require("ui/widget/verticalspan")
local Widget          = require("ui/widget/widget")
local lfs             = require("libs/libkoreader-lfs")
local _               = require("lumina.i18n")
local LuminaDates     = require("lumina.data.dates")
local LuminaPrefs     = require("lumina.data.prefs")
local LuminaWidgets   = require("lumina.ui.widgets")
local OptionSheet     = require("lumina.ui.option_sheet")

local Screen = Device.screen
local BLACK  = Blitbuffer.COLOR_BLACK

local TRACK = 0xC4

local Kit = {
    PANEL = Blitbuffer.COLOR_GRAY_E or Blitbuffer.COLOR_LIGHT_GRAY,   -- the block the cards stand on
    PILL  = Blitbuffer.Color8(0xD6),                                  -- a grey button on it
    TRACK = Blitbuffer.Color8(TRACK), TRACK_GREY = TRACK,             -- the empty part of a bar, everywhere
}

local function U(n) return Screen:scaleBySize(n) end
Kit.U = U

-- ── Texts ──

function Kit.text(str, size, opts)
    opts = opts or {}
    return TextWidget:new{
        text = str, face = opts.secondary and LuminaWidgets.secondaryFace(size) or LuminaWidgets.face(size),
        bold = opts.bold, fgcolor = opts.color, max_width = opts.max_width,
    }
end

function Kit.grey(str, size, max_w)
    return Kit.text(str, size, { secondary = true, color = LuminaWidgets.subtitleColor(), max_width = max_w })
end

-- A text at the biggest of `sizes` (big to small) that fits `max_w`; cut at the smallest.
function Kit.fit(str, sizes, max_w, opts)
    opts = opts or {}
    local t
    for _i, size in ipairs(sizes) do
        if t then pcall(function() t:free() end) end
        t = Kit.text(str, size, opts)
        if t:getSize().w <= max_w then return t end
    end
    if t then pcall(function() t:free() end) end
    return Kit.text(str, sizes[#sizes], { secondary = opts.secondary, bold = opts.bold, color = opts.color, max_width = max_w })
end

-- Same texts as the statistics and book details, so they are translated already.
Kit.duration = LuminaDates.duration

function Kit.days(n)
    return string.format(n == 1 and _("%d day") or _("%d days"), n)
end

function Kit.big(str, max_w)
    return Kit.fit(str, { 28, 26, 24, 22, 20, 18, 16, 14 }, max_w, { bold = true })
end

-- The card with only a message in the middle (no reading statistics yet, or an error).
function Kit.message(w, h, message)
    local t = Kit.grey(message, 14)
    if t:getSize().w > w - 2 * U(24) then
        t:free()
        t = TextBoxWidget:new{
            text = message, face = LuminaWidgets.secondaryFace(14), fgcolor = LuminaWidgets.subtitleColor(), bgcolor = Kit.PANEL,
            width = w - 2 * U(16), alignment = "center",
        }
    end
    return CenterContainer:new{ dimen = Geom:new{ w = w, h = h }, t }
end

-- A card with no reading to show. There is no statistics file only when KOReader's plugin is turned off: then it says so.
function Kit.nothing(w, h)
    return Kit.message(w, h, require("lumina.data.stats").exists() and _("Nothing to show yet.")
        or _("Turn on KOReader's Reading statistics to see this card."))
end

-- ── Small shapes ──

function Kit.middle(h, child)
    return VerticalGroup:new{
        align = "left", VerticalSpan:new{ width = math.max(0, math.floor((h - child:getSize().h) / 2)) }, child,
    }
end

function Kit.baseline(gap, a, b)
    local down = a:getBaseline() - b:getBaseline()
    local function lowered(text, by)
        return by > 0 and VerticalGroup:new{ VerticalSpan:new{ width = by }, text } or text
    end
    return HorizontalGroup:new{
        align = "top", lowered(a, -down), HorizontalSpan:new{ width = gap }, lowered(b, down),
    }
end

function Kit.ends(w, a, b)
    local h = math.max(a:getSize().h, b and b:getSize().h or 0)
    return OverlapGroup:new{
        dimen = Geom:new{ w = w, h = h },
        LeftContainer:new{ dimen = Geom:new{ w = w, h = h }, a },
        b and RightContainer:new{ dimen = Geom:new{ w = w, h = h }, b } or nil,
    }
end

function Kit.dotted(bb, x, y, w)
    local dash, thick = U(3), math.max(2, U(1))
    for dx = 0, w - dash, 2 * dash do
        bb:paintRect(x + dx, y, dash, thick, Blitbuffer.COLOR_DARK_GRAY)
    end
end

function Kit.icon(name, size, white)
    local icon = OptionSheet.iconWidget(name, size, BLACK)
    return white and LuminaWidgets.inverted(icon) or icon
end

local Edge = Widget:extend{ width = 0, height = 0, color = nil }

function Edge:getSize() return Geom:new{ w = self.width, h = self.height } end

function Edge:paintTo(bb, x, y) bb:paintRect(x, y, self.width, self.height, self.color) end

function Kit.edge(w, h, color) return Edge:new{ width = w, height = h, color = color or LuminaWidgets.outlineColor() } end

function Kit.pill(w, h, color, child)
    return FrameContainer:new{
        bordersize = 0, padding = 0, radius = math.floor(h / 2), background = color,
        CenterContainer:new{ dimen = Geom:new{ w = w, h = h }, child or HorizontalSpan:new{ width = 0 } },
    }
end

function Kit.bar(w, h, frac, color)
    local track = Kit.pill(w, h, color or Kit.TRACK)
    if frac <= 0 then return track end
    return OverlapGroup:new{
        dimen = Geom:new{ w = w, h = h }, track, Kit.pill(math.max(h, math.floor(w * math.min(1, frac))), h, BLACK),
    }
end

-- A grey track and, over it, the part reached in black, from the top, clockwise.
local Ring = Widget:extend{ size = 0, thickness = 0, fraction = 0 }

function Ring:getSize() return Geom:new{ w = self.size, h = self.size } end

function Ring:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self.size, h = self.size }
    local t = math.max(2, self.thickness)
    local outer = math.floor(self.size / 2)
    local cx, cy = x + outer, y + outer
    pcall(function()
        bb:paintCircle(cx, cy, outer, Blitbuffer.COLOR_LIGHT_GRAY, t)
        local f = math.max(0, math.min(1, self.fraction or 0))
        if f <= 0 then return end
        if f >= 1 then
            bb:paintCircle(cx, cy, outer, BLACK, t)
            return
        end
        local r = outer - t / 2
        local n = math.max(24, math.ceil(2 * math.pi * r / math.max(1, t / 3)))
        local steps = math.max(1, math.floor(n * f))
        local dot = math.max(1, math.floor(t / 2))
        for i = 0, steps do
            local a = -math.pi / 2 + 2 * math.pi * f * (i / steps)
            bb:paintCircle(math.floor(cx + r * math.cos(a) + 0.5), math.floor(cy + r * math.sin(a) + 0.5), dot, BLACK)
        end
    end)
end

function Kit.ring(size, thickness, fraction, child)
    local dimen = Geom:new{ w = size, h = size }
    return OverlapGroup:new{
        dimen = dimen, Ring:new{ size = size, thickness = thickness, fraction = fraction },
        CenterContainer:new{ dimen = dimen:copy(), child or HorizontalSpan:new{ width = 0 } },
    }
end

-- A title in the serif of the titles, in the first of `tries` ({ size, lines }) that shows it whole; in the
-- last one it is cut. `paper`: the colour under it (the grey of a card when nil). Returns the widget and whether it was.
function Kit.title(str, tries, w, align, paper)
    for i, try in ipairs(tries) do
        local args = {
            text = str, face = LuminaWidgets.titleFace(try[1]), bold = true, width = w,
            bgcolor = paper or Kit.PANEL, alignment = align or "left",
        }
        local probe = TextBoxWidget:new{ text = "A" .. ("\nA"):rep(try[2] - 1), face = args.face, bold = true, width = w }
        local max_h = probe:getSize().h
        probe:free()
        local box = TextBoxWidget:new(args)
        if box:getSize().h <= max_h then return box, false end
        box:free()
        if i == #tries then
            args.height, args.height_overflow_show_ellipsis = max_h, true
            return TextBoxWidget:new(args), true
        end
    end
end

-- The same in one line, as wide as its text.
function Kit.titleLine(str, sizes, max_w)
    for i, size in ipairs(sizes) do
        local last = i == #sizes
        local t = TextWidget:new{
            text = str, face = LuminaWidgets.titleFace(size), bold = true, max_width = last and max_w or nil,
        }
        if last or t:getSize().w <= max_w then return t end
        t:free()
    end
end

-- A card that is not wide: the two texts that matter the most over the drawing.
local function stacked(o, chart, rows)
    local W, H, clear = o.w, o.h, o.clear or 0
    local gap = U(8)
    local a, b = Kit.grey("Ag", 15), Kit.big("0", W)
    local head = a:getSize().h + b:getSize().h
    a:free()
    b:free()
    local drawing = chart(W, H - clear - head - gap)
    local ds = drawing:getSize()
    local list = rows(W)
    local col = VerticalGroup:new{ align = "left", list[1], list[2] }
    for i = 3, #list do list[i]:free() end
    local y = clear + math.floor(math.max(0, H - clear - head - gap - ds.h) / 2)
    col.overlap_offset = { 0, y }
    drawing.overlap_offset = { math.floor((W - ds.w) / 2), y + head + gap }
    return OverlapGroup:new{ dimen = Geom:new{ w = W, h = H }, col, drawing }
end

-- A drawing at the left, 62% of the card, and beside it a column of texts, both centred.
--   o            { w, h, clear }: `clear` is what the marks of the views take at the top right
--   chart(w, h)  the drawing, at most this big
--   rows(w)      the texts, the most important first: the last ones go when they do not fit
-- (chart is called first: rows can say what it found.)
function Kit.split(o, chart, rows)
    local W, H = o.w, o.h
    if W < 2 * H then return stacked(o, chart, rows) end
    local gap = U(22)
    local drawing = chart(math.floor(W * 0.62), H)
    local ds = drawing:getSize()
    local x = ds.w + gap
    local list = rows(W - x)
    local room = H - 2 * math.max(0, o.clear or 0)
    local col, col_h = VerticalGroup:new{ align = "left" }, 0
    for i, row in ipairs(list) do
        local h = row:getSize().h
        if i <= 2 or col_h + h <= room then
            col[#col + 1] = row
            col_h = col_h + h
            if i < #list then
                col[#col + 1] = VerticalSpan:new{ width = U(2) }
                col_h = col_h + U(2)
            end
        else
            row:free()
        end
    end
    drawing.overlap_offset = { 0, math.floor((H - ds.h) / 2) }
    -- a column too tall to be centred clear of the marks goes under them
    col.overlap_offset = { x, math.max(math.min(o.clear or 0, H - col_h), math.floor((H - col_h) / 2)) }
    return OverlapGroup:new{ dimen = Geom:new{ w = W, h = H }, drawing, col }
end

-- What the cards of the statistics show depends on: the day (today's reading, the streak), the two goals
-- and the statistics database (it changes every time a reading session is saved). Home keeps this text from the build and
-- builds the card again when it is not the same (the day turned while Home was open, a goal was changed in
-- the Goals screen that a tap on the card opens, the statistics were refreshed there...).
function Kit.statsSignature()
    local db = ""
    pcall(function()
        local attr = lfs.attributes(require("datastorage"):getSettingsDir() .. "/statistics.sqlite3")
        if attr and attr.mode == "file" then db = (attr.size or 0) .. ":" .. (attr.modification or 0) end
    end)
    return table.concat({
        os.date("%Y-%m-%d"), tostring(LuminaPrefs.get("goal_daily_min")), tostring(LuminaPrefs.get("goal_year_books")), db,
    }, "|")
end

return Kit
