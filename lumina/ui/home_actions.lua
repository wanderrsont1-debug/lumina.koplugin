-- lumina/ui/home_actions.lua — Lumina
-- The "Actions" card: a view of the top of Home (Settings > Home > Top of Home), off by default. Your own actions
-- (data/custom_actions.lua) as buttons; which ones and in what order is in Settings > Actions > On the card at the top of Home.
--
--   ┌──────┐ ┌──────┐ ┌──────┐
--   │  ☾   │ │  ⟳   │ │  ⌕   │      black: what it switches is on
--   │ Night│ │ Sync │ │ Find │
--   └──────┘ └──────┘ └──────┘
--
-- It is alone on the whole width (up to 10 buttons) or in half of it (up to 6), where a place that would be left empty has a "+",
-- which makes an action. In the small places of the Formats of three and four cards (home_slots.lua) the buttons have only their
-- icon, and there is a "+" only when there is no action yet: up to 3 side by side in a low one, and up to 6 in a narrow one, in two
-- columns (up to 3, one under the other). It is not in the Format of one line.
--
--   HomeActions.build{ w, h, edge, clear, size }     -> the widget, nil, and where each button is:
--                                              { action (nil: the "+"), on, bare (it does not say its name), x, y, w, h }
--   HomeActions.shown(broad, size)             the actions of the card, the ones that are on
--   HomeActions.grid(n, broad, size)           -> columns, rows for that many buttons. size: "small", "tall" or nil
--   HomeActions.signature()

local Blitbuffer    = require("ffi/blitbuffer")
local TextWidget    = require("ui/widget/textwidget")
local _             = require("lumina.i18n")
local CustomActions = require("lumina.data.custom_actions")
local ActionIcon    = require("lumina.ui.action_icon")
local Canvas        = require("lumina.ui.canvas")
local Card          = require("lumina.ui.home_card")
local Kit           = require("lumina.ui.home_kit")
local LuminaWidgets = require("lumina.ui.widgets")

local U = Kit.U
local floor, max, min = math.floor, math.max, math.min

local BLACK, WHITE = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE

local HomeActions = { MOST = 10, MOST_BESIDE = 6, MOST_IN = { small = 3, tall = 6 }, SURFACE = "top" }

function HomeActions.shown(broad, size)
    local out, most = {}, HomeActions.MOST_IN[size] or broad and HomeActions.MOST or HomeActions.MOST_BESIDE
    for _i, e in ipairs(CustomActions.surfaceList(HomeActions.SURFACE)) do
        if e.enabled and #out < most then out[#out + 1] = e.action end
    end
    return out
end

function HomeActions.grid(n, broad, size)
    if n == 0 then return 1, 1 end
    if size == "small" then return n, 1 end
    if size == "tall" then
        if n <= 3 then return 1, n end
        return 2, math.ceil(n / 2)
    end
    if broad then
        if n <= 4 then return max(2, n), 1 end
        return math.ceil(n / 2), 2
    end
    if n <= 2 then return 1, 2 end
    return n <= 4 and 2 or 3, 2
end

-- What an action switches is asked when the card is drawn, and not here: this is asked every time Home is painted.
function HomeActions.signature()
    local parts = { tostring(CustomActions.addTileHidden()), tostring(G_reader_settings:isTrue("night_mode")) }
    for _i, c in ipairs(HomeActions.shown(true)) do parts[#parts + 1] = c.id .. ":" .. c.name .. ":" .. (c.icon or "") end
    return table.concat(parts, "|")
end

local SIZES = { 14, 13, 12 }

local function plain(name, size, max_w, color)
    return TextWidget:new{ text = name, face = LuminaWidgets.face(size), bold = true, fgcolor = color or BLACK, max_width = max_w }
end

-- How the names of the card are written, the same for all its buttons: in one line, in the first size in which they all fit; else
-- in two, when there is height for them. -> size, lines, how high a text is and how far under it the next one goes (the letters take
-- two thirds of their line)
local function lettering(names, w, two)
    local line
    for _i, size in ipairs(SIZES) do
        local widest = 0
        for _j, name in ipairs(names) do
            local t = plain(name, size)
            local s = t:getSize()
            widest, line = max(widest, s.w), s.h
            t:free()
        end
        if widest <= w then return size, 1, line, line end
    end
    local lead = floor(0.7 * line)
    return SIZES[#SIZES], two(line + lead) and 2 or 1, line, lead
end

-- The name as one or two texts, one under the other: never a word cut in two. What does not fit is cut at the end of its line.
local function written(name, size, lines, w, on)
    local color = on and WHITE or BLACK
    local whole = plain(name, size, nil, color)
    if whole:getSize().w <= w then return { whole } end
    whole:free()
    if lines == 1 or not name:find("%S%s+%S") then return { plain(name, size, w, color) } end
    local first, rest = name:match("^%s*(%S+)%s+(.*)$")
    while true do
        local word, after = rest:match("^(%S+)%s+(.*)$")
        if not word then break end
        local t = plain(first .. " " .. word, size)
        local fits = t:getSize().w <= w
        t:free()
        if not fits then break end
        first, rest = first .. " " .. word, after
    end
    return { plain(first, size, w, color), plain(rest, size, w, color) }
end

function HomeActions.build(o)
    local broad, size_in = Card.wide(o), o.size
    local actions, edge = HomeActions.shown(broad, size_in), o.edge or { x = 0, y = 0, w = o.w, h = o.h }
    local cols, rows = HomeActions.grid(#actions, broad, size_in)
    local air, gap, pad = U(10), U(8), U(6)
    local down = (o.clear or 0) > 0 and edge.y + o.clear + U(2) or air
    -- (from one whole dot to another: a button as wide as the next one)
    local w, h = floor((edge.w - 2 * air - (cols - 1) * gap) / cols), floor((edge.h - down - air - (rows - 1) * gap) / rows)
    local icons_only = size_in ~= nil and #actions > 0
    local plus = #actions == 0 or not icons_only and not CustomActions.addTileHidden()
    local count = min(cols * rows, #actions + (plus and 1 or 0))
    local names = {}
    for i = 1, count do names[i] = actions[i] and actions[i].name or _("New action") end

    -- The icon with the name under it; at its right in a button that is wide and low; by itself in one with no room for both.
    local wide, named = w >= 2.4 * h and not icons_only, not icons_only
    if not wide and h < U(56) then named = false end
    local icon_size = min(U(34), floor((wide and 0.5 or named and 0.4 or 0.6) * h), w - 2 * pad)
    local room = wide and w - icon_size - U(10) - 2 * U(14) or w - 2 * U(3)
    local size, lines, line, lead
    if named then
        size, lines, line, lead = lettering(names, room, function(two)
            if wide then return h - 2 * pad >= two end
            local left = h - 2 * pad - U(4) - two
            if left < U(20) then return false end
            icon_size = min(icon_size, left)
            return true
        end)
    end

    local page, spots = Canvas.of(o.w, o.h), {}
    for i = 1, count do
        local action = actions[i]
        local on = action ~= nil and CustomActions.state(action) == true
        local x = floor(air - edge.x) + ((i - 1) % cols) * (w + gap)
        local y = floor(down - edge.y) + floor((i - 1) / cols) * (h + gap)
        -- (the last one of an odd number, in two columns of icons, has both)
        local w = icons_only and i == count and count % cols == 1 and edge.w - 2 * air or w
        spots[i] = { action = action, on = on, bare = not named, x = x, y = y, w = w, h = h }
        page:box(x, y, w, h, on and 0x00 or action and 0xFF or 0xE6, U(12))
        local icon = action and ActionIcon.widget(action.icon, icon_size) or Kit.icon("plus", icon_size)
        if on then icon = LuminaWidgets.inverted(icon) end
        if not named then
            page:put(icon, x + (w - icon_size) / 2, y + (h - icon_size) / 2)
        elseif wide then
            local texts, widest = written(names[i], size, lines, room, on), 0
            for _i, t in ipairs(texts) do widest = max(widest, t:getSize().w) end
            local from = x + (w - icon_size - U(10) - widest) / 2
            page:put(icon, from, y + (h - icon_size) / 2)
            for k, t in ipairs(texts) do page:put(t, from + icon_size + U(10), y + (h - line - (#texts - 1) * lead) / 2 + (k - 1) * lead) end
        else
            -- (the icons of a row are level, and so are the names; with a second line only some have, it counts as half)
            local top = y + (h - icon_size - U(4) - line - (lines - 1) / 2 * lead) / 2
            page:put(icon, x + (w - icon_size) / 2, top)
            for k, t in ipairs(written(names[i], size, lines, room, on)) do
                page:put(t, x + (w - t:getSize().w) / 2, top + icon_size + U(4) + (k - 1) * lead)
            end
        end
    end
    return page, nil, spots
end

return HomeActions
