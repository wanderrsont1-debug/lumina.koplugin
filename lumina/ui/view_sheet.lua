-- lumina/ui/view_sheet.lua — Lumina
-- The Adjust sheet of Home and Library, the same on both: View (Grid / List, and
-- Names in the Library) and, for a list, its format (Normal / Compact / Roomy: see book_row.lua),
-- then a Sort & Filter section with Status (Reading / Unread / Finished / On hold), Sort (Recent, Oldest, Newest added, Oldest added) and, side by
-- side, Alphabetical (A-Z / Z-A) and Language (only when the library has more
-- than one). Every part is optional: pass only what the screen has.
--
--   ViewSheet.show{
--       layout = { selected = "grid", names = true, on_pick = function(id) end,  -- names: offer it too
--                  on_format = function() end,    -- optional: offers the format of the lists, saved before it is called;
--                                                 -- cases: and for a grid, the series in a case; folders: and how
--                                                 -- the folders are shown, "home_folders" or "library_folders"
--                  all = { is_on = function() end, on_pick = function() end } },  -- optional: the same view everywhere
--       status = { selected = nil,    on_pick = function(id) end },  -- id or nil
--       parts  = { selected = { reading = true }, on_pick = function(id, on) end },  -- Recent, in the place of the
--                                    status: which parts it has ("reading", "onhold", "finished"); "Clear all" leaves them
--       kind   = { list = { "book", "document" }, selected = nil, on_pick = function(id) end },
--       rating = { selected = nil,    on_pick = function(id) end },  -- "5", "4", "3" (or more), "none" or nil
--       sort   = { selected = nil, more = true, on_pick = function(id) end },  -- id or nil; more: also
--                                    by author, rating and length
--       alpha  = { selected = nil,    on_pick = function(id) end, toggle = true },
--       lang   = { list = { "EN", "ES" }, selected = nil, on_pick = function(id) end },
--       on_clear = function() end,   -- optional: "Clear all" (sorts and filters)
--       arranges = function() end,   -- optional: false while there is nothing to sort or filter (that part is not shown)
--   }
--
-- status, kind, sort, alpha and lang are toggles: tapping the chosen one again clears
-- it (on_pick gets nil). With no status chosen, every book shows.

local _ = require("lumina.i18n")
local OptionSheet = require("lumina.ui.option_sheet")
local BookType = require("lumina.data.booktype")
local LuminaPrefs = require("lumina.data.prefs")

local ViewSheet = {}

-- The options are made when the sheet opens, so they follow the language.
local function statusOptions()
    return {
        { id = "reading",  label = _("Reading") },
        { id = "unread",   label = _("Unread") },
        { id = "finished", label = _("Finished") },
        { id = "onhold",   label = _("On hold") },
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

local function sortOptions(more)
    local out = {
        { id = "recent",       label = _("Recent") },
        { id = "oldest",       label = _("Oldest") },
        { id = "added_newest", label = _("Newest added") },
        { id = "added_oldest", label = _("Oldest added") },
    }
    if more then
        out[#out + 1] = { id = "author",   label = _("Author") }
        out[#out + 1] = { id = "rating",   label = _("Best rated") }
        out[#out + 1] = { id = "shortest", label = _("Shortest") }
        out[#out + 1] = { id = "longest",  label = _("Longest") }
    end
    return out
end

local function alphaOptions()
    return {
        { id = "az", label = _("A-Z") },
        { id = "za", label = _("Z-A") },
    }
end

function ViewSheet.show(o)
    local rows = {}
    if o.layout then
        local layouts = {
            { id = "grid", label = _("Grid"), icon = "grid" },
            { id = "list", label = _("List"), icon = "list" },
        }
        if o.layout.names then layouts[3] = { id = "names", label = _("Names"), icon = "type" } end
        local all = o.layout.all
        local view, everywhere = { options = layouts, selected = o.layout.selected }, nil
        function view.on_pick(id)
            o.layout.on_pick(id)
            if everywhere then everywhere.selected = all.is_on() and "all" or nil end
        end
        rows[#rows + 1] = view
        if o.layout.on_format then
            rows[#rows + 1] = {
                label = _("List format"), shown = function() return view.selected == "list" end,
                options = {
                    { id = "rows",  label = _("Normal") },
                    { id = "dense", label = _("Compact list") },
                    { id = "roomy", label = _("Roomy list") },
                },
                selected = LuminaPrefs.choice("list_look"),
                on_pick = function(id)
                    LuminaPrefs.set("list_look", id)
                    o.layout.on_format()
                end,
            }
        end
        if all then
            everywhere = {
                options = { { id = "all", label = _("Use in all tabs"), icon = "check" } },
                selected = all.is_on() and "all" or nil, on_pick = all.on_pick,
            }
            rows[#rows + 1] = everywhere
        end
        local function inGrid() return view.selected == "grid" end
        if o.layout.on_format and o.layout.cases then
            rows[#rows + 1] = {
                shown = inGrid, toggle = true, stays = true,
                options = { { id = "case", label = _("Series in a case"), icon = "square-library" } },
                selected = LuminaPrefs.get("series_case") and "case" or nil,
                on_pick = function(id)
                    LuminaPrefs.set("series_case", id == "case")
                    o.layout.on_format()
                end,
            }
        end
    end
    if o.layout and o.layout.folders then
        local at_home = o.layout.folders == "home_folders"
        local view = {
            label = at_home and _("Home tab") or _("Folders"),
            options = at_home and {
                { id = "mixed",    label = _("Normal") },
                { id = "continue", label = _("Continue") },
                { id = "queue",    label = _("My queue") },
                { id = "series",   label = _("Your series") },
                { id = "quick",    label = _("Quick pick") },
                { id = "folders",  label = _("Next in each folder") },
            } or {
                { id = "inside", label = _("Normal") },
                { id = "index",  label = _("Index beside the books") },
            },
            selected = LuminaPrefs.choice(o.layout.folders),
        }
        function view.on_pick(id)
            LuminaPrefs.set(o.layout.folders, id)
            o.layout.on_format()
        end
        -- In the Library, beside the format of the list when there is room (the sheet is tall, and a screen held
        -- sideways is not): the two rows are the same, one for each case.
        local format = not at_home and rows[2]
        if format and format.shown then
            local in_list = format.shown
            rows[2] = { cols = { format, view }, shown = in_list }
            rows[#rows + 1] = { cols = { view }, shown = function() return not in_list() end }
        else
            rows[#rows + 1] = view
        end
        if at_home then
            rows[#rows + 1] = {
                shown = function() return view.selected ~= "mixed" end, toggle = true, stays = true,
                options = { { id = "loose", label = _("Books in no folder too"), icon = "check" } },
                selected = LuminaPrefs.get("home_loose") and "loose" or nil,
                on_pick = function(id)
                    LuminaPrefs.set("home_loose", id == "loose")
                    o.layout.on_format()
                end,
            }
        end
    end
    local first = #rows + 1
    -- With a View part, Sort & Filter is a second section under it; on its own
    -- it is the sheet's title (no empty "View" above it).
    if o.layout and (o.status or o.parts or o.kind or o.sort or o.alpha or o.lang) then
        rows[#rows + 1] = { heading = _("Sort & Filter"), clear = true }  -- "Clear all" sits on this line
    end
    if o.status then
        rows[#rows + 1] = {
            label = _("Status"), options = statusOptions(),
            selected = o.status.selected, toggle = true, on_pick = o.status.on_pick,
        }
    end
    if o.parts then
        rows[#rows + 1] = {
            label = _("Show in parts"), multi = true, stays = true,
            options = {
                { id = "reading",  label = _("Reading") },
                { id = "onhold",   label = _("On hold") },
                { id = "finished", label = _("Finished books") },
            },
            selected = o.parts.selected, on_pick = o.parts.on_pick,
        }
    end
    if o.rating then
        rows[#rows + 1] = {
            label = _("Rating"), options = ratingOptions(),
            selected = o.rating.selected, toggle = true, on_pick = o.rating.on_pick,
        }
    end
    if o.kind then
        local list = {}
        local has_selected = false
        for _i, id in ipairs(o.kind.list or {}) do
            list[#list + 1] = { id = id, label = BookType.label(id) }
            if id == o.kind.selected then has_selected = true end
        end
        -- A type that is chosen stays on the sheet, so it can be cleared.
        if o.kind.selected and not has_selected then
            list[#list + 1] = { id = o.kind.selected, label = BookType.label(o.kind.selected) }
        end
        if #list > 1 or o.kind.selected then
            rows[#rows + 1] = {
                label = _("Type"), options = list,
                selected = o.kind.selected, toggle = true, on_pick = o.kind.on_pick,
            }
        end
    end
    if o.sort then
        rows[#rows + 1] = {
            label = _("Sort"), options = sortOptions(o.sort.more),
            selected = o.sort.selected, toggle = true, on_pick = o.sort.on_pick,
        }
    end
    local cols = {}
    if o.alpha then
        cols[#cols + 1] = {
            label = _("Alphabetical"), options = alphaOptions(),
            selected = o.alpha.selected, toggle = o.alpha.toggle ~= false,
            on_pick = o.alpha.on_pick,
        }
    end
    if o.lang then
        local list = {}
        local has_selected = false
        for _i, code in ipairs(o.lang.list or {}) do
            list[#list + 1] = { id = code, label = code }
            if code == o.lang.selected then has_selected = true end
        end
        -- A language that is chosen stays on the sheet, so it can be cleared.
        if o.lang.selected and not has_selected then
            list[#list + 1] = { id = o.lang.selected, label = o.lang.selected }
        end
        if #list > 1 or o.lang.selected then
            cols[#cols + 1] = {
                label = _("Language"), options = list,
                selected = o.lang.selected, toggle = true, on_pick = o.lang.on_pick,
            }
        end
    end
    if #cols > 0 then rows[#rows + 1] = { cols = cols } end
    if o.arranges then
        for i = first, #rows do rows[i].shown = o.arranges end
    end
    return OptionSheet.show{
        title = o.layout and _("View") or _("Sort & Filter"), rows = rows,
        on_clear = o.on_clear,
    }
end

return ViewSheet
