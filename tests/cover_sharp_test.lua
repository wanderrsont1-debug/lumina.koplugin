-- Run from the plugin folder: luajit tests/cover_sharp_test.lua
-- The picture of the book itself in the place of a small one of the cover browser (data/covers.lua): only for a slot where the
-- small one is blurred, once for each book, and the good one is never lost to the small one again.
package.path = "./?.lua;" .. package.path
local function picture(w, h, kind)
    local bb = { w = w, h = h, kind = kind or 1, stride = w }
    function bb.getWidth(s) return s.w end
    function bb.getHeight(s) return s.h end
    function bb.getType(s) return s.kind end
    function bb.free(s) s.freed = true end
    function bb.blitFrom(s, from) s.from = from end
    function bb.scale(_s, nw, nh) return picture(nw, nh, kind) end
    return bb
end
local saved, opened, own, small = {}, 0, nil, nil
package.preload["ffi/blitbuffer"] = function() return { TYPE_BB8 = 1, new = function(w, h, kind) return picture(w, h, kind) end } end
package.preload["device"] = function() return { screen = { getWidth = function() return 1272 end, getHeight = function() return 1696 end },
    hasColorScreen = function() return false end } end
package.preload["ui/event"] = function() return {} end
package.preload["ui/uimanager"] = function() return {} end
package.preload["logger"] = function() return { warn = print, dbg = function() end, info = function() end } end
package.preload["libs/libkoreader-lfs"] = function() return { attributes = function() return 7 end } end
package.preload["lumina.data.bookinfo"] = function() return { fingerprint = function() return "same" end } end
package.preload["lumina.data.cover_disk"] = function() return {
    load = function(file) local s = saved[file] if s then return s.bb, s.full end end,
    save = function(file, _t, bb, full) saved[file] = { bb = bb, full = full } end,
    remove = function(file) saved[file] = nil end,
} end
package.preload["bookinfomanager"] = function() return { getBookInfo = function() return small and
    { cover_bb = picture(small[1], small[2]), has_cover = true, cover_fetched = true } or nil end } end
package.preload["apps/filemanager/filemanagerbookinfo"] = function() return { getCoverImage = function()
    opened = opened + 1
    if own == "broken" then error("not a book") end
    return own and picture(own[1], own[2], own[3])
end } end
package.preload["ui/renderimage"] = function() return { scaleBlitBuffer = function(_, bb, w, h) return picture(w, h, bb.kind) end } end
local Covers = require("lumina.data.covers")

small, own = { 318, 477 }, { 1000, 1500, 5 }
assert(not Covers.isSmall("a", 250, 375), "a cover of a shelf is as large as its slot")
assert(not Covers.isSmall("a", 364, 546), "stretched a little: it does not show")
assert(Covers.isSmall("a", 550, 805) and Covers.get("a", 550, 805).w == 318)
assert(Covers.sharpen("a", 550, 805) and opened == 1)
local good = Covers.get("a", 550, 805)
assert(good.w == 550 and good.h >= 805 and good.h <= 826 and good.kind == 1, "as large as the slot, in grey on a grey screen")
assert(not Covers.isSmall("a", 550, 805) and Covers.get("a", 200, 300) == good, "the smaller slots draw the same one")
assert(saved.a.bb == good and saved.a.full == false)

-- the memory was needed for others, or it is another day: it comes from the disk
Covers.setBudget(0) Covers.setBudget(1e9)
assert(Covers.get("a", 550, 805) == good and opened == 1)
-- a larger slot still: the good one stays, not the small one of the cover browser
Covers.setBudget(0) Covers.setBudget(1e9)
assert(Covers.get("a", 740, 1110) == good and Covers.get("a", 740, 1110) == good and saved.a.bb == good)

-- a book whose own picture is not larger, one with none, and one that does not open: asked once, and nothing changes
for name, what in pairs({ same = { 318, 477 }, none = false, broken = "broken" }) do
    own, opened = what, 0
    assert(Covers.isSmall(name, 550, 805) and not Covers.sharpen(name, 550, 805), name)
    assert(not Covers.isSmall(name, 550, 805) and opened == 1 and Covers.get(name, 550, 805).w == 318, name)
end
-- one that is better, but smaller than the slot
own = { 450, 675 }
assert(Covers.sharpen("b", 550, 805) and Covers.get("b", 550, 805).w == 450 and saved.b.full == true)
-- a new cover was chosen for the book: it is all read again
Covers.forget("a")
assert(saved.a == nil and Covers.isSmall("a", 550, 805))
-- a book with no cover at all
small = nil
assert(not Covers.isSmall("c", 550, 805))
print("cover sharp: ok")
