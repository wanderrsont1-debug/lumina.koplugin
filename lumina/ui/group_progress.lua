-- lumina/ui/group_progress.lua — Lumina
-- How much of an author, a series, a collection, a genre or a folder was read: a bar with one piece for each
-- book (black when read, filled as far as it goes when being read, grey when not) and "1 of 3 read".
-- On a short piece how far it goes cannot be told, and its few black pixels were a loose dot: there a book being read
-- is a dark grey piece.
-- With more books than there is room for, one single bar.
-- The words for a group are written only here, so that it says the same on every screen.
--
--   GroupProgress.of(books, in_order)  books: files, or entries with a `file`. nil when nothing of it
--                                      was read, or when it is not to be shown (Settings > Covers and groups >
--                                      Progress of the groups). in_order: the pieces keep the order of the books (a
--                                      series, where it tells which volume is missing); else what was
--                                      read goes first.
--   GroupProgress.words(p, total, short)
--                                      "1 of 3 read"; with one book "1 book, read"; only "3 books" when p is nil. short: for a
--                                      narrow place, "1 of 3" and "1 book"
--   GroupProgress.things(path)         for a folder with no books: "2 items", which are not books, or "Empty"
--   GroupProgress.bar(p, w, h, dark)   the bar; dark: for a black place, or the grey of what was not read in a dark one
--   GroupProgress.line(p, total, w, short)
--                                      bar and words in one line, no wider than w; only the words when p
--                                      is nil. short: for a narrow place ("1 of 3"). total: how many books, or
--                                      what to say in place of it (see things).

local Blitbuffer      = require("ffi/blitbuffer")
local Device          = require("device")
local Geom            = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan  = require("ui/widget/horizontalspan")
local TextWidget      = require("ui/widget/textwidget")
local Widget          = require("ui/widget/widget")
local _               = require("lumina.i18n")
local GroupOrder      = require("lumina.data.group_order")
local LuminaPrefs     = require("lumina.data.prefs")
local LuminaWidgets   = require("lumina.ui.widgets")
local Pictures        = require("lumina.ui.pictures")

local Screen = Device.screen
local function U(n) return Screen:scaleBySize(n) end
local TRACK, READING = 0xC4, 0x70
local DARK_TRACK, DARK_READING = 0x58, 0xA8
local SHORT = 40       -- dp: a piece narrower than this is short

local GroupProgress = {}

function GroupProgress.of(books, in_order)
    if LuminaPrefs.get("group_show") == false then return nil end
    local p, any = { total = #books }, false
    p.parts, p.read = GroupOrder.parts(books)
    for _i, part in ipairs(p.parts) do any = any or part > 0 end
    if not any then return nil end
    if not in_order then table.sort(p.parts, function(a, b) return a > b end) end
    return p
end

local Bar = Widget:extend{ w = 0, h = 0, p = nil, dark = nil }
function Bar:getSize() return Geom:new{ w = self.w, h = self.h } end
function Bar:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self.w, h = self.h }
    local p, h, gap = self.p, self.h, math.max(2, U(2.5))
    local n = p.total
    local r = math.floor(h / 2)
    local function tone(day, dark) return Blitbuffer.Color8(self.dark and dark or Pictures.tone(day)) end
    local full, track = self.dark and Blitbuffer.COLOR_WHITE or Blitbuffer.COLOR_BLACK, tone(TRACK, tonumber(self.dark) or DARK_TRACK)
    if (self.w - (n - 1) * gap) / n < math.max(U(5), 1.5 * h) then
        local sum = 0
        for _i, part in ipairs(p.parts) do sum = sum + part end
        bb:paintRoundedRect(x, y, self.w, h, track, r)
        bb:paintRoundedRect(x, y, math.max(h, math.floor(self.w * sum / n)), h, full, r)
        return
    end
    for i, part in ipairs(p.parts) do
        local x0 = x + math.floor((i - 1) * (self.w + gap) / n)
        local w = x + math.floor(i * (self.w + gap) / n) - gap - x0
        local reading, short = part > 0 and part < 1, w < U(SHORT)
        bb:paintRoundedRect(x0, y, w, h, part >= 1 and full or reading and short and tone(READING, DARK_READING) or track, r)
        if reading and not short then bb:paintRoundedRect(x0, y, math.max(h, math.floor(w * part)), h, full, r) end
    end
end

function GroupProgress.bar(p, w, h, dark) return Bar:new{ p = p, w = w, h = h, dark = dark } end

function GroupProgress.words(p, total, short)
    if type(total) == "string" then return total end
    if not p or short and total == 1 then return total == 1 and _("1 book") or string.format(_("%d books"), total) end
    if total == 1 then return p.read == 1 and _("1 book, read") or _("1 book, being read") end
    return string.format(short and _("%d of %d") or _("%d of %d read"), p.read, total)
end

function GroupProgress.things(path)
    local count = 0
    local ok, iter, state = pcall(require("libs/libkoreader-lfs").dir, path)
    if ok then
        for name in iter, state do      -- (the .sdr folders of the books do not count)
            if name:sub(1, 1) ~= "." and not name:match("%.sdr$") then count = count + 1 end
        end
    end
    if count == 0 then return _("Empty") end
    return count == 1 and _("1 item") or string.format(_("%d items"), count)
end

local MAX_BAR = 150     -- dp, in a row of a list

function GroupProgress.line(p, total, w, short)
    local function words(str)
        return TextWidget:new{ text = str, face = LuminaWidgets.secondaryFace(short and 12 or 14),
            fgcolor = LuminaWidgets.subtitleColor(), max_width = w }
    end
    if not p or total == 1 then return words(GroupProgress.words(p, total)) end
    local label = words(GroupProgress.words(p, total, short))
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
