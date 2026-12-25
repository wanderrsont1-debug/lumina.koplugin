-- lumina/ui/home_year.lua — Lumina
-- The "Books of the year" card: a view of the top of Home (Settings > Home > Top of Home), off by default. The covers of the
-- books finished this year, and an empty place for each one that is missing for the goal (the one of the Goals screen).
--
--   Books in 2026          9 of 12
--   [ ][ ][ ][ ][ ][ ]
--   [ ][ ][ ][:][:][:]
--   3 books to go        1 in December
--
-- HomeYear.build{ w, h, pager_w } returns the widget; HomeYear.line(o) is the one of the top of Home in one line.

local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan  = require("ui/widget/horizontalspan")
local Blitbuffer      = require("ffi/blitbuffer")
local _               = require("lumina.i18n")
local LuminaPrefs     = require("lumina.data.prefs")
local LuminaWidgets   = require("lumina.ui.widgets")
local Rounded         = require("lumina.ui.rounded")
local Card            = require("lumina.ui.home_card")
local Kit             = require("lumina.ui.home_kit")

local U = Kit.U
local floor, max, min = math.floor, math.max, math.min

local LEAST = 24      -- dp: a narrower cover is not seen

local HomeYear = {}

HomeYear.signature = Kit.statsSignature

function HomeYear.load() end

-- { year, goal, files (the ones finished this year, the first one first), month (how many of them this month) }, or nil
local function year()
    local yr = require("lumina.ui.home_goal").booksThisYear()
    if not yr then return nil end
    local out = { year = yr.year, goal = yr.goal, files = {}, month = 0 }
    local list, now = yr.list, os.date("%Y-%m")
    for i = #list, 1, -1 do
        out.files[#out.files + 1] = list[i].file
        if os.date("%Y-%m", list[i].last) == now then out.month = out.month + 1 end
    end
    return out
end

-- How `n` covers are the biggest in w x h: how many across, and their size. (One row more has to be worth it: the fewer
-- there are, the better they fill the width.)
local function arrange(n, w, h, gap)
    local best
    for rows = 1, n do
        local across = math.ceil(n / rows)
        local cw = floor(min((w - (across - 1) * gap) / across, (h - (rows - 1) * gap) / rows / 1.5))
        if not best or cw > best.w * 1.1 then best = { across = across, rows = rows, w = cw } end
        if across == 1 then break end
    end
    best.h = floor(best.w * 1.5)
    return best
end

-- The name of this month as it goes inside a sentence.
local function monthName()
    local text = require("lumina.ui.home_clock").dateText(_("%B %e"))
    return text:gsub("%d+", ""):gsub("^%s*de%s+", ""):match("^%s*(.-)%s*$")
end

function HomeYear.build(o)
    local y = year()
    if not y then return Kit.message(o.w, o.h, _("Nothing to show yet.")) end
    local done = #y.files
    local p = Card.page(o)
    p:head(string.format(_("Books in %d"), y.year), string.format(_("%d of %d"), done, y.goal))
    local missing = y.goal - done
    p:foot(missing < 1 and _("Goal reached") or string.format(missing == 1 and _("%d book to go") or _("%d books to go"), missing),
        y.month > 0 and string.format(_("%d in %s"), y.month, monthName()) or nil)
    local top = p.top + U(3)
    local h = p.bottom - U(1) - top

    -- All of them, or the last ones when they would be too small: then with a few empty places at most.
    local n, gap = max(done, y.goal), U(7)
    local grid = arrange(n, p.w, h, gap)
    while grid.w < U(LEAST) and n > 1 do
        n = n - 1
        grid = arrange(n, p.w, h, gap)
    end
    local empty = min(max(0, missing), max(n - done, floor(n / 4)))
    local first = max(1, done - (n - empty) + 1)
    empty = min(max(0, missing), n - (done - first + 1))
    local shown = done - first + 1 + empty
    -- (the covers go from one side to the other, unless there are few of them)
    local across = min(grid.across, shown)
    local gx = across > 1 and min(U(40), (p.w - across * grid.w) / (across - 1)) or 0
    local rows = math.ceil(shown / grid.across)
    local y0 = top + (h - rows * grid.h - (rows - 1) * gap) / 2
    for i = 1, shown do
        local x, cy = (i - 1) % grid.across * (grid.w + gx), y0 + floor((i - 1) / grid.across) * (grid.h + gap)
        local file = y.files[first + i - 1]
        if file and i <= shown - empty then
            local cw, ch = LuminaWidgets.coverBox(file, grid.w, grid.h)
            p:put(Rounded.cover(file, grid.w, grid.h), x + max(0, grid.w - (cw or grid.w)) / 2, cy + max(0, grid.h - (ch or grid.h)))
        else
            p:picture(x, cy, grid.w, grid.h, function(ink)
                local line, r = max(2, U(1.5)), LuminaPrefs.cornerLook() == "off" and 0 or U(4)
                ink:rect(0, 0, ink.w, ink.h, Card.BAR, r)
                ink:rect(line, line, ink.w - 2 * line, ink.h - 2 * line, 0xEE, max(0, r - line))
            end)
        end
    end
    return p:done()
end

function HomeYear.line(_o)
    local y = year()
    return HorizontalGroup:new{
        align = "center", Kit.text(y and string.format(_("%d of %d"), #y.files, y.goal) or "—", 16, { bold = true }), HorizontalSpan:new{ width = U(8) },
        Kit.text(string.format(_("books in %d"), y and y.year or os.date("*t").year), 14, { secondary = true, color = Blitbuffer.Color8(0x44) }),
    }
end

return HomeYear
