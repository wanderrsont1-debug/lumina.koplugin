-- Run from the plugin folder: luajit tests/group_menu_test.lua
-- What the menu of a folder offers to read: the book that is open, else the next volume, else one at random. And the
-- order of the menu of an author, a series and a genre.
local state, times = {}, {}
package.loaded["lumina.i18n"] = function(s) return s end
local own_icon
package.loaded["lumina.data.genre_icons"] = { chosen = function() return own_icon end, of = function() return "tag" end }
package.loaded["lumina.data.pins"] = { has = function() return false end }
package.loaded["lumina.ui.action_icon"] = { path = function(spec) return spec end }
package.loaded["lumina.ui.group_card"] = { mark = function() return "tag" end }
local shown
package.loaded["lumina.ui.book_menu"] = { show = function(o) shown = o end }
package.loaded["lumina.ui.library_shelf"] = { bookMeta = function(file) return { title = file:upper() } end }
package.loaded["lumina.data.mybooks"] = {
    resolve = function(entries)
        for _i, e in ipairs(entries) do e.status, e.percent = state[e.file] or "unread", 0.42 end
    end,
    openedTimes = function() return times end,
}
-- (what it says of a group is tested in group_progress_test.lua)
package.loaded["lumina.ui.group_progress"] = {
    of = function(files)
        local read = 0
        for _i, file in ipairs(files) do read = read + (state[file] == "finished" and 1 or 0) end
        return read > 0 and { read = read } or nil
    end,
    words = function(p, total) return p and p.read .. " of " .. total or total .. " books" end,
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
    local want = read and read .. " of " .. #list or #list .. " books"
    assert(summary == want, files .. ": " .. summary .. ", not " .. want)
    local _item, plain = Menu.reading({}, list, in_order, true)
    assert(plain == #list .. " books", "the books in no collection are nothing to finish")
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

-- A tile is in brackets. Pin is always the first one, and Collections the second.
local function menu(kind, more)
    state, times = {}, {}
    local group = { kind = kind, name = "x", title = "X", files = { "a", "b" }, anchor = "there", near = 7 }
    for k, v in pairs(more or {}) do group[k] = v end
    Menu.show({}, group)
    assert(shown.anchor == "there" and shown.near == 7, "it knows where it goes")
    is(shown.header.title .. ", " .. shown.header.subtitle, #group.files == 0 and "X, 0 books" or "X, 2 books")
    local out = {}
    for i, item in ipairs(shown.items) do out[i] = item.tile and "[" .. item.text .. "]" or item.text end
    return table.concat(out, " ")
end
is(menu("series"), "Read the next one [Pin] [Collections]")
is(menu("authors"), "Pick a book at random [Pin] [Collections]")
is(menu("authors", { unknown = true }), "Pick a book at random [Collections]")
is(menu("authors", { files = {} }), "[Pin]")
is(menu("genres"), "Pick a book at random [Pin] [Collections] [Icon]")
own_icon = "lumina:sword"
is(menu("genres"), "Pick a book at random [Pin] [Collections] [Icon] Back to the automatic icon")

-- Its header says what the card says, also when a filter leaves some of its books out.
local function header(more)
    state = { a = "finished", b = "finished" }
    local group = { kind = "authors", name = "x", files = { "a" }, all = { "a", "b", "c" } }
    for k, v in pairs(more) do group[k] = v end
    Menu.show({}, group)
    return shown.header.subtitle
end
is(header({}), "2 of 3")
is(header({ plain = true }), "3 books")
is(header({ unknown = true }), "3 books")
print("menu of a folder: ok")
