-- Run from the plugin folder: luajit tests/pins_test.lua
-- The pinned folders come first, in the order they had, and stay pinned under a new name. The icon chosen for a genre.
local prefs = {}
_G.G_reader_settings = {}
package.path = "./?.lua;" .. package.path
package.loaded["lumina.data.prefs"] = {
    get = function(k) return prefs[k] end,
    set = function(k, v) prefs[k] = v end,
}
package.loaded["lumina.data.names"] = dofile("lumina/data/names.lua")
local Pins = dofile("lumina/data/pins.lua")

local function order(kind, names)
    local list = {}
    for name in names:gmatch("[^|]+") do list[#list + 1] = { name = name } end
    local out = {}
    for i, item in ipairs(Pins.first(list, kind, function(x) return x.name ~= "Autor desconhecido" and x.name or nil end)) do
        out[i] = item.name
    end
    return table.concat(out, "|")
end

assert(order("genres", "Aventura|Ficção|Terror") == "Aventura|Ficção|Terror")
Pins.set("genres", "Terror", true)
Pins.set("genres", "FICÇÃO", true)
assert(order("genres", "Aventura|Ficção|Terror") == "Ficção|Terror|Aventura")
assert(order("genres", "Terror|Ficção|Aventura") == "Terror|Ficção|Aventura")
assert(order("authors", "Ficção|Terror") == "Ficção|Terror")     -- (each kind has its own)
assert(Pins.has("genres", "ficção") and not Pins.has("genres", "Aventura"))
-- what cannot be pinned stays where it is
Pins.set("authors", "Autor desconhecido", true)
assert(order("authors", "Ana|Autor desconhecido") == "Ana|Autor desconhecido")
Pins.set("authors", "Autor desconhecido", false)
Pins.set("genres", "terror", false)
assert(not Pins.has("genres", "Terror") and Pins.has("genres", "Ficção"))
Pins.set("genres", "Ficção", false)
assert(prefs.pinned == nil and Pins.signature() == "")

-- a collection: the name KOReader has for it, capitals and all
Pins.set("collections", "Clube", true)
local before = Pins.signature()
Pins.renamed("collections", "Clube", "Clube do livro")
assert(Pins.has("collections", "Clube do livro") and not Pins.has("collections", "Clube"))
assert(Pins.signature() ~= before)
Pins.renamed("collections", "Outra", "Mais uma")
assert(not Pins.has("collections", "Mais uma"))
Pins.renamed("collections", "Clube do livro", nil)
assert(prefs.pinned == nil)

-- a folder, and the ones inside it
Pins.set("files", "/mnt/us//Livros/Ana/", true)
Pins.set("files", "/mnt/us/Livros/Ana/Contos", true)
Pins.set("files", "/mnt/us/Livros/Anabela", true)
assert(Pins.has("files", "/mnt/us/Livros/Ana"))
Pins.renamed("files", "/mnt/us/Livros/Ana", "/mnt/us/Livros/Ana Maria")
assert(Pins.has("files", "/mnt/us/Livros/Ana Maria") and Pins.has("files", "/mnt/us/Livros/Ana Maria/Contos"))
assert(Pins.has("files", "/mnt/us/Livros/Anabela") and not Pins.has("files", "/mnt/us/Livros/Ana/Contos"))
Pins.renamed("files", "/mnt/us/Livros/Ana Maria", nil)
assert(Pins.signature() == "files=/mnt/us/Livros/Anabela")
-- (what was saved is something else)
prefs.pinned = "broken"
assert(not Pins.has("files", "/a") and order("files", "/b|/a") == "/b|/a")
Pins.set("files", "/a", true)
assert(order("files", "/b|/a") == "/a|/b")

-- ── The icon chosen for a genre ──
local Icons = dofile("lumina/data/genre_icons.lua")
assert(Icons.chosen("Ficção") == nil and Icons.signature() == "")
Icons.choose("Ficção", "lumina:feather")
assert(Icons.chosen("FICÇÃO") == "lumina:feather" and Icons.chosen("Ficção científica") == nil)
assert(Icons.signature() ~= "")
Icons.choose("ficção", nil)
assert(Icons.chosen("Ficção") == nil and prefs.genre_icons == nil)
print("pins and chosen icons: ok")
