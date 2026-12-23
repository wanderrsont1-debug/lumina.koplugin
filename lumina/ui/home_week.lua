-- lumina/ui/home_week.lua — Lumina
-- The "Your week" card: a view of the top of Home (Settings > Home > Top of Home), off by default.
-- The last 7 days as rounded bars, today in black, with the daily goal as a dotted line; beside
-- them the time read, how much a day and the pages. The same numbers as the Week tab of the
-- statistics (ui/general_stats.lua), which a tap on the card opens.
--
-- HomeWeek.build{ w, h, clear } returns the widget (w x h) and true when the pages are not counted
-- yet: that is a slow query, so the card is drawn without them and home.lua asks for them
-- (HomeWeek.load) once Home is on the screen.

local Blitbuffer    = require("ffi/blitbuffer")
local Geom          = require("ui/geometry")
local Widget        = require("ui/widget/widget")
local _             = require("lumina.i18n")
local LuminaPrefs   = require("lumina.data.prefs")
local LuminaStats   = require("lumina.data.stats")
local Kit           = require("lumina.ui.home_kit")

local U = Kit.U
local BLACK = Blitbuffer.COLOR_BLACK
local BAR   = Blitbuffer.Color8(0xAA)     -- the days before today
local EMPTY = Blitbuffer.Color8(0xC4)     -- the dot of a day without reading, the line of the goal

local HomeWeek = {}

HomeWeek.signature = Kit.statsSignature

function HomeWeek.load() LuminaStats.general("week", true, 0) end

local Bars = Widget:extend{ width = 0, height = 0, days = nil, goal = 0 }

function Bars:init()
    self.dimen = Geom:new{ w = self.width, h = self.height }
    self.labels = {}
    for i, d in ipairs(self.days) do
        self.labels[i] = d.current and Kit.text(d.label, 14, { bold = true }) or Kit.grey(d.label, 14)
    end
end

function Bars:getSize() return self.dimen end

function Bars:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    local n = #self.days
    local col = self.width / n
    local bar_w = math.min(U(24), math.floor(col * 0.62))
    local base = y + self.height - self.labels[1]:getSize().h - U(4)
    local room = base - y
    -- the goal is never at the very top, so its line does not look like the edge of the card
    local max_v = self.goal * 1.15
    for _i, d in ipairs(self.days) do max_v = math.max(max_v, d.seconds) end
    local goal_y = base - math.floor(room * self.goal / max_v)
    local dash = U(3)
    for dx = 0, self.width - dash, 2 * dash do
        bb:paintRect(x + dx, goal_y, dash, math.max(2, U(1)), Blitbuffer.COLOR_DARK_GRAY)
    end
    for i, d in ipairs(self.days) do
        local cx = x + math.floor((i - 0.5) * col)
        local left = cx - math.floor(bar_w / 2)
        if d.seconds > 0 then
            local h = math.max(bar_w, math.floor(room * d.seconds / max_v))
            bb:paintRoundedRect(left, base - h, bar_w, h, d.current and BLACK or BAR, math.floor(bar_w / 2))
        else
            local dot = U(6)
            bb:paintRoundedRect(cx - math.floor(dot / 2), base - dot, dot, dot, EMPTY, math.floor(dot / 2))
        end
        local label = self.labels[i]
        label:paintTo(bb, cx - math.floor(label:getSize().w / 2), y + self.height - label:getSize().h)
    end
end

function Bars:free()
    for _i, l in ipairs(self.labels or {}) do l:free() end
end

function HomeWeek.build(o)
    local wk = LuminaStats.exists() and LuminaStats.general("week", nil, 0) or nil
    if not (wk and wk.buckets and #wk.buckets > 0) then
        return Kit.message(o.w, o.h, _("Nothing to show yet."))
    end
    local card = Kit.split(o, function(w, h)
        return Bars:new{
            width = w, height = h, days = wk.buckets,
            goal = (tonumber(LuminaPrefs.get("goal_daily_min")) or 30) * 60,
        }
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
