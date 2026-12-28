-- lumina/ui/home_strip.lua — Lumina
-- The top of Home in one line (Settings > Home > Top of Home > Format): the first two views that are on, short,
-- so the shelves have almost the whole screen.
--
--   [cover] Title    42%  |  (ring) 13 of 30 min   ( play )
--           [==---]
--
-- Each view has its own short form, line(), in its file. The book and the highlight take the width the others
-- leave (and the one to read next and the series too); two views that are neither are each in the middle of their half. The
-- play button is there with the book.
--
-- HomeStrip.build{ w, h, modes, book, highlight, file, next, series, now } returns the widget (w x h), the zones for home.lua's taps
-- ({ mode, x, w }, from the left edge of the strip) and, when the clock is there, { x, w, holder }: where it is
-- and the widget whose only child home.lua changes every minute.

local Blitbuffer      = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Geom            = require("ui/geometry")
local LineWidget      = require("ui/widget/linewidget")
local OverlapGroup    = require("ui/widget/overlapgroup")
local logger          = require("logger")
local LuminaWidgets   = require("lumina.ui.widgets")
local Kit             = require("lumina.ui.home_kit")

local U = Kit.U
local FILLS = { current = true, quote = true, next = true, series = true }   -- as wide as it can

local HomeStrip = {}

local function short(mode, o, w)
    if mode == "current" then return require("lumina.ui.home_book").line(o.book, w, o.h, #o.modes == 1) end
    if mode == "quote" then return require("lumina.ui.home_quote").line(w, o.h, o.highlight) end
    if mode == "clock" then return require("lumina.ui.home_clock").line(o.now, w) end
    if mode == "next" or mode == "series" then return require("lumina.ui.home_" .. mode).line(o[mode], o.h, w) end
    if mode == "finish" then return require("lumina.ui.home_finish").line(o) end
    return require("lumina.ui.home_" .. mode).line(o.h)
end

-- A view that fails leaves its place empty instead of taking Home with it.
local function piece(mode, o, w)
    local ok, widget = pcall(short, mode, o, w)
    if ok and widget then return widget end
    logger.warn("Lumina: the", mode, "view of Home failed in one line:", tostring(widget))
    return Kit.text("", 14)
end

function HomeStrip.build(o)
    local pad, gap = U(12), U(14)
    local n = #o.modes
    local play = o.book and U(40) or 0
    local room = o.w - 2 * pad - (n - 1) * (2 * gap + U(1)) - (play > 0 and play + U(16) - U(1) or 0)

    -- the ones that are as wide as what they say, then the ones that fill
    local widths, widgets, fills, left = {}, {}, 0, room
    for i, mode in ipairs(o.modes) do
        if FILLS[mode] then
            fills = fills + 1
        else
            widgets[i] = piece(mode, o, nil)
            widths[i] = widgets[i]:getSize().w
            left = left - widths[i]
        end
    end
    for i, mode in ipairs(o.modes) do
        if FILLS[mode] then
            widths[i] = math.max(U(40), math.floor(left / fills))
            widgets[i] = piece(mode, o, widths[i])
        elseif fills == 0 then
            widths[i] = math.floor(room / n)
        end
    end

    local out = OverlapGroup:new{ dimen = Geom:new{ w = o.w, h = o.h } }
    local zones, clock = {}, nil
    local x = pad
    for i, mode in ipairs(o.modes) do
        local w = widths[i]
        local spot = LuminaWidgets.fixed(w, o.h, CenterContainer:new{ dimen = Geom:new{ w = w, h = o.h }, widgets[i] })
        spot.overlap_offset = { x, 0 }
        out[#out + 1] = spot
        if mode == "clock" then clock = { x = x, w = w, holder = spot[1] } end
        local from = (i == 1) and 0 or x - gap
        local to = (i == n) and o.w or x + w + gap
        zones[i] = { mode = mode, x = from, w = to - from }
        x = x + w
        if i < n then
            local rule = LineWidget:new{ dimen = Geom:new{ w = U(1), h = U(28) }, background = Blitbuffer.COLOR_GRAY }
            rule.overlap_offset = { x + gap, math.floor((o.h - U(28)) / 2) }
            out[#out + 1] = rule
            x = x + 2 * gap + U(1)
        end
    end
    if play > 0 then
        local button = Kit.pill(play, play, Blitbuffer.COLOR_BLACK, Kit.icon("play", U(17), true))
        local bx = o.w - pad - play
        button.overlap_offset = { bx, math.floor((o.h - play) / 2) }
        out[#out + 1] = button
        -- the button is asked first; what is beside it ends where it starts
        for _i, z in ipairs(zones) do z.w = math.min(z.w, bx - U(8) - z.x) end
        table.insert(zones, 1, { mode = "current", x = bx - U(8), w = o.w - bx + U(8) })
    end
    return out, zones, clock
end

return HomeStrip
