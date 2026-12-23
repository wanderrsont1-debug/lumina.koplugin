-- Run from the plugin folder: luajit tests/data_loss_test.lua
-- KOReader's modules are replaced by small fakes; no real book is touched.
package.path = "./?.lua;" .. package.path
local function fake(name, value) package.preload[name] = function() return value end end
fake("lumina.i18n", function(s) return s end)
fake("logger", { warn = function() end })

local lfs = {
    attributes = function(path, what)
        local f = io.open(path, "rb")
        if not f then return nil end
        local size = f:seek("end")
        f:close()
        return what == "size" and size or "file"
    end,
}
fake("libs/libkoreader-lfs", lfs)

-- EpubWriter.rewrite: a file that cannot be read or written stops the rewrite.
local OPF = '<package xmlns="http://www.idpf.org/2007/opf"><metadata xmlns:dc="http://purl.org/dc/elements/1.1/">'
    .. '<dc:title>Old</dc:title></metadata><manifest/></package>'
local CONTAINER = '<container><rootfiles><rootfile full-path="c.opf"'
    .. ' media-type="application/oebps-package+xml"/></rootfiles></container>'
local case, written
local Reader, Writer = {}, {}
function Reader:new() return setmetatable({}, { __index = Reader }) end
function Reader:open(path)
    self.list = path:match("%.tmp$") and written or {
        { path = "mimetype", data = "application/epub+zip" },
        { path = "META-INF/container.xml", data = CONTAINER },
        { path = "c.opf", data = OPF },
        { path = "text/", mode = "directory" },
        { path = "empty.css", data = "" },
        { path = "ch1.html", data = case ~= "unreadable" and "one" or nil },
    }
    self.source = self.list ~= written
    return true
end
function Reader:iterate()
    local i = 0
    return function()
        i = i + 1
        if not self.list[i] and self.source and case == "truncated" then self.err = "truncated" end
        return self.list[i]
    end
end
function Reader:extractToMemory(path)
    for _i, e in ipairs(self.list) do if e.path == path then return e.data end end
end
function Reader:close() end
function Writer:new() return setmetatable({}, { __index = Writer }) end
function Writer:open(path) self.path, written = path, {} return true end
function Writer:setZipCompression() end
function Writer:addFileFromMemory(path, data)
    if case == "write_fails" and path == "ch1.html" then return end
    written[#written + 1] = { path = path, data = data }
    return true
end
function Writer:close()
    local f = assert(io.open(self.path, "wb"))
    f:write(case == "disk_full" and ("x"):rep(50) or "PK\5\6" .. ("\0"):rep(18))
    f:close()
end
fake("ffi/archiver", { Reader = Reader, Writer = Writer })

local EpubWriter = require("lumina.data.epub_writer")
local base = os.tmpname()
local book = base .. ".epub"
local function rewrite(name)
    case = name
    local f = assert(io.open(book, "wb")) f:write("original") f:close()
    local ok = EpubWriter.rewrite(book, { title = "New" }, { backup = false })
    f = assert(io.open(book, "rb"))
    local kept = f:read("*a") == "original"
    f:close()
    assert(not io.open(book .. ".lumina.tmp"), "temporary file left behind")
    return ok, kept
end
local ok, kept = rewrite("good")
assert(ok and not kept and #written == 5, "a good book must be rewritten whole")
for _i, name in ipairs({ "unreadable", "truncated", "write_fails", "disk_full" }) do
    ok, kept = rewrite(name)
    assert(not ok and kept, name .. ": the original must stay")
end

-- The backup is the book before the first rewrite, and a failed copy stops the rewrite.
local function read(path) local f = io.open(path, "rb") local s = f and f:read("*a") if f then f:close() end return s end
case = "good"
local f = assert(io.open(book, "wb")) f:write("first") f:close()
assert(EpubWriter.rewrite(book, { title = "New" }))
assert(EpubWriter.rewrite(book, { title = "Newer" }))
assert(read(book .. ".lumina.bak") == "first", "the first backup must be kept")
os.remove(book .. ".lumina.bak")
local before, rename = read(book), os.rename
os.rename = function(from, to) if not to:match("%.bak$") then return rename(from, to) end end
assert(not EpubWriter.rewrite(book, { title = "New" }) and read(book) == before, "no backup, no rewrite")
assert(not read(book .. ".lumina.bak.tmp"), "partial backup left behind")
os.rename = rename
-- A backup made by KiKome is the older one: no second backup of the already rewritten book.
f = assert(io.open(book .. ".kikome.bak", "wb")) f:write("oldest") f:close()
assert(EpubWriter.rewrite(book, { title = "New" }))
assert(read(book .. ".kikome.bak") == "oldest" and not read(book .. ".lumina.bak"), "KiKome's backup must be kept")
os.remove(book .. ".kikome.bak")
os.remove(book)
os.remove(base)

-- FileOps.deleteFolder: what a symbolic link points at is never deleted.
local tree
local function lookup(path, follow)
    local node, parts = tree, {}
    for part in path:gmatch("[^/]+") do parts[#parts + 1] = part end
    for i, part in ipairs(parts) do
        node = type(node) == "table" and node[part]
        if type(node) == "string" and node:sub(1, 1) == "/" and (follow or i < #parts) then
            node = lookup(node, true)
        end
    end
    return node or nil
end
local function mode(path, follow)
    local node = lookup(path, follow)
    if type(node) == "table" then return "directory" end
    return node and (node:sub(1, 1) == "/" and "link" or "file")
end
local function remove(path)
    local parent, name = path:match("^(.*)/([^/]+)$")
    local node = lookup(path)
    if not node or (type(node) == "table" and next(node)) then return nil end
    lookup(parent, true)[name] = nil
    return true
end
lfs.attributes = function(path) return mode(path, true) end
lfs.symlinkattributes = function(path) return mode(path) end
lfs.rmdir = remove
lfs.dir = function(path)
    local names = {}
    for name in pairs(lookup(path, true)) do names[#names + 1] = name end
    local i = 0
    return function() i = i + 1 return names[i] end
end
fake("document/documentregistry", { hasProvider = function() return true end })
G_reader_settings = { readSetting = function() return "hash" end }
os.remove = remove

local FileOps = require("lumina.data.fileops")
tree = { out = { ["a.epub"] = "book" }, lib = { ["b.epub"] = "book", link = "/out" }, root_link = "/out" }
assert(FileOps.deleteFolder("/lib") and not tree.lib, "the folder must be deleted")
assert(tree.out["a.epub"], "a book behind a link was deleted")
assert(FileOps.deleteFolder("/root_link") and not tree.root_link, "the link must be deleted")
assert(tree.out["a.epub"], "a book behind a linked folder was deleted")

print("ok")
