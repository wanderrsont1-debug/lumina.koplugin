-- lumina/ui/group_progress.lua — Lumina
-- How much of an author, a series, a collection or a genre was read: a bar with one piece for each
-- book (black when read, filled as far as it goes when being read, grey when not) and "1 of 3 read".
-- With more books than there is room for, one single bar.
--
--   GroupProgress.of(books, in_order)  books: files, or entries with a `file`. nil when nothing of it
--                                      was read, or when it is not to be shown (Settings > Lists and groups >
--                                      Progress of the groups). in_order: the pieces keep the order of the books (a
--                                      series, where it tells which volume is missing); else what was
--                                      read goes first.
--   GroupProgress.bar(p, w, h)         the bar
--   GroupProgress.line(p, total, w, short)
--                                      bar and words in one line, no wider than w; only "3 books" when p
--                                      is nil. short: for under a cover ("1 of 3").

local Blitbuffer      = require("ffi/blitbuffer")
local Device          = require("device")
local Geom            = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan  = require("ui/widget/horizontalspan")
local TextWidget      = require("ui/widget/textwidget")
local Widget          = require("ui/widget/widget")
local _               = require("lumina.i18n")
local MyBooksData     = require("lumina.data.mybooks")
local LuminaPrefs     = require("lumina.data.prefs")
local LuminaWidgets   = require("lumina.ui.widgets")
local Pictures        = require("lumina.ui.pictures")

local Screen = Device.screen
local function U(n) return Screen:scaleBySize(n) end
local BLACK, TRACK = Blitbuffer.COLOR_BLACK, 0xC4

local GroupProgress = {}

function GroupProgress.of(books, in_order)
    if LuminaPrefs.get("group_show") == false then return nil end
    local entries = {}
    for i, b in ipairs(books) do entries[i] = { file = type(b) == "table" and b.file or b } end
    MyBooksData.resolve(entries)
    local p = { total = #entries, read = 0, parts = {} }
    local any = false
    for i, e in ipairs(entries) do
        local part = 0
        if e.status == "finished" then
            part = 1
            p.read = p.read + 1
        elseif e.status ~= "unread" then
            part = math.min(0.95, tonumber(e.percent) or 0)
        end
        if part > 0 then any = true end
        p.parts[i] = part
    end
    if not any then return nil end
    if not in_order then table.sort(p.parts, function(a, b) return a > b end) end
    return p
end

local Bar = Widget:extend{ w = 0, h = 0, p = nil }
function Bar:getSize() return Geom:new{ w = self.w, h = self.h } end
function Bar:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self.w, h = self.h }
    local p, h, gap = self.p, self.h, math.max(2, U(2.5))
    local n = p.total
    local r = math.floor(h / 2)
    local track = Blitbuffer.Color8(Pictures.tone(TRACK))
    if (self.w - (n - 1) * gap) / n < math.max(U(5), 1.5 * h) then
        local sum = 0
        for _i, part in ipairs(p.parts) do sum = sum + part end
        bb:paintRoundedRect(x, y, self.w, h, track, r)
        bb:paintRoundedRect(x, y, math.max(h, math.floor(self.w * sum / n)), h, BLACK, r)
        return
    end
    for i, part in ipairs(p.parts) do
        local x0 = x + math.floor((i - 1) * (self.w + gap) / n)
        local x1 = x + math.floor(i * (self.w + gap) / n) - gap
        bb:paintRoundedRect(x0, y, x1 - x0, h, part >= 1 and BLACK or track, r)
        if part > 0 and part < 1 then
            bb:paintRoundedRect(x0, y, math.max(h, math.floor((x1 - x0) * part)), h, BLACK, r)
        end
    end
end

function GroupProgress.bar(p, w, h) return Bar:new{ p = p, w = w, h = h } end

local MAX_BAR = 150     -- dp, in a row of a list

function GroupProgress.line(p, total, w, short)
    local function words(str)
        return TextWidget:new{ text = str, face = LuminaWidgets.secondaryFace(short and 12 or 14),
            fgcolor = LuminaWidgets.subtitleColor(), max_width = w }
    end
    if not p then return words(total == 1 and _("1 book") or string.format(_("%d books"), total)) end
    if total == 1 then
        return words(p.read == 1 and _("1 book, read") or _("1 book, being read"))
    end
    local label = words(string.format(short and _("%d of %d") or _("%d of %d read"), p.read, total))
    local gap = U(short and 7 or 12)
    local bar_w = w - gap - label:getSize().w
    if not short then bar_w = math.min(bar_w, U(MAX_BAR)) end
    if bar_w < U(20) then return label end      -- a very narrow cover: the words tell it
    return HorizontalGroup:new{
        align = "center",
        GroupProgress.bar(p, bar_w, U(short and 5 or 6)), HorizontalSpan:new{ width = gap }, label,
    }
end

return GroupProgress
