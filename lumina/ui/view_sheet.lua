-- lumina/ui/view_sheet.lua — Lumina
-- What the sheet of the adjust button has (see adjust_sheet.lua, which draws it), the same on Home, in the Library and for a
-- new collection:
--
--   first page   Grid / List (and Names in the Library); for a list, its format (Normal / Compact / Roomy: see
--                book_row.lua), and for a grid, how its books are drawn (Normal / Wall / Cards and,
--                for the folders, Timeline: see grid_looks.lua); then a line for each other thing, with what is chosen now: Sort, Filter...
--   Sort         one list with every order: the alphabetical ones are in it
--   Filter       Status, Rating, Type and Language (only the ones there is something to choose in), and "Clear"
--
-- Every part is optional: pass only what the screen has.
--
--   ViewSheet.show{
--       title = "Library",
--       layout = { selected = "grid", names = true, on_pick = function(id) end,     -- names: offer it too
--                  format = { selected = "rows", on_pick = function(id) end,        -- optional: the format of the list
--                             applies = function() end },     -- optional: false while the list is not one of those
--                  grid = { selected = "covers", on_pick = function(id) end, applies = function() end },    -- optional: the
--                             same for the drawing of the grid. timeline = true: it can be the timeline too, which has its
--                             own order and is not given to the other tabs
--                  case = { on = false, on_pick = function(on) end },       -- optional, for a grid: the series in a case
--                  folders = { name = , icon = , options = { { id, label, icon } }, selected = , on_pick = function(id) end },
--                                                             -- optional: what Home shows, or how the folders are shown
--                  all = { state = function() end, apply = function() end, undo = function() end } },
--                                 -- optional: the same view in every tab. state: "same" when they are like this one already;
--                                 -- apply: does it, once, and says in how many tabs
--       status = { selected = nil,    on_pick = function(id) end },  -- id or nil
--       state  = { selected = nil,    on_pick = function(id) end },  -- a list of groups, in the place of the status: how much
--                                    of each was read (GroupOrder.STATES)
--       parts  = { selected = { reading = true }, on_pick = function(id, on) end },  -- Recent, in the place of the
--                                    status: which parts it has ("reading", "onhold", "finished")
--       kind   = { list = { "book", "document" }, selected = nil, on_pick = function(id) end },
--       rating = { selected = nil,    on_pick = function(id) end },  -- "5", "4", "3" (or more), "none" or nil
--       sort   = { selected = nil, more = true },     -- id or nil; more: also by author, rating and length;
--                                                     -- groups: the ones of a list of groups (GroupOrder.IDS)
--       alpha  = { selected = nil, always = true },   -- "az", "za" or nil; always: there is no other order (no "Usual order")
--       on_order = function(sort, alpha) end,         -- one of them, or none
--       lang   = { list = { "EN", "ES" }, selected = nil, on_pick = function(id) end },
--       on_clear = function() end,   -- no filter at all, in one go
--       arranges = function() end,   -- optional: false while there is nothing to sort or filter (those lines are not shown)
--   }
--   ViewSheet.orderLabel(id), stateLabel(id)      what an order and a state are called, here and on the row under the tabs

local _ = require("lumina.i18n")
local AdjustSheet = require("lumina.ui.adjust_sheet")
local BookState = require("lumina.ui.book_state")
local BookType = require("lumina.data.booktype")

local ViewSheet = {}

-- The options are made when the sheet opens, so they follow the language.
local function statusOptions()
    local icons = BookState.ICONS
    return {
        { id = "reading",  icon = icons.reading,  label = _("Reading") },
        { id = "unread",   icon = icons.unread,   label = _("Unread") },
        { id = "finished", icon = icons.finished, label = _("Finished") },
        { id = "onhold",   icon = icons.onhold,   label = _("On hold") },
    }
end

-- What a rating filter says, here and on the black pills of the Library.
function ViewSheet.ratingLabel(id)
    if id == "none" then return _("Not rated") end
    if id == "5" then return "5 \u{2605}" end
    return string.format(_("%s \u{2605} or more"), id)
end

local function ratingOptions()
    local out = {}
    for _i, id in ipairs({ "5", "4", "3", "none" }) do out[#out + 1] = { id = id, label = ViewSheet.ratingLabel(id) } end
    return out
end

local STATES = {
    todo  = function() return _("To read") end,
    begun = function() return _("Under way") end,
    done  = function() return _("All read") end,
}
function ViewSheet.stateLabel(id) return STATES[id]() end

local function stateOptions()
    local icons, out = { todo = BookState.ICONS.unread, begun = BookState.ICONS.reading, done = BookState.ICONS.finished }, {}
    for i, id in ipairs({ "todo", "begun", "done" }) do out[i] = { id = id, icon = icons[id], label = ViewSheet.stateLabel(id) } end
    return out
end

local function partOptions()
    local icons = BookState.ICONS
    return {
        { id = "reading",  icon = icons.reading,  label = _("Reading") },
        { id = "onhold",   icon = icons.onhold,   label = _("On hold") },
        { id = "finished", icon = icons.finished, label = _("Finished books") },
    }
end

local ORDERS = {
    usual        = function() return _("Usual order") end,
    recent       = function() return _("Read last") end,
    oldest       = function() return _("Read longest ago") end,
    added_newest = function() return _("Added last") end,
    added_oldest = function() return _("Added first") end,
    az           = function() return _("From A to Z") end,
    za           = function() return _("From Z to A") end,
    author       = function() return _("Author") end,
    rating       = function() return _("Best rated") end,
    shortest     = function() return _("Shortest") end,
    longest      = function() return _("Longest") end,
    most         = function() return _("Most books") end,
    nearest      = function() return _("Closest to the end") end,
}
function ViewSheet.orderLabel(id) return ORDERS[id]() end

local function orderOptions(o)
    local out = {}
    local function add(...)
        for _i, id in ipairs({ ... }) do out[#out + 1] = { id = id, label = ViewSheet.orderLabel(id) } end
    end
    if not (o.alpha and o.alpha.always) then add("usual") end
    if o.sort then add("recent", "oldest", "added_newest", "added_oldest") end
    if o.alpha then add("az", "za") end
    if o.sort and o.sort.more then add("author", "rating", "shortest", "longest") end
    if o.sort and o.sort.groups then add("most", "nearest") end
    return out
end

local function plain(list, label)
    local out = {}
    for i, id in ipairs(list) do out[i] = { id = id, label = label and label(id) or id } end
    return out
end

-- The filters there are: { from (the part of `o`), name, options }. One with a single thing to choose is left out, unless it is
-- chosen: it has to be there to be cleared.
local function filtersOf(o)
    local out = {}
    local function add(from, name, options)
        if not from then return end
        local known = from.selected == nil
        for _i, x in ipairs(options) do known = known or x.id == from.selected end
        if not known then
            options[#options + 1] = { id = from.selected, label = from == o.kind and BookType.label(from.selected) or from.selected }
        end
        if #options > 1 or from.selected then out[#out + 1] = { from = from, name = name, options = options } end
    end
    add(o.status, _("Status"), statusOptions())
    add(o.state, _("Status"), stateOptions())
    add(o.rating, _("Rating"), ratingOptions())
    add(o.kind, _("Type"), plain(o.kind and o.kind.list or {}, BookType.label))
    add(o.lang, _("Language"), plain(o.lang and o.lang.list or {}))
    return out
end

local function labelOf(options, id)
    for _i, x in ipairs(options) do if x.id == id then return x.label end end
end

function ViewSheet.show(o)
    local L = o.layout
    local orders, filters = orderOptions(o), filtersOf(o)
    local order = o.sort and o.sort.selected or o.alpha and o.alpha.selected or "usual"
    local applied      -- in how many tabs the view of this one was put
    local pages = {}

    -- Is it a grid with a drawing of its own to choose? And is that one the timeline, which only the folders have?
    local function drawings() return L and L.grid and L.selected == "grid" and (not L.grid.applies or L.grid.applies()) end
    local function byDate() return drawings() and L.grid.selected == "timeline" end

    local function everywhere()
        if byDate() then return { icon = "copy", name = _("The timeline is only for this tab"), quiet = true } end
        if applied then
            return { id = "undo", icon = "check", name = string.format(_("Done: %d tabs are like this"), applied), link = _("Undo"),
                run = function() applied = nil L.all.undo() end }
        end
        if L.all.state() == "same" then return { icon = "copy", name = _("All the tabs are like this"), quiet = true } end
        return { id = "all", icon = "copy", name = _("Use in all tabs"), run = function() applied = L.all.apply() end }
    end

    function pages.main()
        local rows = { { title = o.title or _("View") } }
        local function add(row) rows[#rows + 1] = row end
        if L then
            local views = { { id = "grid", label = _("Grid"), icon = "grid" }, { id = "list", label = _("List"), icon = "list" } }
            if L.names then views[3] = { id = "names", label = _("Names"), icon = "type" } end
            add{ choices = views, selected = L.selected, pick = function(id) L.selected, applied = id, nil L.on_pick(id) end }
            local F = L.format
            if F and L.selected == "list" and (not F.applies or F.applies()) then
                add{ small = true, selected = F.selected, pick = function(id) F.selected, applied = id, nil F.on_pick(id) end, choices = {
                    { id = "rows", label = _("Normal") }, { id = "dense", label = _("Compact list") }, { id = "roomy", label = _("Roomy list") },
                } }
            end
            if drawings() then
                local G = L.grid
                local choices = { { id = "covers", label = _("Normal") }, { id = "wall", label = _("Wall") }, { id = "cards", label = _("Cards") } }
                if G.timeline then      -- (two lines of two: there is room for their icons)
                    choices[4] = { id = "timeline", label = _("Timeline") }
                    for i, icon in ipairs({ "grid-3x3", "brick-wall", "layout-list", "timeline" }) do choices[i].icon = icon end
                end
                add{ small = true, selected = G.selected, pick = function(id) G.selected, applied = id, nil G.on_pick(id) end, choices = choices }
            end
            if L.folders then
                add{ id = "folders", icon = L.folders.icon, name = L.folders.name, to = "folders",
                    value = labelOf(L.folders.options, L.folders.selected) }
            end
            if L.case and L.selected == "grid" then
                add{ id = "case", icon = "gallery-horizontal-end", name = _("Series in a case"), on = L.case.on,
                    run = function() L.case.on = not L.case.on L.case.on_pick(L.case.on) end }
            end
        end
        if not o.arranges or o.arranges() then
            if o.parts then
                local names = {}
                for _i, x in ipairs(partOptions()) do if o.parts.selected[x.id] then names[#names + 1] = x.label end end
                add{ id = "parts", icon = "shelving-unit", name = _("Show in parts"), to = "parts",
                    value = #names > 0 and table.concat(names, ", ") or _("One list") }
            end
            if byDate() then
                add{ icon = "arrow-down-wide-narrow", name = _("Sort"), value = _("By date"), quiet = true }
            elseif o.sort or o.alpha then
                add{ id = "sort", icon = "arrow-down-wide-narrow", name = _("Sort"), to = "sort", value = labelOf(orders, order) }
            end
            if #filters > 0 then
                local names = {}
                for _i, f in ipairs(filters) do names[#names + 1] = labelOf(f.options, f.from.selected) end
                add{ id = "filter", icon = "adjust", name = _("Filter"), to = "filter",
                    value = #names > 0 and table.concat(names, ", ") or o.state and _("No filter") or _("All books") }
            end
        end
        if L and L.all then add(everywhere()) end
        return rows
    end

    function pages.folders()
        local rows = { { title = L.folders.name, back = true } }
        for _i, x in ipairs(L.folders.options) do
            rows[#rows + 1] = { id = x.id, name = x.label, icon = x.icon, checked = L.folders.selected == x.id, back = true,
                run = function() if L.folders.selected ~= x.id then L.folders.selected = x.id L.folders.on_pick(x.id) end end }
        end
        return rows
    end

    function pages.parts()
        local rows = { { title = _("Show in parts"), back = true } }
        for _i, x in ipairs(partOptions()) do
            local on = o.parts.selected[x.id] == true
            rows[#rows + 1] = { id = x.id, name = x.label, icon = x.icon, on = on, run = function()
                o.parts.selected[x.id] = not on or nil
                o.parts.on_pick(x.id, not on)
            end }
        end
        return rows
    end

    function pages.sort()
        local rows = { { title = _("Sort"), back = true } }
        for _i, x in ipairs(orders) do
            rows[#rows + 1] = { id = x.id, name = x.label, checked = order == x.id, back = true, run = function()
                if order == x.id then return end
                order = x.id
                local by_name = x.id == "az" or x.id == "za"
                o.on_order(x.id ~= "usual" and not by_name and x.id or nil, by_name and x.id or nil)
            end }
        end
        return rows
    end

    function pages.filter()
        local any = false
        for _i, f in ipairs(filters) do any = any or f.from.selected ~= nil end
        local rows = { { title = _("Filter"), back = true, id = "clear", link = any and _("Clear") or nil, run = function()
            for _i, f in ipairs(filters) do f.from.selected = nil end
            o.on_clear()
        end } }
        for _i, f in ipairs(filters) do
            rows[#rows + 1] = { label = f.name, chips = f.options, selected = f.from.selected,
                pick = function(id) f.from.selected = id f.from.on_pick(id) end }
        end
        return rows
    end

    return AdjustSheet.show{ pages = pages }
end

return ViewSheet
