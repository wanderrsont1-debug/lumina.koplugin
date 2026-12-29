-- Run from the plugin folder: luajit tests/book_reset_test.lua
-- Putting a book back to the start (data/book_tools.lua, and the question in ui/file_actions.lua): one opened by mistake is as if
-- it had never been opened; one with something written keeps it, unless the line that says so is not ticked.
package.path = "./?.lua;" .. package.path
local disk, purged, flushed, closed, history, cache, forgotten = {}, {}, 0, 0, {}, {}, 0
local function copy(t) if type(t) ~= "table" then return t end local o = {} for k, v in pairs(t) do o[k] = copy(v) end return o end
local DocSettings = {}
function DocSettings:open(file)
    local ds = { data = copy(disk[file] or {}) }
    function ds:readSetting(k) return self.data[k] end
    function ds:saveSetting(k, v) self.data[k] = v end
    function ds:delSetting(k) self.data[k] = nil end
    function ds:flush() flushed = flushed + 1 disk[file] = copy(self.data) end
    function ds:close() closed = closed + 1 end
    function ds:purge(keep, what) return DocSettings.purge(self, keep, what, file) end
    return ds
end
function DocSettings.purge(_self, _keep, what, file) purged[#purged + 1] = what disk[file] = nil end
package.preload["docsettings"] = function() return DocSettings end
package.preload["logger"] = function() return { warn = function() end } end
package.preload["readhistory"] = function() return { removeItemByPath = function(_, f) history[#history + 1] = f end } end
package.preload["ui/widget/booklist"] = function() return { resetBookInfoCache = function(f) cache[#cache + 1] = f end } end
package.preload["lumina.data.library"] = function() return { forgetDocInfo = function() forgotten = forgotten + 1 end } end
local Tools = require("lumina.data.book_tools")
local function book(more)
    local b = { percent_finished = 0.02, last_xpointer = "/body/p[3]", last_page = 4, doc_pages = 300, font_size = 22, lumina_chapter_left = { 1 },
        partial_md5_checksum = "abc", summary = { status = "reading", modified = "2026-12-29", lumina_reading = true } }
    for k, v in pairs(more or {}) do b[k] = v end
    return b
end

-- what there is to keep
disk.a = book() assert(Tools.kept("a") == nil, "opened by mistake")
disk.b = book{ annotations = { {}, {}, {} } } assert(Tools.kept("b").notes == 3 and not Tools.kept("b").opinion)
disk.c = book{ summary = { status = "complete", rating = 4 } } assert(Tools.kept("c").opinion and Tools.kept("c").notes == 0)
disk.d = book{ summary = { note = "  " } } assert(Tools.kept("d") == nil, "an empty review is none")
disk.e = book{ lumina_stable = "off" } assert(Tools.kept("e").settings)
assert(Tools.kept("never") == nil and flushed == 0 and closed == 0, "looking writes nothing")

-- only the progress
disk.c.annotations = { {} }
assert(Tools.resetProgress("c"))
local c = disk.c
assert(c.percent_finished == nil and c.last_xpointer == nil and c.last_page == nil and c.lumina_chapter_left == nil, "at the start")
assert(c.summary.status == nil and c.summary.modified == nil and c.summary.rating == 4, "with no status, and its rating")
assert(#c.annotations == 1 and c.font_size == 22 and c.doc_pages == 300 and c.partial_md5_checksum == "abc", "the rest stays")
assert(history[1] == "c" and cache[1] == "c" and forgotten == 1 and flushed == 1 and closed == 0 and #purged == 0, "and every place looks again")
-- all of it
assert(Tools.canReset() and Tools.reset("b") and disk.b == nil and history[2] == "b" and forgotten == 2)
assert(purged[1].doc_settings and purged[1].custom_cover_file == false and purged[1].custom_metadata_file == false, "never the cover nor the corrected data")

-- the question
local asked, said, failed
package.preload["lumina.ui.confirm_sheet"] = function() return { show = function(o) asked = o end } end
package.preload["lumina.ui.toast"] = function() return { show = function(t) said = t end, error = function(t) failed = t end } end
package.preload["lumina.i18n"] = function() return function(t) return t end end
package.preload["libs/libkoreader-lfs"] = function() return { attributes = function() end } end
package.preload["lumina.data.fileops"] = function() return { inUsePaths = function() return {} end } end
setmetatable(package.preload, { __index = function(_, name) if name:find("^ui/") or name:find("^lumina%.ui%.") and name ~= "lumina.ui.file_actions" then return function() return {} end end end })
local Actions = require("lumina.ui.file_actions")
local function ask(file, keep)
    asked, said, failed, purged = nil, nil, nil, {}
    local done = false
    Actions.resetDocument(file, function() done = true end)
    assert(asked and not done, "it asks first")
    asked.on_confirm(keep)
    assert(done and said and not failed)
end
disk.a = book() ask("a", nil)
assert(asked.toggle == nil and #purged == 1 and disk.a == nil, "nothing was written in it: nothing to choose, and as never opened")
disk.b = book{ annotations = { {}, {} } } ask("b", true)
assert(asked.toggle.value == true and asked.toggle.detail:find("2") and #purged == 0 and #disk.b.annotations == 2 and disk.b.percent_finished == nil)
disk.b = book{ annotations = { {} } } ask("b", false)
assert(#purged == 1 and disk.b == nil, "not ticked: everything")
disk.e = book{ lumina_stable = "off" } ask("e", nil)
assert(asked.toggle == nil and #purged == 0 and disk.e.lumina_stable == "off", "its own stable pages stay, without a question")
-- a KOReader that would erase the custom cover too
Tools.canReset = function() return false end
disk.a = book() ask("a", nil)
assert(#purged == 0 and disk.a.percent_finished == nil and disk.a.summary.status == nil)
print("ok")
