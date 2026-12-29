-- lumina/ui/home_slots.lua — Lumina
-- How the views of the top of Home share it, for each Format (Settings > Home > Top of Home):
--
--   pair                lead                quad                trio
--   ┌─────┐ ┌─────┐     ┌─────┐ ┌─────┐     ┌─────┐ ┌─────┐     ┌───┐ ┌───┐ ┌───┐
--   │     │ │     │     │     │ └─────┘     └─────┘ └─────┘     │   │ │   │ │   │
--   │     │ │     │     │     │ ┌─────┐     ┌─────┐ ┌─────┐     │   │ │   │ │   │
--   └─────┘ └─────┘     └─────┘ └─────┘     └─────┘ └─────┘     └───┘ └───┘ └───┘
--
-- The height is the same in all of them. A last page with fewer views than the others has the shape of that many: one alone has
-- the whole width, two are a pair, and three where there would be four are a large one and two small ones.
-- The card of the actions is never in a small place: with three or four views at a time it has a page of its own, after the one
-- that was being filled when its turn came.
--
--   HomeSlots.pages(views, layout)          -> the views of each page
--   HomeSlots.of(n, layout, w, h, gap)      -> where each of the `n` views of a page goes: { x, y, w, h, size }. size: "small" or
--                                              "tall" (the cards have a drawing for each, see home_card.lua), or nil
--   HomeSlots.at(places, x, y)              -> the place of a list under that point (no y and h: from top to bottom)

local LuminaPrefs = require("lumina.data.prefs")

local floor = math.floor

local HomeSlots = {}

function HomeSlots.pages(views, layout)
    local each, pages = LuminaPrefs.TOP_EACH[layout], {}
    if each > 2 then
        local others, before = {}, nil
        for _i, id in ipairs(views) do
            if id == "actions" then before = math.ceil(#others / each) else others[#others + 1] = id end
        end
        if before then
            pages = HomeSlots.pages(others, layout)
            table.insert(pages, before + 1, { "actions" })
            return pages
        end
    end
    for i = 1, #views, each do
        local page = {}
        for j = i, math.min(i + each - 1, #views) do page[#page + 1] = views[j] end
        pages[#pages + 1] = page
        if layout == "strip" then break end      -- (one line, with the first two)
    end
    return pages
end

function HomeSlots.of(n, layout, w, h, gap)
    if n <= 1 then return { { x = 0, y = 0, w = w, h = h } } end
    if n == 3 and layout == "trio" then
        local third = floor((w - 2 * gap) / 3)
        return {
            { x = 0, y = 0, w = third, h = h, size = "tall" },
            { x = floor((w - third) / 2), y = 0, w = third, h = h, size = "tall" },
            { x = w - third, y = 0, w = third, h = h, size = "tall" },
        }
    end
    local half, low = floor((w - gap) / 2), floor((h - gap) / 2)
    local right, down = w - half, h - low
    local function small(x, y) return { x = x, y = y, w = half, h = low, size = "small" } end
    if n == 2 then return { { x = 0, y = 0, w = half, h = h }, { x = right, y = 0, w = half, h = h } } end
    if n == 3 then return { { x = 0, y = 0, w = half, h = h }, small(right, 0), small(right, down) } end
    return { small(0, 0), small(right, 0), small(0, down), small(right, down) }
end

function HomeSlots.at(places, x, y)
    for _i, p in ipairs(places) do
        if x >= p.x and x < p.x + p.w and (not p.y or y >= p.y and y < p.y + p.h) then return p end
    end
end

return HomeSlots
