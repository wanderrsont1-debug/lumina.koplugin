-- Run from the plugin folder: luajit tests/covers_test.lua
-- The covers Lumina keeps (lumina/data/covers.lua). A copy of a cover that was small when KOReader read it is the largest there is
-- only until KOReader reads a larger one: from then on the larger one is used, in this session and in the next ones, and not the
-- small one, which looked jagged in a large place. Nothing is read twice for that.
package.path = "./?.lua;" .. package.path

local clock, fp = 1000, "1"
os.time = function() return clock end          -- luacheck: ignore
local db, disk, reads, lookups = {}, {}, 0, 0  -- what KOReader has; what is saved; how many covers were taken out of KOReader's database

local function bitmap(w, h)
    local b = { w = w, h = h, stride = w }
    function b:getWidth() return self.w end
    function b:getHeight() return self.h end
    function b:scale(tw, th) return bitmap(tw, th) end
    return b
end
package.preload["device"] = function() return { screen = {} } end
package.preload["ui/event"] = function() return {} end
package.preload["ui/uimanager"] = function() return {} end
package.preload["logger"] = function() return { warn = print, dbg = function() end } end
package.preload["libs/libkoreader-lfs"] = function() return { attributes = function() return 7 end } end
package.preload["bookinfomanager"] = function() return { getBookInfo = function(_, file)
    reads = reads + 1
    local c = db[file]
    return c and { cover_bb = bitmap(c[1], c[2]), has_cover = "Y", cover_fetched = "Y" } or { cover_fetched = "Y" }
end } end
package.preload["lumina.data.bookinfo"] = function() return {
    fingerprint = function() return fp end,
    get = function(file)
        lookups = lookups + 1
        local c = db[file]
        return c and { has_cover = "Y", cover_fetched = "Y", cover_w = c[1], cover_h = c[2] } or nil
    end,
} end
package.preload["lumina.data.cover_disk"] = function() return {
    load = function(file) local s = disk[file] if s then return bitmap(s[1], s[2]), s[3] end end,
    save = function(file, _mtime, bb, full) disk[file] = { bb.w, bb.h, full } end,
    remove = function(file) disk[file] = nil end,
} end

local function start() package.loaded["lumina.data.covers"] = nil return require("lumina.data.covers") end
local function read(file, w, h) db[file] = { w, h } fp = fp .. "+" clock = clock + 5 end      -- KOReader reads its cover, some time later
local function size(bb) return bb and bb.w .. "x" .. bb.h or "none" end

-- a small cover: all there is, and it is taken once
local Covers = start()
read("a", 90, 135)
assert(size(Covers.get("a", 300, 450)) == "90x135" and disk.a[3] == true)
for _i = 1, 5 do clock = clock + 5 assert(size(Covers.get("a", 300, 450)) == "90x135") end
assert(reads == 1, "taken once: " .. reads)

-- KOReader reads a larger one while Lumina is open
local version = Covers.version("a")
read("a", 400, 600)
assert(Covers.version("a") > version, "what was drawn with the small one is drawn again")
assert(size(Covers.get("a", 300, 450)) == "300x450", "the larger one is used: " .. size(Covers.get("a", 300, 450)))
assert(reads == 2 and disk.a[1] == 300 and disk.a[3] == false, "and saved in place of the small one")
version = Covers.version("a")
for _i = 1, 5 do clock = clock + 5 Covers.get("a", 300, 450) end
assert(reads == 2 and Covers.version("a") == version, "taken once: " .. reads)

-- the small one was saved before, and KOReader has had a larger one since
db.b, disk.b = { 400, 600 }, { 90, 135, true }
Covers = start()
assert(size(Covers.get("b", 60, 90)) == "90x135" and reads == 2, "good enough for a small place: nothing is read")
assert(size(Covers.get("b", 300, 450)) == "300x450" and reads == 3, "the saved one is not good for a large place")
-- (and the other way round: first the large place)
disk.b = { 90, 135, true }
Covers = start()
assert(size(Covers.get("b", 300, 450)) == "300x450" and reads == 4)

-- a small one that is still all there is comes from the disk, and KOReader's database is left alone
db.c, disk.c = { 90, 135 }, { 90, 135, true }
Covers = start()
for _i = 1, 5 do assert(size(Covers.get("c", 300, 450)) == "90x135") end
assert(reads == 4, "read again for nothing: " .. reads)

-- KOReader does not know the book any more, or does not say the size: what is kept is still used
disk.d = { 90, 135, true }
Covers = start()
assert(size(Covers.get("d", 300, 450)) == "90x135" and reads == 4)

-- a cover that is large enough asks nothing
db.e = { 400, 600 }
Covers.get("e", 300, 450)
lookups = 0
for _i = 1, 5 do Covers.get("e", 200, 300) end
assert(lookups == 0, "looked for nothing")

-- a book with no cover is tried again when something new was read
assert(Covers.get("f", 300, 450) == nil)
read("f", 400, 600)
assert(size(Covers.get("f", 300, 450)) == "300x450")
print("ok")
