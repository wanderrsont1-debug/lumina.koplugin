-- Run from the plugin folder: luajit tests/book_editor_test.lua
-- The words of a book: the texts of the editor (ui/editor_text.lua) and what is shown of its data (data/book_facts.lua).
package.path = "./?.lua;" .. package.path
package.preload["ui/widget/textwidget"] = function() return { new = function(_, o) return { getSize = function() return { w = 10 * #(o.text:gsub("[\128-\191]", "")) } end, free = function() end } end } end
package.preload["libs/libkoreader-lfs"] = function() return { attributes = function() return 1 end } end
package.preload["lumina.data.library"] = function() return {} end
package.preload["util"] = function() return { htmlToPlainTextIfHtml = function(s) return (s:gsub("<p>", "    "):gsub("</p>", "\n"):gsub("<[^>]+>", "")) end } end
local EditorText, BookFacts = require("lumina.ui.editor_text"), require("lumina.data.book_facts")

-- Lines: at the spaces, a word that is too long by letters, and each one knows where it starts
local lines, starts = EditorText.wrap("Olá você aí\n\nextraordinariamente", "f", 90, {})
assert(table.concat(lines, "|") == "Olá você |aí||extraordi|nariament|e", table.concat(lines, "|"))
for i, line in ipairs(lines) do assert(("Olá você aí\n\nextraordinariamente"):sub(starts[i] + 1, starts[i] + #line) == line, i) end
assert(EditorText.previous("açb", 3) == 2 and EditorText.previous("açb", 4) == 4)
assert(EditorText.cut("ação", 3) == "açã" and select(2, EditorText.cut("ação", 3)) and not select(2, EditorText.cut("ação", 4)))
assert(EditorText.cleanLines(" Ana \n\n Bia\n") == "Ana\nBia")

-- The genres in pills: none twice, whatever the capitals, and what is being typed counts
local st = { value = " ficção ", pos = 0, max = 60, chips = { "Terror" } }
assert(EditorText.text(st) == "Terror, ficção")
EditorText.commitChip(st)
st.value = "FICÇÃO"
EditorText.commitChip(st)
assert(#st.chips == 2 and st.value == "" and EditorText.text(st) == "Terror, ficção")
st.max, st.value = 20, "Um gênero que não cabe"
EditorText.commitChip(st)
assert(#st.chips == 2, "there is no room for it")

-- The author that is being written, among several
local line, from, to = EditorText.lineAtCaret({ value = "Ana\nBia\nCaio", pos = 5 })
assert(line == "Bia" and from == 5 and to == 7)
local a = EditorText.signature({ value = "Duna", num = { value = "1" } })
assert(a ~= EditorText.signature({ value = "Duna", num = { value = "2" } }), "the volume counts as a change")

-- What the book says of itself
assert(table.concat(BookFacts.words("Terror; clássico, terror\nGótico"), "|") == "Terror|clássico|Gótico")
assert(BookFacts.number("2.0") == "2" and BookFacts.number(1.5) == "1.5" and BookFacts.number("") == nil)
assert(BookFacts.plain("<p>One.</p><p>Two.</p>") == "One.\nTwo.", "no indent and no empty line at the end")
assert(BookFacts.plain("  ") == nil and BookFacts.plain(nil) == nil)
