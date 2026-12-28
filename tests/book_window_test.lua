-- Run from the plugin folder: luajit tests/book_window_test.lua
-- The pages of the window of a book (ui/book_page.lua, book_edit.lua, book_notes.lua, on ui/book_kit.lua), from a phone to a
-- big reader held sideways, with little and with a lot to say: nothing is drawn out of the screen, no text is over another
-- one, what can be tapped is on the page, and a tap changes only a small part of the panel.
package.path = "./?.lua;" .. package.path
local function U(n) return math.floor(n * 2 + 0.5) end
local screen = { w = U(649), h = U(865), getWidth = function(s) return s.w end, getHeight = function(s) return s.h end, isColorEnabled = function() return false end }
local G = {}
G.__index = G
G.__eq = function(a, b) return a.x == b.x and a.y == b.y and a.w == b.w and a.h == b.h end
function G:new(o) return setmetatable(o, self) end
local function box(w, h) return { getSize = function() return { w = math.floor(w), h = math.floor(h) } end, free = function() end } end
local function width(str, size) return math.ceil(#(tostring(str):gsub("[\128-\191]", "")) * size * 1.05) end
local function text(str, size, o)
    local w, h = width(str, size), math.ceil(size * 2.7)
    if o and o.max_width then w = math.min(w, math.floor(o.max_width)) end
    assert(w > 0 or str == "", "no room at all for " .. tostring(str))
    return { text = str, getSize = function() return { w = w, h = h } end, free = function() end }
end
local function fit(str, sizes, w, o)
    for _i, s in ipairs(sizes) do local t = text(str, s, o) if t:getSize().w <= w then return t end end
    return text(str, sizes[#sizes], { max_width = w })
end
local function lines(str, size, w)
    local n = 0
    for para in (str .. "\n"):gmatch("(.-)\n") do n = n + math.max(1, math.ceil(width(para, size) * 1.08 / w)) end
    return n
end
local function paragraph(o)
    local lh = math.ceil(o.face * 2.9)
    local n = lines(o.text, o.face, o.width)
    local h = o.height or n * lh
    return { text = o.text, getSize = function() return { w = o.width, h = h } end,
        getLineHeight = function() return lh end, free = function() end, scrollDown = function() end }
end
local placed
local icons = {}
local covers = 1       -- which version of the cover
local fakes = {
    ["device"] = { screen = screen }, ["ui/geometry"] = G,
    ["ffi/blitbuffer"] = { Color8 = function(n) return n end, COLOR_WHITE = 255, COLOR_BLACK = 0 },
    ["ui/widget/container/framecontainer"] = { new = function(_, o) return o end },
    ["ui/widget/textwidget"] = {},
    ["ui/widget/textboxwidget"] = { new = function(_, o) return paragraph(o) end },
    ["ui/widget/scrolltextwidget"] = { new = function(_, o) return paragraph(o) end },
    ["ui/widget/widget"] = { extend = function(_, class) class.__index = class function class:new(o) return setmetatable(o, self) end return class end },
    ["ui/widget/horizontalgroup"] = { new = function(_, o)
        local w, h, s = 0, 0, ""
        for _i, part in ipairs(o) do local z = part:getSize() w, h, s = w + z.w, math.max(h, z.h), s .. part.text end
        return { text = s, getSize = function() return { w = w, h = h } end, free = function() end }
    end },
    ["lumina.i18n"] = function(s) return s end,
    ["lumina.ui.home_kit"] = { U = U, text = text, fit = fit, icon = function(name, size) if name then icons[name] = true end return box(size, size) end,
        days = function(n) return n .. " days" end, bar = function(w, h) return box(w, h) end, titleLine = function(str, sizes, w) return fit(str, sizes, w) end,
        title = function(str, tries, w)
            for i, try in ipairs(tries) do
                local n = lines(str, try[1], w)
                if n <= try[2] or i == #tries then return paragraph{ text = str, face = try[1], width = w, height = math.ceil(try[1] * 2.9) * math.min(n, try[2]) }, n > try[2] end
            end
        end,
        duration = function(s) return math.floor(s / 3600) .. " h " .. math.floor(s % 3600 / 60) .. " min" end },
    ["lumina.ui.widgets"] = setmetatable({
        fitText = function(str, sizes, w) return fit(str, sizes, w) end, face = function(n) return n end, titleFace = function(n) return n end, secondaryFace = function(n) return n end,
    }, { __index = function() return function() return box(U(20), U(20)) end end }),
    ["lumina.ui.canvas"] = { of = function(w, h)
        placed = {}
        local c = {}
        function c:put(item, x, y)
            local s = item:getSize()
            assert(x >= 0 and y >= 0 and x + s.w <= w + 1 and y + s.h <= h + 1, ("out of the screen: %s at %d,%d (%dx%d) in %dx%d"):format(tostring(item.text), x, y, s.w, s.h, w, h))
            if item.text and item.text ~= "" then placed[#placed + 1] = { text = item.text, x = x, y = y, w = s.w, h = s.h } end
            return s.w, s.h
        end
        function c:box(x, y, bw, bh) assert(x >= 0 and y >= 0 and x + bw <= w + 1 and y + bh <= h + 1, "a box out of the screen") end
        return c
    end },
    ["lumina.ui.charts"] = { bars = function(w, h, o) assert(h > U(30), "no room for the bars") return box(w, h), w / #o.items end },
    ["lumina.ui.rounded"] = { cover = function(_, w, h) return box(w, h) end },
    ["lumina.data.covers"] = { version = function() return covers end },
    ["lumina.ui.book_state"] = { ICONS = {} },
    ["lumina.data.dates"] = { duration = function(s) return math.floor(s / 3600) .. " h " .. math.floor(s % 3600 / 60) .. " min" end, short = function() return "30 nov" end, inline = function(s) return s end, format = function() return "Wed" end },
    ["lumina.data.mybooks"] = { formatSize = function() return "1.2 MB" end },
    ["lumina.data.metadata"] = { languageName = function() return "Portuguese" end },
    ["lumina.data.book_facts"] = { plain = function(s) return s end, words = function(s) return { s } end },
    ["lumina.ui.book_fields"] = { fieldLabel = function(key) return key end },
    ["lumina.data.annotations"] = { colorName = function(c) return c end, resolveColor = function(c) return c end, formatDate = function(d) return d end },
    ["lumina.ui.file_actions"] = {}, ["lumina.ui.share_image"] = {},
}
for name, fake in pairs(fakes) do package.preload[name] = function() return fake end end
local BookKit = require("lumina.ui.book_kit")
local BookPage, BookEdit, Notes = require("lumina.ui.book_page"), require("lumina.ui.book_edit"), require("lumina.ui.book_notes")

local function say(n) return (("the words of a book that has a good deal to say about itself "):rep(math.ceil(n / 63))):sub(1, n) end
local function week() local out = {} for i = 1, 7 do out[i] = { seconds = i * 600, label = "S", ts = i, pages = i, today = i == 7 } end return out end
local BOOKS = {
    reading = { facts = { title = "Dracula", authors = "Bram Stoker", percent = 0.62, pages = 488, page = 302, left = 18900, synopsis = say(360), words = { "Horror", "Classic" }, notes = 6, collections = 1,
        stats = { seconds = 30720, days = 18, pages = 302, first = 1, last = 2, week = week() } }, rv = { status = "reading", rating = 4 } },
    long = { facts = { title = say(180), authors = say(120), series = say(90), index = "12", percent = 0.99, pages = 1488, page = 1470, left = 189000, synopsis = say(3000), words = { say(30), say(20), say(24), say(28) }, notes = 160, collections = 12,
        page_kind = "metadata", stats = { seconds = 930720, days = 118, pages = 1302, first = 1, last = 2, week = week() } }, rv = { status = "reading", rating = 5, favorite = true, note = say(900) } },
    done = { facts = { title = "Dune", authors = "Frank Herbert", series = "Dune", index = "1", percent = 1, pages = 680, synopsis = say(200), words = { "Science fiction" }, collections = 0,
        stats = { seconds = 68340, days = 29, pages = 680, first = 1, last = 2, week = {} } }, rv = { status = "finished", rating = 0, note = "I liked it." } },
    new = { facts = { title = "Emma", authors = "Jane Austen", percent = 0, words = {}, collections = 0, synopsis = say(700) }, rv = { status = "unread", rating = 0 },
        estimate = { seconds = 43200, days = 24, minutes = 30, ends = 1 } },
    bare = { facts = { title = "file.pdf", percent = 0, words = {}, collections = 0 }, rv = { status = "unread", rating = 0 } },
}
local SIZES = { { 490, 980 }, { 540, 720 }, { 600, 800 }, { 649, 865 }, { 759, 1012 }, { 800, 600 }, { 865, 649 }, { 1012, 759 } }

-- What was put on the page: no text over another one (a line has air over and under it, which can be shared).
local function check(what, page)
    for i, a in ipairs(placed) do
        for j = i + 1, #placed do
            local b = placed[j]
            local across = math.min(a.x + a.w, b.x + b.w) - math.max(a.x, b.x)
            local down = math.min(a.y + a.h * 0.8, b.y + b.h * 0.8) - math.max(a.y + a.h * 0.2, b.y + b.h * 0.2)
            assert(across <= 2 or down <= 0, ("%s: %q is over %q"):format(what, a.text:sub(1, 40), b.text:sub(1, 40)))
        end
    end
    for _i, s in ipairs(page.spots) do
        local r = s.rect
        assert(r.w > 0 and r.h > 0 and r.x + r.w > 0 and r.y + r.h > 0 and r.x < screen.w and r.y < screen.h, what .. ": nobody can tap " .. s.name)
    end
end
local function spot(page, name) for _i, s in ipairs(page.spots) do if s.name == name then return s end end end
local function said(what) for _i, t in ipairs(placed) do if t.text:find(what, 1, true) then return true end end return false end
local function count(page) local n = 0 for _k in pairs(page.zones) do n = n + 1 end return n end

for _i, size in ipairs(SIZES) do
    screen.w, screen.h = U(size[1]), U(size[2])
    local at = size[1] .. "x" .. size[2]
    for name, book in pairs(BOOKS) do
        local what = name .. " on " .. at
        local win = { file = "/books/a.epub", facts = book.facts, rv = book.rv, estimate = book.estimate, plugin_buttons = {}, meta = { custom = { title = "x", series = name == "long" and "x" or nil } } }
        local _w, page = BookPage.build(win)
        check(what, page)
        for _j, button in ipairs({ "read", "status", "star:1", "heart", "annotations", "review", "collections", "edit", "close", "cover" }) do assert(spot(page, button), what .. ": where is " .. button) end
        if book.facts.synopsis then
            win.syn_page = 1
            _w, page = BookPage.synopsis(win)
            check(what .. ", synopsis", page)
        end
        -- Edit: with nothing corrected, and with the two buttons that come then; and More options with many plugins
        for _j, corrected in ipairs({ false, true }) do
            function win:corrected() return corrected, corrected end
            function win:metaValue(key) return ({ title = book.facts.title, authors = book.facts.authors, series = book.facts.series, series_index = book.facts.index, description = book.facts.synopsis,
                keywords = book.facts.words[1], language = "pt", publisher = name == "long" and say(80) or nil, year = "1897" })[key] end
            _w, page = BookEdit.build(win)
            check(what .. ", edit", page)
            assert(spot(page, "field:isbn") and spot(page, "file:delete") and spot(page, "options") and spot(page, "online"))
            assert((spot(page, "write") ~= nil) == corrected and (spot(page, "restore") ~= nil) == corrected)
        end
        if name == "long" then for i = 1, 17 do win.plugin_buttons[i] = { text = say(40), enabled = i ~= 3 } end end
        win.sp_effective, win.sp_own = "koreader", name == "long"
        _w, page = BookEdit.options(win)
        check(what .. ", options", page)
    end
    -- The annotations: many, long ones, and none
    local win = setmetatable({ file = "/books/a.epub", dimen = {} }, { __index = Notes })
    for _j, n in ipairs({ 0, 1, 6, 40 }) do
        local all, counts = {}, { all = n, highlight = 0, note = 0, bookmark = 0, styles = {} }
        for i = 1, n do
            local mark = i % 5 == 0
            all[i] = { kind = mark and "bookmark" or "highlight", style = not mark and (i % 2 == 0 and "underline" or "normal") or nil, color = "yellow", text = not mark and say(i == 1 and 2400 or i * 23) or nil,
                note = i % 3 == 1 and say(i == 1 and 1500 or 60) or nil, chapter = i % 4 ~= 0 and say(i == 2 and 90 or 20) or nil, page = i, date = "December 1, 2026" }
            counts[all[i].kind] = counts[all[i].kind] + 1
            if all[i].note then counts.note = counts.note + 1 end
            if not mark then counts.styles[all[i].style] = 1 end
        end
        win.ann_all, win.ann_list, win.ann_counts, win.ann_filter, win.ann_starts, win.ann_page, win.ann_heights = all, all, counts, {}, { 1 }, 1, nil
        local seen, _w, page = 0, nil, nil
        repeat      -- every page of the list, until there is no more: each one is on it once
            _w, page = win:buildAnnotations()
            check("annotations on " .. at, page)
            for i = seen + 1, n do if spot(page, "note:" .. i) then seen = i else break end end
            local more = win.ann_more and n > 0
            win.ann_page = win.ann_page + 1
        until not more
        assert(seen == n, ("the list shows %d of %d on %s"):format(seen, n, at))
        for i = 1, math.min(n, 6) do
            win.ann_idx, win.ann_part = i, 1
            _w, page = win:buildAnnotation()
            check("annotation " .. i .. " on " .. at, page)
            assert(spot(page, "open") and (spot(page, "picture") ~= nil) == (all[i].text ~= nil))
        end
    end
end

-- ── A tap, and what of the panel it asks for ──
screen.w, screen.h = U(649), U(865)
local function share(name, change)
    local book = BOOKS[name]
    local win = { file = "/books/a.epub", facts = book.facts, rv = {}, estimate = book.estimate }
    for k, v in pairs(book.rv) do win.rv[k] = v end
    local _w, before = BookPage.build(win)
    assert(#BookKit.changed(before.zones, before.zones) == 0 and count(before) > 5)
    change(win)
    local _w2, after = BookPage.build(win)
    local rects, area = BookKit.changed(before.zones, after.zones), 0
    for _i, r in ipairs(rects) do area = area + r.w * r.h end
    return area / (screen.w * screen.h), #rects
end
local area, n = share("reading", function(win) win.rv.rating = 2 end)
assert(n == 1 and area < 0.015, "a star is only the stars")
area, n = share("reading", function(win) win.rv.favorite = true end)
assert(n == 1 and area < 0.005, "the heart is only the heart")
area = share("reading", function(win) win.day = 3 end)
assert(area < 0.25, "a day is only the week")
assert(said("Wed, 30 nov"), "and it says which day it is")
-- a synopsis that is cut says so with the arrow of the other links, which is an icon and not a letter
icons = {}
share("long", function() end)
assert(said("Read it all") and icons["chevron-right"] and not said("\226\128\186"), "the arrow of Read it all")
-- (a book that was written into, or read again: its cover comes a moment later)
area, n = share("reading", function() covers = 2 end)
assert(n == 1 and area > 0.03 and area < 0.12, "a cover that comes late is only the cover")
assert(BookKit.changed(nil, {}) == nil and BookKit.changed({}, {}) == nil, "two pages with nothing in common: all of it")
local r = function(x, y) return { rect = G:new{ x = x, y = y, w = 10, h = 10 }, key = "a" } end
local all = BookKit.changed({ a = r(0, 0), b = r(50, 50), c = r(90, 0) }, { d = r(20, 0) })
assert(#all == 1 and all[1].w == 100 and all[1].h == 60, "many parts go in one")
