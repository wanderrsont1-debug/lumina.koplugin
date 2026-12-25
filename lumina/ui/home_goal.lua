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
-- streak. Settings > Home > Top of Home > Daily goal can put something else in the place of the ring
-- ("goal_look"), with the same numbers: a "bar" from side to side, or the "number" of minutes, very big.
--
-- HomeGoal.line(h) is the ring and "13 of 30 min", for the top of Home in one line (home_strip.lua).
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
local Fresh           = require("lumina.ui.home_fresh")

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
            list = yr.finished_books or {},      -- { md5, file, last }, the last one first
        }
    end)
    if ok and res then
        books_memo = { sig = sig, t = os.time(), value = res }
        return res
    end
    return nil
end

HomeGoal.booksThisYear = booksThisYear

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

-- The number of days in a row beside the flame. `long`: with the words, "7 days in a row".
local function flameDays(days, size, max_w, long)
    local icon = U(size + 4)
    local room = max_w - icon - U(4)
    local text
    if long and days ~= 1 then
        text = Kit.text(string.format(_("%d days in a row"), days), size, { bold = true })
        if text:getSize().w > room then
            text:free()
            text = nil
        end
    end
    return HorizontalGroup:new{
        align = "center", Kit.icon("flame", icon), HorizontalSpan:new{ width = U(4) },
        text or fitText(daysText(days), { size, 16, 15, 14, 13 }, room, { bold = true }),
    }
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

-- "5 min to go", or that the goal was reached.
local function noteText(today_s, goal_s)
    return today_s >= goal_s and _("Goal reached") or string.format(_("%s to go"), durationText(goal_s - today_s))
end

local function booksText(books, max_w)
    return grey(string.format(_("Books in %d"), books.year) .. "  ·  "
        .. string.format(_("%s of %s"), books.done, books.goal), 15, max_w)
end

-- ── The goal as a bar ──

-- What `make` gives for the first of `tries` that is not taller than `h`; the last one when none is.
local function firstThatFits(h, tries, make)
    for i, try in ipairs(tries) do
        local col = make(try[1], try[2], try[3], try[4])
        if i == #tries or col:getSize().h <= h then return col end
        col:free()
    end
end

-- The texts over and under a bar as wide as the card. Where all of it is too tall, the title and the books of
-- the year go, and the streak takes their place (so the marks of the views have the top right corner).
local function barCard(o, wk)
    local W, H = o.w, o.h
    local today_s, goal_s, frac = today(wk)
    local days = currentStreak()

    local function make(big, bar_h, gap, whole)
        local pct = Kit.text(percentOf(frac), 20, { bold = true })
        local streak = flameDays(days, whole and 18 or 15, math.floor(W * 0.4), true)
        local note = grey(noteText(today_s, goal_s), 15, math.floor(W * 0.5))
        local room = W - (whole and streak:getSize().w or U(70)) - U(16)
        local numbers = fitText(string.format(_("%s of %s"), durationText(today_s), durationText(goal_s)),
            { big, big - 2, big - 4, big - 6, big - 8, 16, 14 }, room, { bold = true })
        local col = VerticalGroup:new{ align = "left" }
        if whole then col[1] = grey(_("Daily goal"), 15, W - U(90)) end
        col[#col + 1] = whole and Kit.ends(W, numbers, streak) or numbers
        col[#col + 1] = VerticalSpan:new{ width = gap }
        col[#col + 1] = Kit.ends(W, Kit.bar(W - pct:getSize().w - U(14), bar_h, frac), pct)
        col[#col + 1] = VerticalSpan:new{ width = gap }
        if whole then
            local books = booksThisYear()
            col[#col + 1] = Kit.ends(W, note, books and booksText(books, math.floor(W * 0.48)))
        else
            col[#col + 1] = Kit.ends(W, note, streak)
        end
        return col
    end

    return Kit.middle(H, firstThatFits(H, {
        H > U(230) and { 36, U(26), U(20), true } or { 28, U(18), U(11), true },
        { 24, U(14), U(5), false }, { 22, U(12), U(2), false }, { 18, U(8), U(1), false },
    }, make))
end

local function narrowBar(o, wk)
    local W, H = o.w, o.h
    local today_s, goal_s, frac = today(wk)
    local function make(big, gap)
        local b = grey(string.format(_("of %s"), durationText(goal_s)), 15, math.floor(W * 0.5))
        local a = fitText(durationText(today_s), { big, big - 2, big - 4, big - 6, big - 8, 14 }, W - b:getSize().w - U(6), { bold = true })
        local pct = Kit.text(percentOf(frac), 15, { bold = true })
        return VerticalGroup:new{
            align = "left", grey(_("Daily goal"), 14, W), Kit.baseline(U(6), a, b),
            VerticalSpan:new{ width = gap }, Kit.bar(W, U(14), frac), VerticalSpan:new{ width = gap },
            Kit.ends(W, pct, flameDays(currentStreak(), 15, W - pct:getSize().w - U(10), true)),
        }
    end
    return Kit.middle(H, firstThatFits(H, { { 28, U(12) }, { 24, U(6) }, { 20, U(2) } }, make))
end

-- ── The goal as a number ──

-- "%d min" without its number: the unit alone, in the language in use.
local function unitOf(format) return (format:gsub("%s*%%d%s*", "")) end

-- What was read today with very big digits and small units, and the height of the digits: "25 min", and from
-- 100 minutes on "1 h 40 min".
local function bigTime(seconds, size)
    local total = math.floor(seconds / 60 + 0.5)
    local pieces
    if total < 100 then
        pieces = { seconds > 0 and total == 0 and "<1" or tostring(total), unitOf(_("%d min")) }
    else
        pieces = { tostring(math.floor(total / 60)), unitOf(_("%d h")) }
        if total % 60 > 0 then
            pieces[3], pieces[4] = tostring(total % 60), unitOf(_("%d min"))
        end
    end
    local row, digits = HorizontalGroup:new{ align = "top" }, nil
    for i = 1, #pieces, 2 do
        digits = Kit.text(pieces[i], size, { bold = true })
        if i > 1 then row[#row + 1] = HorizontalSpan:new{ width = U(size * 0.12) } end
        row[#row + 1] = Kit.baseline(U(size * 0.07), digits, Kit.text(pieces[i + 1], math.max(14, math.floor(size * 0.27)), { bold = true }))
    end
    return row, digits:getBaseline(), math.floor(digits.face.size * 0.72)
end

-- The number with `under` below it, as one block centred in the height, from `x`. Its size is the first of
-- `sizes` that fits `w`. Returns the two widgets, and where the block starts and ends.
local function numberBlock(seconds, sizes, w, H, under)
    local under_h = under:getSize().h
    local row, base, cap, gap
    for i, size in ipairs(sizes) do
        if row then row:free() end
        row, base, cap = bigTime(seconds, size)
        gap = math.floor(cap * 0.18) + U(1)
        if i == #sizes or (row:getSize().w <= w and cap + gap + under_h <= H * 0.92) then break end
    end
    local total = cap + gap + under_h
    local y = math.floor((H - total) / 2)
    -- (a big digit starts a little inside its box: without that the number looks pushed to the right)
    row.overlap_offset = { -math.floor(cap * 0.07), y - (base - cap) }
    under.overlap_offset = { 0, y + cap + gap }
    return row, under, y, total
end

local function numberCard(o, wk)
    local W, H, clear = o.w, o.h, o.clear or 0
    local today_s, goal_s = today(wk)
    local days = currentStreak()
    local x = math.floor(W * 0.58)
    local sizes = { 112, 100, 88, 76, 64, 54, 46, 38 }
    if H > U(230) then table.insert(sizes, 1, 136) end
    local number, under, y, total = numberBlock(today_s, sizes, x - U(40), H,
        grey(_("Daily goal") .. ": " .. durationText(goal_s), 16, x - U(40)))

    -- beside it, what fits: the streak, what is left, the books of the year
    local w = W - x
    local function make(caption, books)
        local col = VerticalGroup:new{ align = "left", flameDays(days, caption and 24 or 18, w, not caption) }
        if caption then col[2] = grey(_("Current streak"), 15, w) end
        col[#col + 1] = VerticalSpan:new{ width = U(caption and 12 or 6) }
        col[#col + 1] = fitText(noteText(today_s, goal_s), { 18, 17, 16, 15, 14 }, w, { bold = true })
        if books then col[#col + 1] = booksText(books, w) end
        return col
    end
    local books, room = booksThisYear(), H - clear
    local col = make(true, books)
    if col:getSize().h > room then
        col:free()
        col = make(false, books)
    end
    if books and col:getSize().h > room then
        col:free()
        col = make(false, nil)
    end
    local col_h = col:getSize().h
    col.overlap_offset = { x, math.max(math.min(clear, H - col_h), math.floor((H - col_h) / 2)) }
    local line = Kit.pill(math.max(2, U(1)), total, Kit.TRACK)
    line.overlap_offset = { x - U(28), y }
    return OverlapGroup:new{ dimen = Geom:new{ w = W, h = H }, number, under, line, col }
end

local function narrowNumber(o, wk)
    local W, H = o.w, o.h
    local today_s, goal_s = today(wk)
    local goal, note = string.format(_("of %s"), durationText(goal_s)), noteText(today_s, goal_s)
    local text = grey(goal .. "  ·  " .. note:gsub("^%u", string.lower), 14)
    if text:getSize().w > W then
        text:free()
        text = grey(goal, 14, W)
    end
    local number, under = numberBlock(today_s, { 74, 66, 58, 50, 42, 36, 30 }, W, H, VerticalGroup:new{
        align = "left", text, VerticalSpan:new{ width = U(5) }, flameDays(currentStreak(), 15, W, true),
    })
    return OverlapGroup:new{ dimen = Geom:new{ w = W, h = H }, number, under }
end

-- The card of each look: when it is wide, and when it is not.
local LOOKS = { bar = { barCard, narrowBar }, number = { numberCard, narrowNumber } }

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
        if Fresh.on() then
            local seconds, goal = today(wk)
            return Fresh.goal(o, { seconds = seconds, goal = goal, streak = currentStreak(), books = booksThisYear() })
        end
        local look, wide = LOOKS[LuminaPrefs.choice("goal_look")], W >= U(420)
        if look then return LuminaWidgets.fixed(W, H, look[wide and 1 or 2](o, wk)) end
        if not wide then return narrow(o, wk) end
        return LuminaWidgets.fixed(W, H, statsArea(W, H, wk, booksThisYear()))
    end)
    if ok and card then return card end
    logger.warn("Lumina: the Daily goal card of Home failed:", tostring(card))
    return messageCard(W, H, _("Nothing to show yet."))
end

return HomeGoal
