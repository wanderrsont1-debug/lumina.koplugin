-- lumina/ui/home_week.lua — Lumina
-- The "Your week" card: a view of the top of Home (Settings > Home > Top of Home), off by default.
-- The last 7 days as rounded bars, today in black, with the daily goal as a dotted line; beside
-- them the time read, how much a day and the pages. The same numbers as the Week tab of the
-- statistics (ui/general_stats.lua), which a tap on the card opens. Settings > Home > Top of Home > Your
-- week can change the bars ("week_look"): "circles", one for each day, that close as the day comes to the
-- goal, or a "line" from day to day.
--
-- HomeWeek.build{ w, h, clear } returns the widget (w x h) and true when the pages are not counted
-- yet: that is a slow query, so the card is drawn without them and home.lua asks for them
-- (HomeWeek.load) once Home is on the screen.

local Blitbuffer    = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Geom          = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan  = require("ui/widget/verticalspan")
local Widget        = require("ui/widget/widget")
local _             = require("lumina.i18n")
local LuminaPrefs   = require("lumina.data.prefs")
local LuminaStats   = require("lumina.data.stats")
local Kit           = require("lumina.ui.home_kit")
local Fresh         = require("lumina.ui.home_fresh")

local U = Kit.U
local BLACK = Blitbuffer.COLOR_BLACK
local BAR   = Blitbuffer.Color8(0xAA)     -- the days before today
local EMPTY = Blitbuffer.Color8(0xC4)     -- the dot of a day without reading
local LINE  = Blitbuffer.Color8(0x55)     -- the line from day to day, and what is under it
local UNDER = Blitbuffer.Color8(0xD8)

local HomeWeek = {}

HomeWeek.signature = Kit.statsSignature

function HomeWeek.load() LuminaStats.general("week", true, 0) end

-- (plain: only the bars, without the line of the goal and the letters of the days)
local Bars = Widget:extend{ width = 0, height = 0, days = nil, goal = 0, plain = false }

function Bars:init()
    self.dimen = Geom:new{ w = self.width, h = self.height }
    self.labels = {}
    for i, d in ipairs(self.plain and {} or self.days) do
        self.labels[i] = d.current and Kit.text(d.label, 14, { bold = true }) or Kit.grey(d.label, 14)
    end
end

function Bars:getSize() return self.dimen end

function Bars:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    local n = #self.days
    local col = self.width / n
    local bar_w = math.min(U(24), math.floor(col * 0.62))
    local base = y + self.height - (self.plain and 0 or self.labels[1]:getSize().h + U(4))
    local room = base - y
    -- the goal is never at the very top, so its line does not look like the edge of the card
    -- (without the line, the best day is what the others are measured by)
    local max_v = self.plain and 1 or self.goal * 1.15
    for _i, d in ipairs(self.days) do max_v = math.max(max_v, d.seconds) end
    if not self.plain then Kit.dotted(bb, x, base - math.floor(room * self.goal / max_v), self.width) end
    for i, d in ipairs(self.days) do
        local cx = x + math.floor((i - 0.5) * col)
        local left = cx - math.floor(bar_w / 2)
        if d.seconds > 0 then
            local h = math.max(bar_w, math.floor(room * d.seconds / max_v))
            bb:paintRoundedRect(left, base - h, bar_w, h, d.current and BLACK or BAR, math.floor(bar_w / 2))
        else
            local dot = math.min(U(6), bar_w)
            bb:paintRoundedRect(cx - math.floor(dot / 2), base - dot, dot, dot, EMPTY, math.floor(dot / 2))
        end
        local label = self.labels[i]
        if label then
            label:paintTo(bb, cx - math.floor(label:getSize().w / 2), y + self.height - label:getSize().h)
        end
    end
end

function Bars:free()
    for _i, l in ipairs(self.labels or {}) do l:free() end
end

-- The same days as points joined by a line, with a light grey under it.
local Line = Bars:extend{}

function Line:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    local n, dot = #self.days, U(6)
    local base = y + self.height - self.labels[1]:getSize().h - U(7)
    local room = base - y - dot
    local max_v = self.goal * 1.15
    for _i, d in ipairs(self.days) do max_v = math.max(max_v, d.seconds) end
    local px, py = {}, {}
    for i, d in ipairs(self.days) do
        px[i] = x + math.floor((i - 0.5) * self.width / n)
        py[i] = base - math.floor(room * d.seconds / max_v)
    end
    -- one column of the screen at a time: what `paint` puts at the height of the line there
    local function along(paint)
        for i = 1, n - 1 do
            local slope = (py[i + 1] - py[i]) / (px[i + 1] - px[i])
            for cx = px[i], px[i + 1] - 1 do paint(cx, py[i] + slope * (cx - px[i]), slope) end
        end
    end
    along(function(cx, cy)
        cy = math.floor(cy + 0.5)
        if cy < base then bb:paintRect(cx, cy, 1, base - cy, UNDER) end
    end)
    Kit.dotted(bb, x, base - math.floor(room * self.goal / max_v), self.width)
    local thick = math.max(3, U(2.5))
    along(function(cx, cy, slope)
        local v = math.floor(thick * math.sqrt(1 + slope * slope) + 0.5)      -- (as thick when it is steep)
        bb:paintRect(cx, math.floor(cy - v / 2 + 0.5), 1, v, LINE)
    end)
    for i, d in ipairs(self.days) do
        local r = d.current and dot or U(4)
        bb:paintCircle(px[i], py[i], r + U(2), Kit.PANEL)
        bb:paintCircle(px[i], py[i], r, d.current and BLACK or LINE)
        local label = self.labels[i]
        label:paintTo(bb, px[i] - math.floor(label:getSize().w / 2), y + self.height - label:getSize().h)
    end
end

-- A circle for each day, at most `w` x `h` with the letters: a ring that closes as the day comes to the goal,
-- with its minutes inside where they fit, and full with a check once it is reached.
local function circles(days, goal, w, h)
    local col = math.floor(w / 7)
    local row = HorizontalGroup:new{ align = "top" }
    local size
    for i, d in ipairs(days) do
        local letter = d.current and Kit.text(d.label, 14, { bold = true }) or Kit.grey(d.label, 14)
        size = size or math.max(U(12), math.min(col - U(col < U(50) and 5 or 8), U(66), h - letter:getSize().h - U(3)))
        local circle
        if d.seconds >= goal then
            circle = Kit.pill(size, size, BLACK, Kit.icon("check", math.floor(size * 0.5), true))
        else
            local thick, inside = math.max(U(3), math.floor(size / 9)), nil
            if size >= U(34) then
                inside = Kit.fit(tostring(math.floor(d.seconds / 60 + 0.5)), { 17, 16, 15, 14, 13, 12 }, size - 2 * thick - U(4),
                    { bold = d.current, color = d.seconds <= 0 and Blitbuffer.COLOR_DARK_GRAY or nil })
            end
            circle = Kit.ring(size, thick, d.seconds / goal, inside)
        end
        local day = VerticalGroup:new{ align = "center", circle, VerticalSpan:new{ width = U(3) }, letter }
        row[i] = CenterContainer:new{ dimen = Geom:new{ w = col, h = day:getSize().h }, day }
    end
    return row
end

-- The circles from side to side, under one line of text. Only for a card that is wide and tall enough; on the
-- others they take the place of the bars.
local function circlesCard(o, wk, goal)
    local W, H = o.w, o.h
    local head = Kit.baseline(U(12), Kit.text(Kit.duration(wk.seconds), 26, { bold = true }),
        Kit.grey(_("Last 7 days") .. "  ·  " .. string.format(_("%s / day"), Kit.duration(wk.seconds / 7)), 15))
    local gap = U(8)
    return Kit.middle(H, VerticalGroup:new{
        align = "left", head, VerticalSpan:new{ width = gap }, circles(wk.buckets, goal, W, H - head:getSize().h - gap),
    })
end

local function goalSeconds() return (tonumber(LuminaPrefs.get("goal_daily_min")) or 30) * 60 end

-- The bars and the time read, for the top of Home in one line (home_strip.lua).
function HomeWeek.line(_h)
    local wk = LuminaStats.exists() and LuminaStats.general("week", nil, 0) or nil
    local row = HorizontalGroup:new{ align = "center" }
    if wk and wk.buckets and #wk.buckets > 0 then
        row[1] = Bars:new{ width = U(78), height = U(32), days = wk.buckets, goal = goalSeconds(), plain = true }
        row[2] = HorizontalSpan:new{ width = U(10) }
    end
    row[#row + 1] = Kit.text(Kit.duration(wk and wk.seconds), 14, { bold = true })
    return row
end

function HomeWeek.build(o)
    local wk = LuminaStats.exists() and LuminaStats.general("week", nil, 0) or nil
    if not (wk and wk.buckets and #wk.buckets > 0) then
        return Kit.message(o.w, o.h, _("Nothing to show yet."))
    end
    local look, goal = LuminaPrefs.choice("week_look"), goalSeconds()
    if Fresh.on() then return Fresh.week(o, wk, goal), wk.pending end
    if look == "circles" and o.w >= 2 * o.h and o.h >= U(130) then return circlesCard(o, wk, goal) end
    local card = Kit.split(o, function(w, h)
        if look == "circles" then return circles(wk.buckets, goal, w, h) end
        return (look == "line" and Line or Bars):new{ width = w, height = h, days = wk.buckets, goal = goal }
    end, function(w)
        local rows = {
            Kit.grey(_("Last 7 days"), 15, w),
            Kit.big(Kit.duration(wk.seconds), w),
            Kit.grey(string.format(_("%s / day"), Kit.duration(wk.seconds / 7)), 15, w),
        }
        if wk.pages then
            rows[#rows + 1] = Kit.grey(string.format(wk.pages == 1 and _("%d page") or _("%d pages"), wk.pages), 15, w)
        end
        return rows
    end)
    return card, wk.pending
end

return HomeWeek
