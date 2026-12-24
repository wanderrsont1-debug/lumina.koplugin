-- tests/shared_sidecar_test.lua — Dune.epub and Dune.pdf keep their settings in the same Dune.sdr: what is
-- done to one of them leaves the other's progress alone (FileOps).
-- Run from the plugin folder: luajit tests/shared_sidecar_test.lua
package.path = "./?.lua;" .. package.path
local function fake(name, value) package.preload[name] = function() return value end end

-- The disk: path -> content; a folder is there while something is in it.
local disk
local function isDir(path)
    for p in pairs(disk) do if p:sub(1, #path + 1) == path .. "/" then return true end end
    return false
end
local function attributes(path, what)
    local mode = disk[path] and "file" or isDir(path) and "directory" or nil
    if what == "size" then return disk[path] and #disk[path] end
    return mode
end
fake("libs/libkoreader-lfs", {
    attributes = attributes, symlinkattributes = attributes, rmdir = function() end, mkdir = function() return true end,
    dir = function(path)
        local names, seen = {}, {}
        for p in pairs(disk) do
            local name = p:sub(1, #path + 1) == path .. "/" and p:sub(#path + 2):match("^[^/]+")
            if name and not seen[name] then seen[name] = true names[#names + 1] = name end
        end
        local i = 0
        return function() i = i + 1 return names[i] end
    end,
})
os.rename = function(from, to)
    local moved = {}
    for p, data in pairs(disk) do
        if p == from or p:sub(1, #from + 1) == from .. "/" then moved[p] = data end
    end
    for p, data in pairs(moved) do disk[p] = nil disk[to .. p:sub(#from + 1)] = data end
    return next(moved) and true or nil
end
os.remove = function(path) local there = disk[path] disk[path] = nil return there and true or nil end
local real_open = io.open
io.open = function(path, mode)
    if path:sub(1, 3) ~= "/b/" and path:sub(1, 3) ~= "/c/" then return real_open(path, mode) end
    if mode:find("w") then
        local parts = {}
        return { write = function(_, s) parts[#parts + 1] = s return true end,
                 close = function() disk[path] = table.concat(parts) return true end }
    end
    local data = disk[path]
    return data and { read = function() local d = data data = nil return d end, close = function() return true end } or nil
end

-- The parts of KOReader's DocSettings that matter here.
local function sdr(path) return (path:gsub("%.[^.]+$", "")) .. ".sdr" end
local function meta(path) return "metadata." .. path:match("%.([^.]+)$") .. ".lua" end
local DocSettings = {
    getSidecarDir = function(_, path, location) return location == "doc" and sdr(path) or "" end,
    getSidecarFilename = meta,
    findSidecarFile = function(_, path)
        local file = sdr(path) .. "/" .. meta(path)
        if disk[file] then return file, "doc" end
    end,
    hasSidecarFile = function(_, path) return disk[sdr(path) .. "/" .. meta(path)] ~= nil end,
    open = function(_, path)
        return { purge = function(_, _keep, what)
            disk[sdr(path) .. "/" .. meta(path)] = nil
            if not what then disk[sdr(path) .. "/cover.jpg"] = nil end
        end }
    end,
}
DocSettings.updateLocation = function(old, new, copy)
    for _i, name in ipairs({ meta(old), "cover.jpg" }) do
        local data = disk[sdr(old) .. "/" .. name]
        if data then
            disk[sdr(new) .. "/" .. (name == "cover.jpg" and name or meta(new))] = data
            if not copy then disk[sdr(old) .. "/" .. name] = nil end
        end
    end
end
fake("docsettings", DocSettings)
fake("logger", { warn = function() end, dbg = function() end })
fake("util", { makePath = function() return true end })
fake("ui/widget/booklist", { resetBookInfoCache = function() end })
fake("ui/uimanager", { broadcastEvent = function() end })
fake("ui/event", { new = function() end })
local list = { removeItemByPath = function() end, removeItem = function() end, updateItem = function() end, updateItems = function() end }
fake("readhistory", list)
fake("readcollection", list)
fake("lumina.data.library", { forgetDocInfo = function() end, getDocInfoCached = function() end })
fake("lumina.data.finished", { note = function() end })
G_reader_settings = { readSetting = function(_, _key, default) return default end }

local FileOps = require("lumina.data.fileops")
local function start(alone)
    disk = { ["/b/Dune.epub"] = "epub", ["/b/Dune.sdr/metadata.epub.lua"] = "40%", ["/b/Dune.sdr/cover.jpg"] = "cover",
             ["/b/Dune.sdr/other_plugin.txt"] = "x", ["/c/x"] = "" }
    if not alone then disk["/b/Dune.pdf"] = "pdf" disk["/b/Dune.sdr/metadata.pdf.lua"] = "70%" end
end
local function pdfIsWhole(what)
    assert(disk["/b/Dune.pdf"] and disk["/b/Dune.sdr/metadata.pdf.lua"] == "70%", what .. ": the PDF lost its progress")
    assert(disk["/b/Dune.sdr/cover.jpg"], what .. ": the shared cover is gone")
end
local MOVE = { moves = { { from = "/b/Dune.epub", to = "/c/Dune.epub" } }, dest = "/c", skipped = {}, skipped_total = 0 }

start()
assert(FileOps.delete({ files = { "/b/Dune.epub" }, skipped = {}, skipped_total = 0 }).done == 1, "the EPUB must be deleted")
assert(not disk["/b/Dune.epub"] and not disk["/b/Dune.sdr/metadata.epub.lua"], "with its progress")
pdfIsWhole("delete")

start()
assert(FileOps.run(MOVE, "cut").done == 1, "the EPUB must be moved")
assert(disk["/c/Dune.sdr/metadata.epub.lua"] == "40%", "its progress goes with it")
assert(not disk["/b/Dune.sdr/metadata.epub.lua"] and not disk["/c/Dune.sdr/metadata.pdf.lua"], "and only its own")
pdfIsWhole("move")

start()
assert(FileOps.run(MOVE, "copy").done == 1, "the EPUB must be copied")
assert(disk["/c/Dune.sdr/metadata.epub.lua"] == "40%" and not disk["/c/Dune.sdr/metadata.pdf.lua"], "copy: only its own")
pdfIsWhole("copy")

start()
assert(FileOps.renameFile("/b/Dune.epub", "Arrakis.epub"), "the EPUB must be renamed")
assert(disk["/b/Arrakis.sdr/metadata.epub.lua"] == "40%" and not disk["/b/Arrakis.sdr/metadata.pdf.lua"], "rename: only its own")
pdfIsWhole("rename")

-- A book alone in its folder takes everything along, the files of other plugins too.
start(true)
assert(FileOps.run(MOVE, "cut").done == 1 and not isDir("/b/Dune.sdr"), "nothing stays behind")
assert(disk["/c/Dune.sdr/metadata.epub.lua"] == "40%" and disk["/c/Dune.sdr/other_plugin.txt"], "alone: all of it is moved")
start(true)
assert(FileOps.delete({ files = { "/b/Dune.epub" }, skipped = {}, skipped_total = 0 }).done == 1 and not isDir("/b/Dune.sdr"),
    "alone: all of it is deleted")
print("ok")
