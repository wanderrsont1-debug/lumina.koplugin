-- lumina/ui/home_next.lua — Lumina
-- The "Read next" card: a view of the top of Home (Settings > Home > Top of Home), off by default. The first book of the
-- reader's queue or, when it is empty, the next volume of a series, or a book that was not begun (data/home_picks.lua). A tap
-- opens it. Beside another card, the covers of the two books that come after it show behind its own.
--
--   HomeNext.pick(lib)                    lib: HomePicks.open(). { file, place, volume, seconds, after }, or nil when there is
--                                         none; after: the files of the two that come next
--   HomeNext.build{ w, h, clear, edge, pick }   the card; clear: what the marks of the views take over it
--   HomeNext.line(pick, h, w)             the one of the top of Home in one line

local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan  = require("ui/widget/horizontalspan")
local VerticalGroup   = require("ui/widget/verticalgroup")
local VerticalSpan    = require("ui/widget/verticalspan")
local logger          = require("logger")
local _               = require("lumina.i18n")
local HomePicks       = require("lumina.data.home_picks")
local ReadingTime     = require("lumina.data.reading_time")
local Rounded         = require("lumina.ui.rounded")
local Card            = require("lumina.ui.home_card")
local Kit             = require("lumina.ui.home_kit")

local U = Kit.U
local floor, max, min = math.floor, math.max, math.min

local BEHIND = 2      -- the covers behind the one of the book

local HomeNext = {}

function HomeNext.signature() return "" end      -- (home.lua keeps the pick, and knows when it is another)

function HomeNext.load() end

function HomeNext.pick(lib)
    local ok, list = pcall(function() return (HomePicks.queue(lib, 1 + BEHIND, 1)) end)
    if not ok then logger.warn("Lumina: the next book of Home failed:", tostring(list)) end
    local pick = ok and list[1] or nil
    if pick then
        pick.after = {}
        for i = 2, #list do pick.after[i - 1] = list[i].file end
    end
    return pick
end

local function about(file)
    local ok, meta = pcall(function() return require("lumina.ui.library_shelf").bookMeta(file) end)
    meta = ok and type(meta) == "table" and meta or {}
    return meta.title or file:match("([^/]+)%.[^%.]+$") or "", type(meta.authors) == "table" and table.concat(meta.authors, ", ") or nil, meta
end

-- The covers of a pile, the first one in front: { x, height } of each, in the lengths of Card.sheet.
local PILE = { { 13, 147 }, { 44, 126 }, { 73, 105 } }

local function half(o, title, meta)
    local s = Card.sheet(o)
    local n = s.n
    local files, x = { o.pick.file }, 0
    for _i, file in ipairs(o.pick.after or {}) do files[#files + 1] = file end
    for i = min(#files, #PILE), 1, -1 do
        local h = n(PILE[i][2])
        local w = floor(h / 1.5)
        local left, top = n(PILE[i][1]), floor((s.h - h) / 2)
        if i < #files then      -- (a line of the grey of the block between one cover and the one behind it)
            local gap = max(2, n(1.5))
            s:put(Rounded.wrap(Kit.edge(w + 2 * gap, h + 2 * gap, Kit.PANEL), 0), left - gap, top - gap)
        end
        s:put(Rounded.cover(files[i], w, h, { fill = true }), left, top)
        x = max(x, left + w)
    end
    x = x + n(14)
    local w = s.w - x - n(11)
    local down = (o.clear or 0) > 0 and n(9) or 0      -- (under the marks of the views)
    s:text(_("Read next"), 13, x, n(42) + down, { max_w = w })
    local volume = meta.series and meta.series_index and string.format(_("volume %s"), ("%g"):format(meta.series_index))
    local time = ReadingTime.text(o.pick.seconds)
    local top, foot = n(50) + down, s.h - n(22)
    local room = foot - (time and n(20) or 0) - (volume and n(20) or 0) - top
    local box = Card.title(title, { s:size(18), s:size(17), s:size(16), s:size(15), s:size(14) }, w, room, 0.26)
    s:put(box, x, top)
    if volume then s:text(volume, 13, x, top + box:getSize().h + n(14), { max_w = w }) end
    if time then s:text(time, 14, x, foot, { bold = true, max_w = w, sizes = { 13, 12 } }) end
    return s:done()
end

function HomeNext.build(o)
    local pick = o.pick
    local title, authors, meta = about(pick.file)
    if not Card.wide(o) then return half(o, title, meta) end
    local label, value
    if meta.series and meta.series_index then
        label, value = meta.series, string.format(_("volume %s"), ("%g"):format(meta.series_index))
    end
    local time = ReadingTime.text(pick.seconds)
    local clear = o.clear or 0
    local card = Card.book{
        w = o.w, h = o.h - clear, file = pick.file, title = title, authors = authors, label = label, value = value,
        left = _("Read next"), right = time and string.format(_("%s of reading"), time) or nil,
    }
    if clear == 0 then return card end
    return VerticalGroup:new{ align = "left", VerticalSpan:new{ width = clear }, card }
end

function HomeNext.line(pick, h, w)
    local title = about(pick.file)
    local ch = h - 2 * U(7)
    local row = HorizontalGroup:new{ align = "center", Rounded.cover(pick.file, math.floor(ch / 1.5), ch), HorizontalSpan:new{ width = U(12) } }
    row[3] = VerticalGroup:new{
        align = "left", Card.quiet(_("Read next"), 13), Kit.titleLine(title, { 18, 17, 16, 15 }, w - row[1]:getSize().w - U(12)),
    }
    row[4] = HorizontalSpan:new{ width = math.max(0, w - row:getSize().w) }
    row:resetLayout()
    return row
end

return HomeNext
