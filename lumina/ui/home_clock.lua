-- lumina/ui/home_clock.lua — Lumina
-- The "Clock" card: a view of the top of Home (Settings > Home > Top of Home), off by default. The
-- time, big, in the serif of the titles, and the day under it. home.lua draws it again every minute.
--
--                 17:11
--       Wednesday, December 23
--
-- Settings > Home > Top of Home > Clock can change the numbers for a clock with hands ("clock_look",
-- clock_dial.lua).
--
-- With "Line from a book" on (the setting `clock_quote`, on the same page) the time goes to the left
-- and beside it is a line from a book that mentions it, with its title and author (data/literary.lua,
-- based on the Literary Clock plugin; the lines are only in English).
--
-- HomeClock.build{ w, h, now } returns the widget (w x h); HomeClock.signature() changes when a
-- setting it depends on does.

local Blitbuffer      = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device          = require("device")
local Geom            = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan  = require("ui/widget/horizontalspan")
local LineWidget      = require("ui/widget/linewidget")
local OverlapGroup    = require("ui/widget/overlapgroup")
local TextWidget      = require("ui/widget/textwidget")
local VerticalGroup   = require("ui/widget/verticalgroup")
local VerticalSpan    = require("ui/widget/verticalspan")
local _               = require("lumina.i18n")
local LuminaClock     = require("lumina.data.clock")
local LuminaFonts     = require("lumina.data.fonts")
local LuminaPrefs     = require("lumina.data.prefs")
local LuminaWidgets   = require("lumina.ui.widgets")
local ClockDial       = require("lumina.ui.clock_dial")
local Kit             = require("lumina.ui.home_kit")
local Fresh           = require("lumina.ui.home_fresh")
local Literary        = require("lumina.data.literary")
local QuoteLayout     = require("lumina.ui.quote_layout")

local Screen = Device.screen
local BLACK = Blitbuffer.COLOR_BLACK

local HomeClock = {}

local MIN_QUOTE = 9    -- smallest quote font size (dp)
local MAX_QUOTE = 17   -- largest quote font size (dp)

local function U(n) return Screen:scaleBySize(n) end

-- The name KOReader finds a font file by: its file name, or the whole path.
local function fontName(path)
    local Font = require("ui/font")
    local base = path:match("([^/\\]+)$") or path
    for _i, candidate in ipairs({ base, path }) do
        local ok, face = pcall(function() return Font:getFace(candidate, 12) end)
        if ok and face then return candidate end
    end
    return nil
end

-- The four-style font set quote_layout.lua expects:
--   [0] regular      the quote's body and the author         (secondary)
--   [1] italic       (secondary; upright when it has none)
--   [2] bold         the time words and the book title        (primary)
--   [3] bold italic
-- With no font chosen for a role, KOReader's own Noto Sans.
local function fontSet()
    local secondary = LuminaFonts.chosen("secondary")
    local primary   = LuminaFonts.chosen("primary")
    local sec_name  = secondary and fontName(secondary)
    local pri_name  = primary and fontName(primary)
    local reg  = sec_name or "NotoSans-Regular.ttf"
    local ital = sec_name or "NotoSans-Italic.ttf"
    local bold = pri_name or "NotoSans-Bold.ttf"
    -- A chosen primary font is one file of unknown weight: KOReader thickens
    -- it itself, so the emphasis shows whatever the font is.
    local fake = {}
    if pri_name then fake[2], fake[3] = true, true end
    return {
        [0] = reg, [1] = ital, [2] = bold, [3] = bold,
        fake_bold = fake,
        key = table.concat({ reg, ital, bold, fake[2] and "fb" or "" }, "|"),
    }
end

-- The month has no capital inside a date in Portuguese and Spanish ("23 de dezembro"): KOReader has it with one.
local function dateText(pattern, t)
    return (LuminaClock.expand(pattern, t):gsub(" de (%u)", function(c) return " de " .. c:lower() end))
end

HomeClock.dateText = dateText

local function free(...)
    for _i, w in ipairs({ ... }) do w:free() end
end

-- The time at the biggest size that fits `max_w`. Its line has a lot of empty height over and under the
-- digits: also returns how much is over them and how tall they are.
local function timeWidget(t, size, max_w)
    local text, w = LuminaClock.timeText(t), nil
    while true do
        w = TextWidget:new{ text = text, face = LuminaWidgets.titleFace(size) }
        if w:getSize().w <= max_w or size <= 20 then break end
        free(w)
        size = size - 4
    end
    local h = w:getSize().h
    return w, math.floor(h * 0.26), math.floor(h * 0.52)
end

-- The time with some lines under it, centred in the height; in the width too when `centred`.
local function timeOver(W, H, time, top, digits, lines, gap, centred)
    local out = OverlapGroup:new{ dimen = Geom:new{ w = W, h = H } }
    local function put(w, y)
        w.overlap_offset = { centred and math.floor((W - w:getSize().w) / 2) or 0, y }
        out[#out + 1] = w
    end
    local total = digits + gap
    for _i, l in ipairs(lines) do total = total + l:getSize().h end
    local y = math.floor((H - total) / 2)
    put(time, y - top)
    y = y + digits + gap
    for _i, l in ipairs(lines) do
        put(l, y)
        y = y + l:getSize().h
    end
    return out
end

-- The clock with hands over some lines, all of it centred. On a card too low for both only the clock is left.
local function dialOver(W, H, now, lines)
    local out = VerticalGroup:new{ align = "center" }
    local size, gap = H - U(26), U(8)
    for _i, l in ipairs(lines) do size = size - l:getSize().h end
    if size - gap < U(80) then
        free(unpack(lines))
        size, lines = H - U(16), {}
    else
        size = size - gap
        out[2] = VerticalSpan:new{ width = gap }
    end
    out[1] = ClockDial:new{ size = math.min(W, size), now = now }
    for _i, l in ipairs(lines) do out[#out + 1] = l end
    return CenterContainer:new{ dimen = Geom:new{ w = W, h = H }, out }
end

-- The clock with hands and, at its right, the day.
local function withHands(W, H, now)
    if W < U(420) then      -- beside another card
        return dialOver(W, H, now, { Kit.fit(dateText(_("%A, %B %e"), now), { 14, 13, 12 }, W) })
    end
    local size, gap = math.floor(math.min(H - U(H < U(130) and 16 or 26), W * 0.45)), U(36)
    local left = W - size - gap
    local day = VerticalGroup:new{
        align = "left",
        Kit.titleLine(LuminaClock.expand("%A", now), { 34, 30, 26, 22 }, left),
        Kit.text(dateText(_("%B %e"), now), 20, { secondary = true, max_width = left }),
    }
    return CenterContainer:new{
        dimen = Geom:new{ w = W, h = H },
        HorizontalGroup:new{ align = "center", ClockDial:new{ size = size, now = now }, HorizontalSpan:new{ width = gap }, day },
    }
end

local function plain(W, H, now)
    -- as big as the height lets it be: the card is lower with the screen held sideways
    local time, top, digits = timeWidget(now, math.min(104, math.floor(H / U(100) * 70)), W * 0.8)
    local date
    for _i, size in ipairs({ 20, 18, 16, 15, 14 }) do     -- (smaller on a narrow card, before it is cut)
        if date then free(date) end
        date = TextWidget:new{ text = dateText(_("%A, %B %e"), now), face = LuminaWidgets.face(size) }
        if date:getSize().w <= W then break end
    end
    if date:getSize().w > W then
        free(date)
        date = TextWidget:new{ text = dateText(_("%A, %B %e"), now), face = LuminaWidgets.face(14), max_width = W }
    end
    return timeOver(W, H, time, top, digits, { date }, U(18), true)
end

local function withQuote(W, H, now)
    local text, title, author = Literary.pick(now)
    local left_w = math.floor(W * 0.34)
    local day = {
        TextWidget:new{ text = LuminaClock.expand("%A", now), face = LuminaWidgets.face(17), bold = true, max_width = left_w },
        TextWidget:new{ text = dateText(_("%B %e"), now), face = LuminaWidgets.secondaryFace(15), max_width = left_w },
    }
    local left
    if LuminaPrefs.choice("clock_look") == "analog" and not Fresh.on() then
        left = dialOver(left_w, H, now, day)
    else
        local time, top, digits = timeWidget(now, 60, left_w)
        left = timeOver(left_w, H, time, top, digits, day, U(14))
    end

    local x = left_w + U(24)
    local pad_top, pad_bottom = U(34), U(6)     -- (at the top are the marks of the views)
    local quote = QuoteLayout.build{
        quote = text, title = title, author = author,
        show_attribution = (title or "") ~= "" or (author or "") ~= "",
        width = W - x, height = math.max(U(24), H - pad_top - pad_bottom), min_size = MIN_QUOTE, max_size = MAX_QUOTE,
        attr_scale = 0.8, min_attr_size = 10, attr_one_line = true,
        fonts = fontSet(), emphasis = QuoteLayout.EMPHASIS.bold, line_spacing = 1.0,
        fg = BLACK, accent = BLACK, muted = BLACK,
        align = "left", align_attribution = "left",
    }
    quote.overlap_offset = { x, pad_top }
    local rule = LineWidget:new{
        dimen = Geom:new{ w = math.max(1, U(1)), h = H - 2 * U(22) }, background = Blitbuffer.COLOR_GRAY,
    }
    rule.overlap_offset = { left_w + U(8), U(22) }
    return OverlapGroup:new{ dimen = Geom:new{ w = W, h = H }, left, rule, quote }
end

-- The time and the day beside it, for the top of Home in one line (home_strip.lua).
function HomeClock.line(now, max_w)
    local time = TextWidget:new{ text = LuminaClock.timeText(now), face = LuminaWidgets.titleFace(26) }
    local left = max_w and math.max(U(20), max_w - time:getSize().w - U(12)) or nil
    return HorizontalGroup:new{
        align = "center", time, HorizontalSpan:new{ width = U(12) },
        VerticalGroup:new{
            align = "left",
            TextWidget:new{ text = LuminaClock.expand("%A", now), face = LuminaWidgets.face(14), bold = true, max_width = left },
            TextWidget:new{ text = dateText(_("%B %e"), now), face = LuminaWidgets.secondaryFace(13), max_width = left },
        },
    }
end

function HomeClock.signature()
    return table.concat({
        LuminaFonts.signature(), tostring(LuminaPrefs.get("clock_quote") == true), tostring(LuminaClock.clock24()),
    }, "|")
end

-- Options (o): w, h (the size of the card), now (default: now), pad (the free space over and under it).
function HomeClock.build(o)
    -- (beside another card there is no room for the line from a book)
    local card = LuminaPrefs.get("clock_quote") == true and o.w >= U(420) and withQuote
        or Fresh.on() and function() return Fresh.clock(o) end
        or LuminaPrefs.choice("clock_look") == "analog" and withHands or plain
    return LuminaWidgets.fixed(o.w, o.h, card(o.w, o.h, o.now or os.time()))
end

return HomeClock
