-- lumina/ui/home_next.lua — Lumina
-- The volume that comes next in the series that is being read: one of the two drawings of the "Series and next book" card of the
-- top of Home (home_series.lua, which says which book it is and what a tap does).
--
--   HomeNext.build{ w, h, clear, edge, size, file, seconds }   the card; clear: what the marks of the views take over it; seconds:
--                                                        about how long the book takes, or nil
--   HomeNext.line(file, h, w)                            the one of the top of Home in one line

local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan  = require("ui/widget/horizontalspan")
local VerticalGroup   = require("ui/widget/verticalgroup")
local VerticalSpan    = require("ui/widget/verticalspan")
local _               = require("lumina.i18n")
local ReadingTime     = require("lumina.data.reading_time")
local Rounded         = require("lumina.ui.rounded")
local Card            = require("lumina.ui.home_card")
local Kit             = require("lumina.ui.home_kit")

local U = Kit.U
local floor = math.floor

local HomeNext = {}

local function about(file)
    local ok, meta = pcall(function() return require("lumina.ui.library_shelf").bookMeta(file) end)
    meta = ok and type(meta) == "table" and meta or {}
    return meta.title or file:match("([^/]+)%.[^%.]+$") or "", type(meta.authors) == "table" and table.concat(meta.authors, ", ") or nil, meta
end

-- Beside another card.
local function half(o, title, meta)
    local s = Card.sheet(o)
    local n = s.n
    local ch = n(147)
    local cw = floor(ch / 1.5)
    s:put(Rounded.cover(o.file, cw, ch, { fill = true }), n(13), floor((s.h - ch) / 2))
    local x = n(13) + cw + n(14)
    local w = s.w - x - n(11)
    local down = (o.clear or 0) > 0 and n(9) or 0      -- (under the marks of the views)
    s:text(_("Read next"), 13, x, n(42) + down, { max_w = w })
    local volume = meta.series and meta.series_index and string.format(_("volume %s"), ("%g"):format(meta.series_index))
    local time = ReadingTime.text(o.seconds)
    local top, foot = n(50) + down, s.h - n(22)
    local room = foot - (time and n(20) or 0) - (volume and n(20) or 0) - top
    local box = Card.title(title, { s:size(18), s:size(17), s:size(16), s:size(15), s:size(14) }, w, room, 0.26)
    s:put(box, x, top)
    if volume then s:text(volume, 13, x, top + box:getSize().h + n(14), { max_w = w }) end
    if time then s:text(time, 14, x, foot, { bold = true, max_w = w, sizes = { 13, 12 } }) end
    return s:done()
end

-- With other two or three cards beside it.
local function little(o, title, meta)
    local s = Card.sheet(o)
    local n, y, small = s.n, s.y, o.size == "small"
    local volume = meta.series and meta.series_index and string.format(_("volume %s"), ("%g"):format(meta.series_index))
    local time = ReadingTime.text(o.seconds)
    local x, foot = n(13), s.h - n(13)
    local w = s.w - 2 * x
    if small then
        local cw = floor(math.min(s.h * 0.65, s.w * 0.4))
        s:cover(o.file, cw)
        x, foot = cw + n(13), y(86)
        w = s.w - x - n(12)
        s:text(_("Read next"), 12, x, y(22), { max_w = w, sizes = { 11 } })
        s:title(title, { 18, 17, 16, 15, 14 }, x, y(26), w, n(45))
    else
        s:text(_("Read next"), 12, x, n(23), { max_w = w, sizes = { 11 } })
        local cw = floor(math.min((foot - n(47) - n(32)) / 1.5, w))
        s:put(Rounded.cover(o.file, cw, floor(cw * 1.5), { fill = true }), x, n(32))
        s:title(title, { 16, 15, 14 }, x, foot - n(43), w, n(25))
    end
    local taken = volume and s:text(volume, 12, x, foot, { max_w = w, sizes = { 11 } }) + n(8) or 0
    if time then s:text(time, 13, x + w, foot, { bold = true, align = "right", max_w = w - taken, sizes = { 12, 11 }, whole = true }) end
    return s:done()
end

function HomeNext.build(o)
    local title, authors, meta = about(o.file)
    if o.size then return little(o, title, meta) end
    if not Card.wide(o) then return half(o, title, meta) end
    local label, value
    if meta.series and meta.series_index then
        label, value = meta.series, string.format(_("volume %s"), ("%g"):format(meta.series_index))
    end
    local time = ReadingTime.text(o.seconds)
    local clear = o.clear or 0
    local card = Card.book{
        w = o.w, h = o.h - clear, file = o.file, title = title, authors = authors, label = label, value = value,
        left = _("Read next"), right = time and string.format(_("%s of reading"), time) or nil,
    }
    if clear == 0 then return card end
    return VerticalGroup:new{ align = "left", VerticalSpan:new{ width = clear }, card }
end

function HomeNext.line(file, h, w)
    local title = about(file)
    local ch = h - 2 * U(7)
    local row = HorizontalGroup:new{ align = "center", Rounded.cover(file, math.floor(ch / 1.5), ch), HorizontalSpan:new{ width = U(12) } }
    row[3] = VerticalGroup:new{
        align = "left", Card.quiet(_("Read next"), 13), Kit.titleLine(title, { 18, 17, 16, 15 }, w - row[1]:getSize().w - U(12)),
    }
    row[4] = HorizontalSpan:new{ width = math.max(0, w - row:getSize().w) }
    row:resetLayout()
    return row
end

return HomeNext
