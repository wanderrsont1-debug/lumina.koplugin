-- lumina/ui/home_next.lua — Lumina
-- The "Read next" card: a view of the top of Home (Settings > Home > Top of Home), off by default. The first book of the
-- reader's queue or, when it is empty, the next volume of a series, or a book that was not begun (data/home_picks.lua). A tap
-- opens it.
--
--   HomeNext.pick()                       { file, place, volume, seconds }, or nil when there is none
--   HomeNext.build{ w, h, clear, pick }   the card; clear: what the marks of the views take over it
--   HomeNext.line(o, w)                   the one of the top of Home in one line; o.pick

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

local HomeNext = {}

function HomeNext.signature() return "" end      -- (home.lua keeps the pick, and knows when it is another)

function HomeNext.load() end

function HomeNext.pick()
    local ok, list = pcall(function() return (HomePicks.queue(HomePicks.open(), 1)) end)
    if not ok then logger.warn("Lumina: the next book of Home failed:", tostring(list)) end
    return ok and list[1] or nil
end

local function about(file)
    local ok, meta = pcall(function() return require("lumina.ui.library_shelf").bookMeta(file) end)
    meta = ok and type(meta) == "table" and meta or {}
    return meta.title or file:match("([^/]+)%.[^%.]+$") or "", type(meta.authors) == "table" and table.concat(meta.authors, ", ") or nil, meta
end

function HomeNext.build(o)
    local pick = o.pick
    local title, authors, meta = about(pick.file)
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

function HomeNext.line(o, w)
    local title = about(o.pick.file)
    local ch = o.h - 2 * U(7)
    local row = HorizontalGroup:new{ align = "center", Rounded.cover(o.pick.file, math.floor(ch / 1.5), ch), HorizontalSpan:new{ width = U(12) } }
    row[3] = VerticalGroup:new{
        align = "left", Card.quiet(_("Read next"), 13), Kit.titleLine(title, { 18, 17, 16, 15 }, w - row[1]:getSize().w - U(12)),
    }
    row[4] = HorizontalSpan:new{ width = math.max(0, w - row:getSize().w) }
    row:resetLayout()
    return row
end

return HomeNext
