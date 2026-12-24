-- lumina/ui/home_goal.lua — Lumina
-- The "Daily goal" card: a view of the top of Home (Settings > Home > Top of Home), off by default.
-- It is the Daily goal card of the Goals screen of the statistics (ui/general_stats.lua) made to fit
-- the top of Home, with the reading streak added. It takes the whole height of the top of Home (the
-- same as the other views), but what it draws is small: a ring, the numbers beside it and the streak at
-- the right. Under the numbers, quiet, the books finished this year against the yearly goal, as one
-- more small grey row. Everything beside the ring is packed close together and centred on it:
--
--      ( ring )  Daily goal                         [flame] 12 days
--      ( 83%  )  25 min of 30 min                   Current streak
--      (      )  5 min to go
--                Books in 2026  ·  3 of 12
--
-- The ring and the numbers are today against the goal (Settings > Goals, or by tapping a card of the
-- Goals screen); at the right the days in a row with reading (0 when there are none). The books row
-- is the second card of the Goals screen (books finished this year, yearly goal) made small; it is left
-- out when the statistics have no figure for it, or when the card is too short for it.
-- The marks of the top of Home views are painted over its top right corner by home.lua; the streak is
-- centred in the height of the block, well under them. Tapping the card opens the Goals screen of the
-- statistics (home.lua).
--
-- On a card that is not wide (two of them side by side) there is the ring and, beside it, the goal over the
-- streak. HomeGoal.line(h) is the ring and "13 of 30 min", for the top of Home in one line (home_strip.lua).
--
-- HomeGoal.build{ w, h, clear } returns the widget (w x h).

local Blitbuffer      = require("ffi/blitbuffer")
local Geom            = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan  = require("ui/widget/horizontalspan")
local LeftContainer   = require("ui/widget/container/leftcontainer")
local OverlapGroup    = require("ui/widget/overlapgroup")
local RightContainer  = require("ui/widget/container/rightcontainer")
local VerticalGroup   = require("ui/widget/verticalgroup")
local VerticalSpan    = require("ui/widget/verticalspan")
local logger          = require("logger")
local _               = require("lumina.i18n")
local LuminaPrefs     = require("lumina.data.prefs")
local LuminaStats     = require("lumina.data.stats")
local LuminaWidgets   = require("lumina.ui.widgets")
local OptionSheet     = require("lumina.ui.option_sheet")
local Kit             = require("lumina.ui.home_kit")

local BLACK = Blitbuffer.COLOR_BLACK

local HomeGoal = {}

local U, grey, fitText, durationText, daysText, messageCard =
    Kit.U, Kit.grey, Kit.fit, Kit.duration, Kit.days, Kit.message
local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

-- ── The card ──

HomeGoal.signature = Kit.statsSignature

-- The books of the year are kept while nothing they depend on changes (the signature above) and for two
-- minutes at most: finding the books marked as finished goes over the whole library, which is too much to
-- do on every build of Home. Home drops it (HomeGoal.invalidate) when it comes back from a book or its
-- details, where the status of a book may have been changed.
local books_memo

function HomeGoal.invalidate() books_memo = nil end

-- The books finished this year and the yearly goal, or nil when the statistics have no figure for them
-- (the same numbers as the second card of the Goals screen).
local function booksThisYear()
    local sig = HomeGoal.signature()
    if books_memo and books_memo.sig == sig and os.time() - books_memo.t < 120 then
        return books_memo.value
    end
    local ok, res = pcall(function()
        if not LuminaStats.exists() then return nil end
        local yr = LuminaStats.general("year", nil, 0)
        if not yr or yr.finished == nil then return nil end
        local goal = tonumber(LuminaPrefs.get("goal_year_books")) or 12
        if goal < 1 then goal = 12 end
        return {
            done = math.max(0, tonumber(yr.finished) or 0),
            goal = goal,
            year = tonumber(yr.year) or os.date("*t").year,
        }
    end)
    if ok and res then
        books_memo = { sig = sig, t = os.time(), value = res }
        return res
    end
    return nil
end

-- The streak: the flame beside the days in bold (so the block is short and stays under the marks of the
-- top of Home) and a small grey caption under them.
local function streakBlock(days, max_w)
    local icon_sz = U(24)
    local icon = OptionSheet.iconWidget("flame", icon_sz, BLACK)
    local num = fitText(daysText(days), { 26, 24, 22, 20, 18, 16, 14 }, math.max(U(30), max_w - icon_sz - U(4)), { bold = true })
    local cap = grey(_("Current streak"), 14, max_w)
    return VerticalGroup:new{
        align = "center",
        HorizontalGroup:new{ align = "center", icon, HorizontalSpan:new{ width = U(4) }, num },
        VerticalSpan:new{ width = U(1) },
        cap,
    }
end

-- The column beside the ring: "Daily goal", today of the goal and what is left, close together; under
-- them, when `books` is given, the books of the year as one small grey row ("Books in 2026  ·  3 of 12").
local function rightColumn(text_w, today_s, goal_s, books)
    local note = today_s >= goal_s and _("Goal reached")
        or string.format(_("%s to go"), durationText(goal_s - today_s))
    local col = VerticalGroup:new{
        align = "left",
        grey(_("Daily goal"), 15, math.max(U(40), text_w)),
        VerticalSpan:new{ width = U(1) },
        fitText(string.format(_("%s of %s"), durationText(today_s), durationText(goal_s)),
            { 26, 24, 22, 20, 18, 16, 14 }, text_w, { bold = true }),
        VerticalSpan:new{ width = U(1) },
        grey(note, 15, text_w),
    }
    if books then
        col[#col + 1] = VerticalSpan:new{ width = U(4) }
        col[#col + 1] = grey(string.format(_("Books in %d"), books.year) .. "  ·  "
            .. string.format(_("%s of %s"), books.done, books.goal), 14, text_w)
    end
    return col
end

-- What was read today, the goal (both in seconds) and how much of it that is.
local function today(wk)
    local goal_s = (tonumber(LuminaPrefs.get("goal_daily_min")) or 30) * 60
    local today_s = 0
    for _i, b in ipairs(wk and wk.buckets or {}) do
        if b.current then today_s = b.seconds end
    end
    return today_s, goal_s, math.min(1, today_s / goal_s)
end

local function currentStreak()
    local st = LuminaStats.streaks()
    return st and tonumber(st.current) or 0
end

local function percentOf(frac) return math.floor(frac * 100 + 0.5) .. "%" end

-- The card when it is not wide.
local function narrow(o, wk)
    local W, H, clear = o.w, o.h, o.clear or 0
    local today_s, goal_s, frac = today(wk)
    local size = clamp(math.min(H - 2 * clear, math.floor(W * 0.42)), U(44), U(120))
    local thick = math.max(U(5), math.floor(size / 9))
    local pct = fitText(percentOf(frac), { 22, 20, 18, 16, 14, 12 }, size - 2 * thick - U(6), { bold = true })
    local w = W - size - U(16)
    local flame, days = U(18), currentStreak()
    -- "7 days in a row", or only "7 days" where there is no room for it
    local streak
    for size = 14, 12, -1 do
        if streak then streak:free() end
        streak = Kit.text(string.format(days == 1 and _("%d day") or _("%d days in a row"), days), size, { bold = true })
        if streak:getSize().w <= w - flame - U(4) then break end
    end
    if streak:getSize().w > w - flame - U(4) then
        streak:free()
        streak = fitText(daysText(days), { 16, 15, 14, 13 }, w - flame - U(4), { bold = true })
    end
    local col = VerticalGroup:new{
        align = "left",
        grey(_("Daily goal"), 14, w),
        VerticalSpan:new{ width = U(1) },
        fitText(durationText(today_s), { 26, 24, 22, 20, 18, 16 }, w, { bold = true }),
        grey(string.format(_("of %s"), durationText(goal_s)), 14, w),
        VerticalSpan:new{ width = U(9) },
        HorizontalGroup:new{
            align = "center", Kit.icon("flame", flame), HorizontalSpan:new{ width = U(4) }, streak,
        },
    }
    return LuminaWidgets.fixed(W, H, HorizontalGroup:new{
        align = "top",
        Kit.middle(H, Kit.ring(size, thick, frac, pct)), HorizontalSpan:new{ width = U(16) }, Kit.middle(H, col),
    })
end

function HomeGoal.line(_h)
    local ok, wk = pcall(function() return LuminaStats.exists() and LuminaStats.general("week", nil, 0) or nil end)
    local today_s, goal_s, frac = today(ok and wk or nil)
    return HorizontalGroup:new{
        align = "center", Kit.ring(U(30), U(5), frac), HorizontalSpan:new{ width = U(8) },
        Kit.text(string.format(_("%d of %d min"), math.floor(today_s / 60 + 0.5), math.floor(goal_s / 60 + 0.5)), 14),
    }
end

-- The ring, the numbers, the streak and the books of the year, centred in a `W` x `area_h` area.
local function statsArea(W, area_h, wk, books)
    local streak = currentStreak()
    local today_s, goal_s, frac = today(wk)

    -- a medium ring: what the card has, never wider than 37% of it and never bigger than 158 dp
    local ring_size = clamp(math.min(area_h - U(4), math.floor(W * 0.37)), U(44), U(158))
    local thick = math.max(U(5), math.floor(ring_size / 9))
    local pct = fitText(percentOf(frac), { 26, 24, 22, 20, 18, 16, 14, 12 },
        ring_size - 2 * thick - U(6), { bold = true })
    local ring_box = Kit.ring(ring_size, thick, frac, pct)

    local streak_t = streakBlock(streak, U(110))
    local streak_w = streak_t:getSize().w
    local text_gap = U(18)   -- between the ring and the texts beside it
    local right_w = W - ring_size - text_gap
    local text_w = math.max(U(80), right_w - streak_w - U(22))

    -- the column with the books of the year; when it does not fit the card, without the books row
    local right = rightColumn(text_w, today_s, goal_s, books)
    if books and right:getSize().h > area_h - U(4) then
        pcall(function() right:free() end)
        right = rightColumn(text_w, today_s, goal_s, nil)
    end

    -- the block is as tall as the ring or the column, whichever is taller; the ring is centred in it
    local block_h = math.max(ring_size, right:getSize().h)
    local top = OverlapGroup:new{
        dimen = Geom:new{ w = W, h = block_h },
        LeftContainer:new{ dimen = Geom:new{ w = W, h = block_h }, ring_box },
        LeftContainer:new{
            dimen = Geom:new{ w = W, h = block_h },
            HorizontalGroup:new{
                align = "center",
                HorizontalSpan:new{ width = ring_size + text_gap },
                right,
            },
        },
        RightContainer:new{
            dimen = Geom:new{ w = W, h = block_h },
            -- the streak at the right edge, a little in from it, level with the ring
            HorizontalGroup:new{ align = "center", streak_t, HorizontalSpan:new{ width = U(8) } },
        },
    }
    -- what is left over is shared above and below the block
    local above = math.floor(math.max(0, area_h - block_h) / 2)
    return LuminaWidgets.fixed(W, area_h, VerticalGroup:new{
        align = "left",
        VerticalSpan:new{ width = above },
        top,
    })
end

function HomeGoal.build(o)
    local W, H = o.w, o.h
    local ok, card = pcall(function()
        local wk = LuminaStats.exists() and LuminaStats.general("week", nil, 0) or nil
        if not wk or not wk.buckets or #wk.buckets == 0 then
            return messageCard(W, H, _("Nothing to show yet."))
        end
        if W < U(420) then return narrow(o, wk) end
        return LuminaWidgets.fixed(W, H, statsArea(W, H, wk, booksThisYear()))
    end)
    if ok and card then return card end
    logger.warn("Lumina: the Daily goal card of Home failed:", tostring(card))
    return messageCard(W, H, _("Nothing to show yet."))
end

return HomeGoal
