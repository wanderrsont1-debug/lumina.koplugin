-- Run from the plugin folder: luajit tests/volume_title_test.lua
-- The titles that are cut before their number (ui/volume_title.lua).
package.path = "./?.lua;" .. package.path
local built = 0
local function letters(s) return #(s:gsub("[\128-\191]", "")) end
package.preload["ffi/blitbuffer"] = function() return { Color8 = function(grey) return grey end } end
package.preload["lumina.ui.pictures"] = function() return { paper = function() return 0xFF end } end
package.preload["ui/widget/textwidget"] = function()
    return { new = function(_, o) built = built + 1 o.getSize = function() return { w = letters(o.text) * 10 } end o.free = function() end return o end }
end
package.preload["ui/widget/textboxwidget"] = function()
    return { new = function(_, o)
        local lines, room = {}, 0
        for word in o.text:gmatch("%S+") do
            if #lines == 0 or letters(word) + 1 > room then lines[#lines + 1], room = word, o.width / 10 - letters(word)
            else lines[#lines], room = lines[#lines] .. " " .. word, room - letters(word) - 1 end
        end
        o.vertical_string_list, o.free = lines, function() end
        return o
    end }
end
local V = require("lumina.ui.volume_title")
local function check(want, got) assert(got == want, tostring(got) .. "   and not   " .. tostring(want)) end

-- ── What is the number ──
local function parts(title) local head, tail = V.split(title) return head and head .. " | " .. tail or "none" end
for title, want in pairs({
    ["Spy x Family: a made up family, Vol. 3"] = "Spy x Family: a made up family | Vol. 3",
    ["As Aventuras de Sherlock Holmes: histórias completas - Volume 12"] = "As Aventuras de Sherlock Holmes: histórias completas | Volume 12",
    ["O Senhor dos Anéis (Livro 2)"] = "O Senhor dos Anéis | Livro 2",
    ["Sandman, Tomo 7"] = "Sandman | Tomo 7",
    ["Berserk v03"] = "Berserk | v03",
    ["Turma da Mônica #14"] = "Turma da Mônica | 14",
    ["Revista, NÚMERO 5"] = "Revista | NÚMERO 5",
    ["Naruto 9"] = "Naruto | 9",
    ["Harry Potter, Livro 4: O Cálice de Fogo"] = "Harry Potter | Livro 4\u{2026}",
    ["1984"] = "none", ["Volume 1"] = "none", ["Duna"] = "none", ["Catch-22"] = "none", ["2001: Uma Odisseia no Espaço"] = "none",
    ["As Crônicas de Gelo e Fogo: A Fúria dos Reis"] = "none", ["Os 12 Trabalhos de Hércules"] = "none",
}) do check(want, parts(title)) end

-- ── Where it is cut ──
local face = { size = 18 }
local LONG = "Spy x Family: uma família de mentirinha, Vol. 3"
check(LONG, V.line(LONG, face, 1000))
check("Spy x Family: uma famí\u{2026} Vol. 3", V.line(LONG, face, 300))
check("Spy x\u{2026} 3", V.line(LONG, face, 90))              -- (with little more than "Vol. 3" left, only the number stays)
check("S\u{2026} 3", V.line(LONG, face, 40))
check(LONG, V.line(LONG, face, 20))                    -- (no room for anything: the widget cuts its end)
check("Uma família de mentirinha", V.line("Uma família de mentirinha", face, 100))
for w = 90, 500, 10 do assert(letters(V.line(LONG, face, w)) * 10 <= w, w) end
-- in a box of two lines, whole words; in one line, or when the first word is too long, part of one. Its number never goes to
-- another line without its word
local function together(s) return (s:gsub("Vol%. ", "Vol.\u{00A0}")) end
check(together("Spy x Family: uma família de\u{2026} Vol. 3"), V.box(LONG, face, 200, 2).text)
check(together("Spy x Famil\u{2026} Vol. 3"), V.box(LONG, face, 190, 1).text)
check(together("Extraordi\u{2026} Vol. 3"), V.box("Extraordinariamente longe, Vol. 3", face, 170, 1).text)
check(together(LONG), V.box(LONG, face, 300, 3).text)
check("Harry Potter, Livro 4: O Cálice de Fogo", V.box("Harry Potter, Livro 4: O Cálice de Fogo", face, 900, 2).text)
check("Duna", V.box("Duna", face, 300, 2).text)
-- the same title is not measured again, and another letter size is another title
local before = built
V.line(LONG, face, 300) assert(built == before, "kept")
V.line(LONG, { size = 12 }, 300) assert(built > before)
for i = 1, 1000 do V.line("Title that is long enough to be cut " .. i, face, 200) end      -- (it does not grow for ever)
check("Title that is\u{2026} 1000", V.line("Title that is long enough to be cut 1000", face, 200))
print("ok")
