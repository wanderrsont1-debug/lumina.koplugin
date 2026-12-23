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
--   Kit.split(o, chart, rows)      a drawing at the left and a column of texts beside it
--   Kit.statsSignature()           changes when the numbers of a card may have

local CenterContainer = require("ui/widget/container/centercontainer")
local Device          = require("device")
local Geom            = require("ui/geometry")
local OverlapGroup    = require("ui/widget/overlapgroup")
local TextWidget      = require("ui/widget/textwidget")
local VerticalGroup   = require("ui/widget/verticalgroup")
local VerticalSpan    = require("ui/widget/verticalspan")
local lfs             = require("libs/libkoreader-lfs")
local _               = require("lumina.i18n")
local LuminaPrefs     = require("lumina.data.prefs")
local LuminaWidgets   = require("lumina.ui.widgets")

local Screen = Device.screen

local Kit = {}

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
function Kit.duration(seconds)
    seconds = math.floor((tonumber(seconds) or 0) + 0.5)
    if seconds <= 0 then return string.format(_("%d min"), 0) end
    if seconds < 60 then return _("< 1 min") end
    local h = math.floor(seconds / 3600)
    local m = math.floor((seconds % 3600) / 60 + 0.5)
    if m == 60 then h, m = h + 1, 0 end
    if h == 0 then return string.format(_("%d min"), m) end
    if m == 0 then return string.format(_("%d h"), h) end
    return string.format(_("%d h %d min"), h, m)
end

function Kit.days(n)
    return string.format(n == 1 and _("%d day") or _("%d days"), n)
end

function Kit.big(str, max_w)
    return Kit.fit(str, { 28, 26, 24, 22, 20, 18, 16, 14 }, max_w, { bold = true })
end

-- The card with only a message in the middle (no reading statistics yet, or an error).
function Kit.message(w, h, message)
    local t = Kit.grey(message, 14, w - 2 * U(24))
    return CenterContainer:new{ dimen = Geom:new{ w = w, h = h }, t }
end

-- A drawing at the left, 62% of the card, and beside it a column of texts, both centred.
--   o            { w, h, clear }: `clear` is what the marks of the views take at the top right
--   chart(w, h)  the drawing, at most this big
--   rows(w)      the texts, the most important first: the last ones go when they do not fit
-- (chart is called first: rows can say what it found.)
function Kit.split(o, chart, rows)
    local W, H = o.w, o.h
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
