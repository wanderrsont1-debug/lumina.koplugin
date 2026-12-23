-- tests/resume_test.lua — a book on hold goes back to "reading" when it is opened (Review.resume).
-- Run from the plugin folder: luajit tests/resume_test.lua
package.path = "./?.lua;" .. package.path
local cached
package.preload["ui/widget/booklist"] = function()
    return { setBookInfoCacheProperty = function(_file, _key, value) cached = value end }
end
package.preload["lumina.data.library"] = function()
    return { sidecarStamp = function() return "1" end, forgetBook = function() end, invalidate = function() end }
end
local summary, flushed
local ds = {
    readSetting = function() return summary end,
    saveSetting = function(_, _key, value) summary = value end,
    flush = function() flushed = flushed + 1 end,
}
local reader = {}
package.loaded["apps/reader/readerui"] = reader
local Review = require("lumina.data.review")

local function try(status, open_file)
    reader.instance = open_file and { document = { file = open_file }, doc_settings = ds } or nil
    summary, flushed, cached = status and { status = status, rating = 4 } or nil, 0, nil
    return Review.resume("a.epub")
end

assert(try("abandoned", "a.epub") and summary.status == "reading" and flushed == 1, "on hold -> reading, saved")
assert(summary.rating == 4 and cached == "reading", "the rating stays and KOReader's list knows")
for _i, status in ipairs({ "complete", "reading", "new" }) do
    assert(not try(status, "a.epub") and summary.status == status and flushed == 0, status .. " is not touched")
end
assert(not try(nil, "a.epub") and flushed == 0, "a book without a status")
assert(not try("abandoned", "b.epub") and summary.status == "abandoned", "another book is open")
assert(not try("abandoned", nil) and summary.status == "abandoned", "no book is open")
assert(not Review.resume(nil), "no file")
print("ok")
