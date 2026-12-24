-- Run from the plugin folder: luajit tests/to_continue_test.lua
-- What "Continue and folders" (Home) offers: LuminaHomeData.toContinue.
package.path = "./?.lua;" .. package.path
local status, after = {}, {}
package.preload["lumina.data.mybooks"] = function()
    return {
        resolve = function(list)
            for _i, e in ipairs(list) do e.status, e.percent = status[e.file] or "unread", 0.5 end
            return list
        end,
        nextInSeries = function(file) return after[file] and { file = after[file], status = status[after[file]] or "unread" } or nil end,
    }
end
-- (home.lua reads the statistics and the history too: only that function is wanted here)
local source = assert(io.open("lumina/data/home.lua")):read("*a")
local body = assert(source:match("(function LuminaHomeData%.toContinue.-\nend)\n"), "where is it?")
local toContinue = assert(loadstring("local LuminaHomeData = {}\n" .. body .. "\nreturn LuminaHomeData.toContinue"))()

local function offered(recent, room)
    local out = {}
    for i, e in ipairs(toContinue(recent, room or 4)) do out[i] = e.file .. ":" .. e.status end
    return table.concat(out, " ")
end
local function check(want, got) assert(got == want, got .. "   and not   " .. want) end

check("", offered({}))
status = { a = "reading", b = "reading", c = "reading", d = "reading", e = "reading", h = "onhold", f = "finished", g = "finished" }
check("a:reading b:reading c:reading d:reading", offered({ "a", "b", "c", "d", "e" }))
after = { f = "f2" }
check("a:reading b:reading c:reading f2:next", offered({ "a", "b", "c", "d", "f" }))       -- one place for the next volume
check("a:reading f2:next h:onhold", offered({ "h", "a", "f" }))                             -- on hold, only in what is left
check("f2:next", offered({ "f" }))
after = { f = "x", g = "x" }
check("x:next", offered({ "f", "g" }))                                                      -- the same series twice
after, status.x = { f = "x" }, "reading"
check("x:reading", offered({ "x", "f" }))                                                   -- it was started: only once
check("", offered({ "new" }))                                                               -- opened and not begun
print("ok")
