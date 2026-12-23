-- tests/drawn_cover_test.lua — which design and tone a book without a cover gets (lumina/ui/drawn_cover.lua).
-- Run from the plugin folder: luajit tests/drawn_cover_test.lua
package.path = "./?.lua;" .. package.path
local function stub(name, t) package.preload[name] = function() return t end end
stub("ffi/blitbuffer", { Color8 = function(v) return v end, COLOR_BLACK = 0, COLOR_WHITE = 255 })
stub("device", { screen = { scaleBySize = function(_, n) return n end } })
stub("ui/widget/textwidget", {})
stub("lumina.ui.widgets", {})
local D = require("lumina.ui.drawn_cover")

local n = 0
local function check(ok, what) n = n + 1 assert(ok, what) end

local d1, t1 = D.choose("Dom Casmurro", "Machado de Assis")
local d2, t2 = D.choose("Dom Casmurro", "Machado de Assis")
check(d1 == d2 and t1 == t2, "the same book always gets the same cover")
check((D.choose("Quincas Borba", "Machado de Assis")) == d1, "the books of an author share the design")
check((D.choose("Quincas Borba", "machado de assis")) == d1, "capitals do not matter")
local d3, t3 = D.choose("manual", nil)
check(d3 >= 1 and d3 <= D.COUNT and (t3 == 1 or t3 == 2), "a book without author gets one too")

local designs, tones = {}, { 0, 0 }
for i = 1, 1000 do
    local d, t = D.choose("Livro " .. i, "Autor " .. (i * 7))
    designs[d], tones[t] = (designs[d] or 0) + 1, tones[t] + 1
end
for d = 1, D.COUNT do check((designs[d] or 0) > 120, "design " .. d .. " is used: " .. tostring(designs[d])) end
check(math.min(tones[1], tones[2]) > 350, "both tones are used")
print("drawn_cover_test: " .. n .. " checks ok")
