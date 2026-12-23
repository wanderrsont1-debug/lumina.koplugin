-- Run from the plugin folder: luajit tests/daily_highlight_test.lua
-- The highlight of the day: a sentence and not a looked up word, the same all day (also after a
-- restart), picked again when it is deleted, and few books opened to find it.
package.path = "./?.lua;" .. package.path
local data, files, stamps, opened = {}, {}, {}, 0
G_reader_settings = {
    readSetting = function(_, k) return data[k] end,
    saveSetting = function(_, k, v) data[k] = v end,
}
package.preload["libs/libkoreader-lfs"] = function()
    return { attributes = function(f) return files[f] and "file" or nil end }
end
package.preload["readhistory"] = function() return { hist = {} } end
package.preload["lumina.data.library"] = function() return { sidecarStamp = function(f) return stamps[f] end } end
package.preload["lumina.data.annotations"] = function()
    return { load = function(f)
        opened = opened + 1
        local out = {}
        for _i, t in ipairs(files[f]) do out[#out + 1] = { kind = "highlight", text = t } end
        return out
    end }
end
local hist = require("readhistory").hist
local function restart()
    package.loaded["lumina.data.daily_highlight"] = nil
    return require("lumina.data.daily_highlight")
end
local function book(name, ...) files[name], stamps[name] = { ... }, 1; hist[#hist + 1] = { file = name } end

local D = restart()
assert(D.pick() == nil, "no history, nothing")
book("a", "saudade", "uma palavra")
for i = 1, 20 do book("empty" .. i) end
assert(D.pick() == nil, "a word that was looked up is not a sentence")
opened = 0
D.pick(); D.pick()
assert(opened == 0, "books with nothing are not opened again")
-- a sentence is highlighted in the book read last
files.a[3], stamps.a = "Uma frase  inteira\nque vale a pena guardar.", 2
local h = D.pick()
assert(h and h.file == "a" and h.text == "Uma frase inteira que vale a pena guardar.", "found, on one line")
-- another book does not change it, not even after a restart
book("b", "Outra frase bem bonita para guardar tambem.", "E mais uma frase para o dia de amanha.")
D = restart()
assert(D.pick().text == h.text, "the same all day")
opened = 0
for _i = 1, 5 do D.pick() end
assert(opened == 0, "asking again opens nothing")
-- deleted from its book
files.a[3], stamps.a = nil, 3
assert(D.pick().file == "b", "deleted: another one")
-- the next day
local real = os.date
local seen = {}
for d = 1, 30 do
    os.date = function(fmt, ...) return fmt == "%Y-%m-%d" and "2030-01-" .. d or real(fmt, ...) end
    seen[D.pick().text] = true
end
os.date = real
local n = 0
for _t in pairs(seen) do n = n + 1 end
assert(n == 2, "it changes from day to day")
files.b = nil
assert(D.pick() == nil, "the book is gone")
print("ok")
