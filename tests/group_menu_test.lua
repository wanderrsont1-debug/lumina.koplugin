-- Run from the plugin folder: luajit tests/group_menu_test.lua
-- What the menu of a folder offers to read: the book that is open, else the next volume, else one at random.
local state, times = {}, {}
package.loaded["lumina.i18n"] = function(s) return s end
package.loaded["lumina.data.genre_icons"] = {}
package.loaded["lumina.data.pins"] = { has = function() return false end }
package.loaded["lumina.ui.action_icon"] = {}
package.loaded["lumina.ui.group_card"] = {}
package.loaded["lumina.ui.library_shelf"] = { bookMeta = function(file) return { title = file:upper() } end }
package.loaded["lumina.data.mybooks"] = {
    resolve = function(entries)
        for _i, e in ipairs(entries) do e.status, e.percent = state[e.file] or "unread", 0.42 end
    end,
    openedTimes = function() return times end,
}
local Menu = dofile("lumina/ui/group_menu.lua")

local function row(files, in_order, read)
    state, times = {}, {}
    local list, at = {}, 0
    for name, s in files:gmatch("(%w+)(%p?)") do
        at = at + 1
        list[at] = name
        state[name] = ({ ["+"] = "finished", ["~"] = "reading", ["!"] = "on_hold" })[s]
        if s == "~" then times[name] = at end
    end
    local item, summary = Menu.reading({}, list, in_order)
    local want = (#list == 1 and "1 book" or #list .. " books")
        .. (read == 1 and " \u{00B7} 1 read" or read and " \u{00B7} " .. read .. " read" or "")
    assert(summary == want, files .. ": " .. summary .. ", not " .. want)
    return item and item.text .. (item.note and ": " .. item.note or "")
end
local function is(got, want) assert(got == want, tostring(got) .. ", not " .. tostring(want)) end

is(row("a b c", true), "Read the next one: A")
is(row("a+ b c", true, 1), "Read the next one: B")
is(row("a b+ c", true, 1), "Read the next one: C")          -- (after the last that was read)
is(row("a b c+", true, 1), "Read the next one: A")          -- (the last one was read: what is left)
is(row("a+ b~ c", true, 1), "Continue: B, 42%")
is(row("a~ b~ c", true), "Continue: B, 42%")                -- (the last that was opened)
is(row("a+ b+", true, 2), nil)
is(row("a b c+", false, 1), "Pick a book at random: 2 to read")
is(row("a", false), "Pick a book at random: 1 to read")
is(row("a~ b", false), "Continue: A, 42%")
is(row("a+ b!", false, 1), nil)                             -- (one that was put aside is not offered)
is(row("", false), nil)
print("menu of a folder: ok")
