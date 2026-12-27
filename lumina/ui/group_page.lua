-- lumina/ui/group_page.lua — Lumina
-- A page of series, authors, genres or collections in grid view with only a few of them, on Home and in the Library. A row of
-- small covers would leave the rest of the page empty: here each one is a card with its picture (the one that was chosen, see
-- group_card.lua), its whole name and how much of it was read. Up to three of them are wide, one under the other, with the
-- titles of their books.
--
--   GroupPage.measure(w, h, n)          how the cards of `n` groups fill w x h: { cols, rows, w, h, gap, pic_w, under }; nil
--                                       when they are too many for that (then the grid shows them better)
--   GroupPage.draw(w, h, groups, m)     the page (a widget) and where each card is in it ({ x, y, w, h })
--                                       groups: { name, count, files (the first ones), titles (of its books, in order), icon, mark,
--                                       mosaic, author, progress (GroupProgress.of, or nil), pinned, picture }
--                                       picture(w, h): what it has in the place of the usual one, for the case of a series
--   GroupPage.card(f, group, x, y, m)   only one of those cards, on a page of others (see grid_looks.lua)

local Blitbuffer    = require("ffi/blitbuffer")
local Device        = require("device")
local _             = require("lumina.i18n")
local GroupCard     = require("lumina.ui.group_card")
local GroupProgress = require("lumina.ui.group_progress")
local LuminaMetrics = require("lumina.ui.metrics")
local LuminaWidgets = require("lumina.ui.widgets")
local OptionSheet   = require("lumina.ui.option_sheet")
local Pictures      = require("lumina.ui.pictures")
local PinMark       = require("lumina.ui.pin_mark")

local Screen = Device.screen
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
local function U(n) return Screen:scaleBySize(n) end

local PAD, GAP = 11, 8                  -- dp
local FOOT = 30                         -- dp, the line under the picture
local LEAST_W, LEAST_H = 210, 138       -- dp: with cards smaller than this the covers of the grid are larger
local MOST_H = 230                      -- dp, a wide card
local TILE = 0xEE

local GroupPage = {}

-- How wide the picture of a card with that room is, how high the card is with it and if there is height enough for how much
-- was read to go under the picture, along the whole card. (The picture leaves the name more than half of the width.)
local function picture(w, room, line_under)
    local pad, most = 2 * U(PAD), floor(w * 0.48)
    local pw = min(floor((room - pad) / 1.5), most)
    local under = line_under and room - pad - floor(pw * 1.5) >= floor(U(FOOT) * 0.6)
    if under then pw = min(floor((room - pad - U(FOOT)) / 1.5), most) end
    return pw, floor(pw * 1.5) + pad + (under and U(FOOT) or 0), under
end

function GroupPage.measure(w, h, n)
    if n < 1 then return nil end
    local gap, best = U(GAP), nil
    local landscape = LuminaMetrics.isLandscape()
    for cols = 1, landscape and 4 or 2 do
        local rows = ceil(n / cols)
        local cw, room = floor((w - (cols - 1) * gap) / cols), floor((h + gap) / rows) - gap
        if cw >= U(LEAST_W) and room >= U(LEAST_H) then
            local wide = cols == 1
            local pw, ch, under = picture(cw, wide and min(room, U(MOST_H)) or room, not wide)
            -- the ones with the largest pictures; held upright, up to three go one under the other
            local first = wide and not landscape and n <= 3
            if not best or not best.first and pw > best.pic_w then
                best = { cols = cols, rows = rows, w = cw, h = ch, gap = gap, pic_w = pw, under = under, first = first }
            end
        end
    end
    return best
end

local function countText(group) return GroupProgress.words(group.progress, group.count) end

local function drawCard(f, group, x, y, m)
    local pad, w, h = U(PAD), m.w, m.h
    local ph = floor(m.pic_w * 1.5)
    f.page:box(x, y, w, h, TILE, U(12))
    f.page:put(group.picture and group.picture(m.pic_w, ph) or GroupCard.build(group.name, group.count, group.files, m.pic_w, ph,
        { icon = group.icon, mosaic = group.mosaic, compact = true, above = true }), x + pad, y + pad)
    local tx = x + pad + m.pic_w + U(13)
    local tw = x + w - U(10) - tx
    local line = f:lineHeight(13, true)
    local foot = y + h - pad          -- where the room of the name ends
    if m.under then
        local ty = foot - line + U(4)
        local words_w = f.page:put(f:text(countText(group), 13, { tile = true, max_width = w - 2 * pad }), x + pad, ty)
        local bar_w = w - 2 * pad - words_w - U(12)
        if group.progress and bar_w >= U(20) then
            f.page:put(GroupProgress.bar(group.progress, bar_w, U(5)), x + pad + words_w + U(12), ty + floor((line - U(5)) / 2))
        end
        foot = y + pad + ph
    else
        f.page:put(f:text(countText(group), 13, { tile = true, max_width = tw }), tx, foot - line + U(2))
        foot = foot - line - U(1)
        if group.progress then
            f.page:put(GroupProgress.bar(group.progress, min(tw, U(200)), U(5)), tx, foot - U(5))
            foot = foot - U(13)
        end
    end
    local wide = m.cols == 1
    local size = wide and 21 or 17
    local author_h = group.author and f:lineHeight(13) or 0
    local one = ceil(1.1 * LuminaWidgets.titleFace(size).size)
    local ty = y + pad - U(3)
    local name_x = 0
    if group.mark then
        -- Beside the first line; or over the name in a narrow card, where a long word needs all the width, when there
        -- is room for it.
        local side, over = U(size), U(size + 7)
        if not wide and foot - author_h - ty - over >= 3 * one then
            f.page:put(OptionSheet.iconWidget(group.mark, U(size + 3), Blitbuffer.COLOR_BLACK), tx, ty + U(3))
            ty = ty + over
        else
            f.page:put(OptionSheet.iconWidget(group.mark, side, Blitbuffer.COLOR_BLACK), tx, ty + floor((one - side) / 2) + U(2))
            name_x = side + U(7)
        end
    end
    if group.pinned then f.page:put(PinMark.icon(15), x + w - U(10) - U(15), y + pad) end
    local name, name_h = f:lines(group.name, size, tw - name_x - (group.pinned and U(19) or 0), max(1, min(wide and 2 or 4, floor((foot - ty - author_h) / one))),
        { title = true, bold = true, tile = true, least = 9 })
    f.page:put(name, tx + name_x, ty)
    ty = ty + name_h
    if group.author and ty + author_h <= foot then
        f.page:put(f:text(group.author, 13, { soft = true, tile = true, max_width = tw }), tx, ty)
        ty = ty + author_h
    end
    if not wide or group.count < 2 then return end
    -- the titles of its books, and how many more there are
    ty = ty + U(5)
    local step, titles = f:lineHeight(14), group.titles
    local most = floor((foot - U(4) - ty) / step)
    if most < 1 then return end
    local shown = #titles <= most and #titles or most - 1
    for i = 1, shown do f.page:put(f:text(titles[i], 14, { tile = true, max_width = tw }), tx, ty + (i - 1) * step) end
    if shown < #titles then
        f.page:put(f:text("+" .. #titles - shown, 14, { soft = true, tile = true, max_width = tw }), tx, ty + shown * step)
    end
end

GroupPage.card = drawCard

function GroupPage.draw(w, h, groups, m)
    local f = require("lumina.ui.home_pages").frame(w, h)
    local places = {}
    for i, group in ipairs(groups) do
        local x, y = (i - 1) % m.cols * (m.w + m.gap), floor((i - 1) / m.cols) * (m.h + m.gap)
        drawCard(f, group, x, y, m)
        places[i] = { x = x, y = y, w = m.w, h = m.h }
    end
    -- (the pictures that are put together when they are painted, as the fan, are on the grey of the cards)
    local page = f.page
    local paint = page.paintTo
    function page:paintTo(bb, x, y) Pictures.on(TILE, function() paint(self, bb, x, y) end) end
    return page, places
end

return GroupPage
