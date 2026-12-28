-- Run from the plugin folder: luajit tests/empty_page_test.lua
-- With no book at all, the shelf and the Library say where Lumina looks for them and how to choose the folder
-- (ui/empty_page.lua); with books, only why this list is empty. And a card with no reading says when it is because KOReader's
-- statistics are turned off (Kit.nothing, ui/home_kit.lua).
package.path = "./?.lua;" .. package.path
local function U(n) return n * 2 end
local books, home, files_tab = {}, nil, true
package.preload["device"] = function() return { screen = { scaleBySize = function(_, n) return U(n) end } } end
package.preload["gettext"] = function() return setmetatable({}, { __call = function(_, s) return "KO:" .. s end }) end
package.preload["lumina.i18n"] = function() return function(s) return s end end
package.preload["lumina.data.library"] = function() return { scan = function() return books end, homeDir = function() return home end } end
package.preload["lumina.data.tabs"] = function() return { isEnabled = function(id) assert(id == "files") return files_tab end } end
package.preload["lumina.ui.home_pages"] = function() return { frame = function(w, h)
    local f = { page = { w = w, h = h, texts = {} } }
    function f.page:put(item, x, y)
        assert(x >= 0 and y >= 0 and x + item.w <= w and y + item.h <= h, "out of the page")
        for _i, t in ipairs(self.texts) do assert(y >= t.y + t.h, "one over the other") end
        item.x, item.y = x, y
        self.texts[#self.texts + 1] = item
    end
    function f:lines(text, size, width, most)
        local lines = 0
        for line in (text .. "\n"):gmatch("(.-)\n") do lines = lines + math.max(1, math.ceil(#line * size / width)) end
        assert(lines <= most, "cut: " .. text)
        return { text = text, w = width, h = lines * size * 2.6 }, lines * size * 2.6
    end
    return f
end } end
local Empty = require("lumina.ui.empty_page")
local function say(w, h)
    local t = {}
    for i, item in ipairs(Empty.build(w or 1144, h or 1200, "No authors found.").texts) do t[i] = item.text end
    return table.concat(t, " | ")
end

local s = say()
assert(s:find("Where are your books?", 1, true) and s:find("open Files", 1, true) == nil and s:find("Open Files", 1, true) and s:find("\"Set as home\"", 1, true), s)
files_tab = false
s = say()
assert(not s:find("Open Files", 1, true) and s:find("KO:Set as HOME folder", 1, true), "that tab is not there: " .. s)
home = "/mnt/us/documents"
s = say()
assert(s:find("No books yet", 1, true) and s:find("\n/mnt/us/documents", 1, true) and not s:find("Files", 1, true), s)
files_tab = true
s = say()
assert(s:find("/mnt/us/documents\n", 1, true) and s:find("open Files", 1, true) and s:find("\"Set as home\"", 1, true), s)
assert(not s:find("No authors", 1, true), "one reason, the first one")
say(540, 420) say(1144, 500)
books = { { file = "/mnt/us/documents/a.epub" } }
assert(say() == "No authors found.", "with books, only why this list is empty: " .. say())

-- the card
local source = assert(io.open("lumina/ui/home_kit.lua")):read("*a")
local there, Kit = true, { message = function(_w, _h, text) return text end }
package.preload["lumina.data.stats"] = function() return { exists = function() return there end } end
assert(loadstring("local Kit, _ = ...\n" .. assert(source:match("\nfunction Kit.nothing%(.-\nend\n"))))(Kit, function(t) return t end)
assert(Kit.nothing(1, 1) == "Nothing to show yet.")
there = false
assert(Kit.nothing(1, 1):find("Turn on KOReader's Reading statistics", 1, true), "it says what to do")
print("ok")
