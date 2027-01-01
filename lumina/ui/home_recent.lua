-- lumina/ui/home_recent.lua — Lumina
-- The two books opened before the last one, on the card of the Current book (Settings > Home > Top of Home > Current book >
-- Show the last three). Which ones: LuminaHomeData.others. There are two ways (recent_look):
--
-- "swipe"   one at a time: a swipe over the card goes to the one before, and after the last one it starts again. The card is
--           the one it always was, with a mark for each book at the foot of the cover. Home keeps which one it shows (turnBook).
--   Recent.turn(n, at, step)             the one after (1) or before (-1) the one at `at`, of `n`
--   Recent.marked(card, n, at, cover)    the card with the marks on it. cover: where its cover is, from the corner of the card
--
-- "covers"  all in sight: the other two as small covers with how much of each was read. A tap on a cover opens that book and a
--           hold opens its menu.
--   cover, compact   the card, narrower, a thin line and the covers:   [cover] Title    | [c] [c]
--                                                                      [     ] (Read)   | [c] [c]
--   the others       home_book.lua (showcase, and half in the classic look) and home_fresh.lua put them where they have room
--
--   Recent.put(p, books, x, y, w, h, o)  in that box of `p` (a page or a sheet of home_card.lua), as large as two of them fit, so one
--                                        alone has the same size. o: gap, down (one under the other), right or left (at that
--                                        side of the box, not in the middle), bar and under (its bar and the space over it), reach (how far
--                                        over and under a cover a finger still finds it). -> spots: { file, x, y, w, h }
--   Recent.hits(spots, dx, dy)           the same for home.lua's taps: { { file, rect }, ... } in screen coordinates
--   Recent.beside(o, build)              the card that build(o) gives, with the books of o.others beside it -> the widget and its hits

local Blitbuffer   = require("ffi/blitbuffer")
local Geom         = require("ui/geometry")
local OverlapGroup = require("ui/widget/overlapgroup")
local Widget       = require("ui/widget/widget")
local Card         = require("lumina.ui.home_card")
local Kit          = require("lumina.ui.home_kit")

local U = Kit.U
local floor, max, min = math.floor, math.max, math.min

local Recent = {}

function Recent.turn(n, at, step) return (at - 1 + step) % n + 1 end

-- The marks: on a white seal, for a cover can have any grey under them. The one of the book that shows is black.
local Marks = Widget:extend{ n = 1, at = 1, scale = 1 }

function Marks:getSize()
    local u = self.scale
    return Geom:new{ w = floor(U((self.n - 1) * 14 + 22) * u), h = floor(U(16) * u) }
end

function Marks:paintTo(bb, x, y)
    local u, s = self.scale, self:getSize()
    local line, step = max(2, floor(U(1.4) * u)), U(14) * u
    bb:paintRoundedRect(x, y, s.w, s.h, Blitbuffer.COLOR_BLACK, floor(s.h / 2))
    bb:paintRoundedRect(x + line, y + line, s.w - 2 * line, s.h - 2 * line, Blitbuffer.COLOR_WHITE, floor(s.h / 2) - line)
    for i = 1, self.n do
        local here = i == self.at
        local r = floor(U(here and 4.2 or 3.4) * u)
        local cx, cy = x + floor(s.w / 2 + (i - (self.n + 1) / 2) * step), y + floor(s.h / 2)
        bb:paintRoundedRect(cx - r, cy - r, 2 * r + 1, 2 * r + 1, here and Blitbuffer.COLOR_BLACK or Blitbuffer.Color8(0xA8), r)
    end
end

function Recent.marked(card, n, at, cover)
    local marks = Marks:new{ n = n, at = at, scale = cover.w < U(75) and 0.74 or 1 }
    local s = marks:getSize()
    marks.overlap_offset = { cover.x + floor((cover.w - s.w) / 2), cover.y + cover.h - s.h - floor(U(6) * marks.scale) }
    return OverlapGroup:new{ dimen = Geom:new(card:getSize()), card, marks }
end

function Recent.put(p, books, x, y, w, h, o)
    local gap, bar, under, reach = o.gap, o.bar or U(5), o.under or U(7), o.reach or U(6)
    local across, down = o.down and 1 or 2, o.down and 2 or 1
    local foot = under + bar
    local cw = floor(max(U(12), min((w - (across - 1) * gap) / across, ((h - (down - 1) * gap) / down - foot) / 1.5)))
    local ch = floor(cw * 1.5)
    local n = #books
    local all_w = o.down and cw or n * cw + (n - 1) * gap
    local all_h = o.down and 2 * (ch + foot) + gap or ch + foot
    x = x + (o.right and w - all_w or o.left and 0 or floor((w - all_w) / 2))
    y = y + max(0, floor((h - all_h) / 2))
    local spots = {}
    for i, b in ipairs(books) do
        local bx, by = x, y
        if o.down then by = y + (i - 1) * (ch + foot + gap) else bx = x + (i - 1) * (cw + gap) end
        Card.mini(p, b.file, b.part, bx, by, cw, ch, bar, under)
        local side, over = o.down and reach or floor(gap / 2), o.down and floor(gap / 2) or reach
        spots[i] = { file = b.file, x = bx - side, y = by - over, w = cw + 2 * side, h = ch + foot + 2 * over }
    end
    return spots, all_w
end

function Recent.hits(spots, dx, dy)
    local out = {}
    for i, s in ipairs(spots) do out[i] = { file = s.file, rect = Geom:new{ x = dx + s.x, y = dy + s.y, w = s.w, h = s.h } } end
    return out
end

function Recent.beside(o, build)
    local W, H, clear, gap = o.w, o.h, o.clear or 0, U(14)
    local p = Card.page{ w = W, h = H }
    -- (over and under them there is a little less cover than in the card, so the book that is being read is the one that stands out)
    local room = floor((H - clear) * 0.84)
    local each = floor(min((room - U(12)) / 1.5, W * 0.155))
    local spots, taken = Recent.put(p, o.others, W - 2 * each - gap, clear + floor((H - clear - room) / 2), 2 * each + gap, room, { gap = gap, right = true })
    local line = W - taken - U(13)
    p:put(Kit.edge(max(1, U(0.7)), H - clear - U(16)), line, clear + U(8))
    local main = {}
    for k, v in pairs(o) do main[k] = v end
    -- (the marks of the views are at the right end, over the covers)
    main.w, main.others, main.pager_w = line - U(13), nil, nil
    local card, hits = build(main)
    p:put(card, 0, 0)
    hits.others = Recent.hits(spots, o.x, o.y)
    return p:done(), hits
end

return Recent
