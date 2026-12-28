-- Run from the plugin folder: luajit tests/view_sheet_test.lua
-- What the sheet of the adjust button has (ui/view_sheet.lua): its lines tell what is chosen, and each tap reaches the screen.
package.path = "./?.lua;" .. package.path
package.preload["lumina.i18n"] = function() return function(s) return s end end
package.preload["lumina.data.booktype"] = function() return { label = function(id) return "type " .. id end } end
package.preload["lumina.ui.book_state"] = function() return { ICONS = { reading = "book-open", onhold = "circle-pause" } } end
local pages
package.preload["lumina.ui.adjust_sheet"] = function() return { show = function(o) pages = o.pages return o end } end
local ViewSheet = require("lumina.ui.view_sheet")

local function row(page, id)
    for _i, r in ipairs(pages[page]()) do
        if r.id == id then return r end
        for _j, x in ipairs(r.choices or r.chips or {}) do
            if x.id == id then return { run = function() return r.pick(r.selected ~= id and id or nil) end, on = r.selected == id } end
        end
    end
end
local function ids(page)
    local out = {}
    for _i, r in ipairs(pages[page]()) do
        for _j, x in ipairs(r.choices or r.chips or { r }) do out[#out + 1] = x.id end
    end
    return table.concat(out, " ")
end
local function check(want, got) assert(got == want, tostring(got) .. "   and not   " .. tostring(want)) end

-- ── A tab of Home ──
local did = {}
local function note(name) return function(...) did[#did + 1] = name .. " " .. table.concat({ tostring((...)), tostring((select(2, ...))) }, " ") end end
local function last() return did[#did] end
local same, applies = "other", true
local function home(more)
    local o = {
        title = "Library",
        layout = {
            selected = "grid", on_pick = note("view"),
            format = { selected = "rows", on_pick = note("format"), applies = function() return applies end },
            case = { on = false, on_pick = note("case") },
            all = { state = function() return same end, apply = function() note("all")() return 6 end, undo = note("undo") },
        },
        status = { on_pick = note("status") }, kind = { list = { "book" }, on_pick = note("kind") }, lang = { list = { "EN", "PT" }, on_pick = note("lang") },
        sort = {}, alpha = {}, on_order = note("order"), on_clear = note("clear"),
    }
    for k, v in pairs(more or {}) do o[k] = v end
    ViewSheet.show(o)
    return o
end
home()
check("grid list case sort filter all", ids("main"))
check("Usual order", row("main", "sort").value) check("No filter", row("main", "filter").value)
row("main", "case").run() check("case true nil", last()) check(true, row("main", "case").on)
row("main", "list").run() check("view list nil", last())
check("grid list rows dense roomy sort filter all", ids("main"))      -- (the format is for lists, the case for grids)
row("main", "dense").run() check("format dense nil", last()) check(true, row("main", "dense").on)
applies = false check("grid list sort filter all", ids("main")) applies = true

-- the timeline: only where the screen has it, and only for a grid; the other grids have nothing to choose. It has its own order,
-- which is said, and is not given to the other tabs
local open = true
local with = home()
with.layout.timeline = { on = false, on_pick = note("timeline"), applies = function() return open end }
check("grid list usual timeline case sort filter all", ids("main")) check(true, row("main", "usual").on)
row("main", "timeline").run() check("timeline true nil", last()) check(true, row("main", "timeline").on)
check("grid list usual timeline case filter", (ids("main"):gsub(" nil", "")))
local said = {}
for _i, r in ipairs(pages.main()) do if r.quiet then assert(not r.run and not r.to) said[#said + 1] = r.name .. "=" .. tostring(r.value) end end
check("Sort=By date, The timeline is only for this tab=nil", table.concat(said, ", "))
open = false check("grid list case sort filter all", ids("main")) open = true      -- (no folder is open)
row("main", "usual").run() check("timeline false nil", last()) check("grid list usual timeline case sort filter all", ids("main"))
row("main", "timeline").run() row("main", "list").run() check("grid list sort filter all", (ids("main"):gsub("rows dense roomy ", "")))
home() check("grid list case sort filter all", ids("main"))

-- the orders are one list: one at a time
check("usual recent oldest added_newest added_oldest az za", ids("sort"):gsub("^ ", ""))
check(true, row("sort", "usual").checked)
row("sort", "added_newest").run() check("order added_newest nil", last()) check("Added last", row("main", "sort").value)
row("sort", "za").run() check("order nil za", last()) check("From Z to A", row("main", "sort").value)
local n = #did row("sort", "za").run() check(n, #did)      -- (it is that one already)
row("sort", "usual").run() check("order nil nil", last())

-- the order of a list where none was chosen has its own name when it is one of the others, and is there only once
home({ usual = "added_newest" })
check("recent oldest added_newest added_oldest az za", ids("sort"):gsub("^ ", ""))
check("Added last", row("main", "sort").value) check(true, row("sort", "added_newest").checked)
n = #did row("sort", "added_newest").run() check(n, #did)
row("sort", "az").run() check("order nil az", last()) check(false, row("sort", "added_newest").checked)
row("sort", "added_newest").run() check("order nil nil", last()) check("Added last", row("main", "sort").value)      -- (none chosen, again)
home({ usual = "az", sort = { selected = "recent" } }) check("Read last", row("main", "sort").value)
row("sort", "az").run() check("order nil nil", last()) check("From A to Z", row("main", "sort").value)
row("sort", "za").run() check("order nil za", last())
home()

-- the filters: a second tap takes one off, and Clear all of them at once
check("reading unread finished onhold EN PT", ids("filter"):gsub("^clear ", ""))      -- (only one type of file: nothing to choose)
row("filter", "unread").run() check("status unread nil", last())
row("filter", "PT").run() check("lang PT nil", last()) check("Unread, PT", row("main", "filter").value)
row("filter", "PT").run() check("lang nil nil", last()) check("Unread", row("main", "filter").value)
check("Clear", pages.filter()[1].link)
n = #did pages.filter()[1].run() check("clear nil nil", last()) check(n + 1, #did)
check("No filter", row("main", "filter").value) check(nil, pages.filter()[1].link)

-- in every tab: a button and not a state, that can be undone
row("main", "all").run() check("all nil nil", last())
local done = row("main", "undo") check("Done: 6 tabs are like this", done.name) check(nil, row("main", "all"))
done.run() check("undo nil nil", last()) assert(row("main", "all") and not row("main", "undo"))
row("main", "all").run() row("main", "grid").run() assert(row("main", "all"), "another view: it can be used again")
same = "same" local quiet = pages.main() quiet = quiet[#quiet]
assert(quiet.quiet and not quiet.run and quiet.name == "All the tabs are like this", "nothing to do: it only says so") same = "other"

-- ── What a screen does not have ──
local o = home({ arranges = function() return false end })
check("grid list case all", ids("main"))
o.layout.folders = { name = "Show", icon = "home", selected = "volumes", options = { { id = "volumes", label = "Next volumes" }, { id = "picks", label = "Random picks" } }, on_pick = note("folders") }
check("Next volumes", row("main", "folders").value)
row("folders", "picks").run() check("folders picks nil", last()) check("Random picks", row("main", "folders").value)
home({ kind = { list = { "book" }, selected = "comic", on_pick = note("kind") } })
check("type comic", row("main", "filter").value) assert(row("filter", "comic"), "one that is chosen can be cleared, also when no book has it any more")

-- Recent has its parts in the place of the status
local wants = home({ parts = { selected = { reading = true }, on_pick = note("parts") } })
wants.status = nil
check("Reading", row("main", "parts").value)
row("parts", "finished").run() check("parts finished true", last()) check("Reading, Finished books", row("main", "parts").value)
row("parts", "reading").run() check("parts reading false", last()) row("parts", "finished").run() check("One list", row("main", "parts").value)

-- ── The Library, and a new collection ──
ViewSheet.show{ layout = { selected = "names", names = true, on_pick = note("view") }, sort = { selected = "shortest", more = true }, alpha = { selected = "az" },
    rating = { selected = "4", on_pick = note("rating") }, on_order = note("order"), on_clear = note("clear") }
check("grid list names sort filter", ids("main")) check("Shortest", row("main", "sort").value) check("4 \226\152\133 or more", row("main", "filter").value)
check("usual recent oldest added_newest added_oldest az za author rating shortest longest", ids("sort"):gsub("^ ", ""))
ViewSheet.show{ layout = { selected = "grid", on_pick = note("view") }, alpha = { selected = "za", always = true }, on_order = note("order") }
check("az za", ids("sort"):gsub("^ ", "")) check("From Z to A", row("main", "sort").value)      -- (always in an order)
-- a list of authors: orders of its own, always one of them, and how much of each was read in the place of the status of the books
local list = { layout = { selected = "grid", on_pick = note("view") }, sort = { selected = "nearest", groups = true }, alpha = { always = true }, on_order = note("order"),
    state = { on_pick = note("state") }, kind = { list = { "book" }, on_pick = note("kind") }, lang = { list = { "EN", "PT" }, on_pick = note("lang") }, on_clear = note("clear") }
ViewSheet.show(list)
check("recent oldest added_newest added_oldest az za most nearest", ids("sort"):gsub("^ ", "")) check("Closest to the end", row("main", "sort").value)
row("sort", "most").run() check("order most nil", last()) row("sort", "az").run() check("order nil az", last())
check("todo begun done EN PT", ids("filter"):gsub("^clear ", "")) check("No filter", row("main", "filter").value)
row("filter", "begun").run() check("state begun nil", last()) check("Under way", row("main", "filter").value)
row("filter", "done").run() check("All read", row("main", "filter").value) pages.filter()[1].run() check("clear nil nil", last()) check("No filter", row("main", "filter").value)
for _i, id in ipairs({ "recent", "oldest", "added_newest", "added_oldest", "az", "za", "most", "nearest" }) do assert(#ViewSheet.orderLabel(id) > 0) end
ViewSheet.show{ title = "Sort & Filter", status = { on_pick = note("status") }, sort = {}, alpha = {}, on_order = note("order"), on_clear = note("clear") }
check("sort filter", ids("main"):gsub("^ ", ""))
print("ok")
