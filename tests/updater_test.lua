-- Run from the plugin folder: luajit tests/updater_test.lua
-- Installs a fake release over a fake plugin in a temporary folder. No network.
package.path = "./?.lua;" .. package.path
local function fake(name, value) package.preload[name] = function() return value end end
local execute = os.execute
local base = os.tmpname()
os.remove(base)
local plugin, backup = base .. "/plugin", base .. "/kikome_update_backup"
local function read(path) local f = io.open(path) local s = f and f:read("*l") if f then f:close() end return s end

local fail, message, timeout_on, saw_timeout, confirmed
local Toast = { error = function(m) message = m end, working = function() end, dismiss = function() end, show = function() end }
local viewer
fake("kobold.i18n", function(s) return s end)
fake("kobold.meta", { VERSION = "1.0.0", DIR = plugin })
fake("kobold.ui.toast", Toast)
fake("kobold.ui.confirm_sheet", { show = function() confirmed = true end })
fake("datastorage", { getSettingsDir = function() return base end })
fake("logger", { err = function() end, warn = function() end, info = function() end, dbg = function() end })
fake("ui/uimanager", { scheduleIn = function(_s, _t, fn) fn() end, show = function() end, close = function() end })
fake("ui/network/manager", { runWhenOnline = function(_s, fn) fn() end })
fake("ui/widget/textviewer", { new = function(_s, o) viewer = o return o end })
fake("rapidjson", { decode = function() return { tag_name = "v2.0.0", zipball_url = "https://x/z" } end })
fake("libs/libkoreader-lfs", {
    mkdir = function(path) execute("mkdir '" .. path .. "'") end,
    attributes = function(path) return path:match("%.lua$") and "file" or "directory" end,
    dir = function(path)
        local names = {}
        local p = io.popen("ls '" .. path .. "'")
        for name in p:lines() do names[#names + 1] = name end
        p:close()
        local i = 0
        return function() i = i + 1 return names[i] end
    end,
})
fake("socketutil", {
    set_timeout = function() timeout_on = true end,
    reset_timeout = function() timeout_on = false end,
    table_sink = function() assert(timeout_on, "sink made before the limit") end,
    file_sink = function(f) assert(timeout_on, "sink made before the limit") f:close() end,
})
fake("socket.http", {})
fake("ssl.https", { request = function()
    saw_timeout = timeout_on
    if fail == "network" then error("broken") end
    return 1, 200, {}
end })
local copies
os.execute = function(cmd)
    if cmd:match("^unzip") then
        return execute("mkdir '" .. base .. "/kikome_update/New.koplugin' && echo new > '"
            .. base .. "/kikome_update/New.koplugin/main.lua'")
    end
    if cmd:match("^cp") then
        copies = copies + 1
        if fail[copies] then return 1 end
    end
    return execute(cmd)
end

local Updater = require("kobold.updater")
local function run(what)
    execute("rm -rf '" .. base .. "' && mkdir -p '" .. plugin .. "' && echo old > '" .. plugin .. "/main.lua'")
    fail, copies, message, confirmed, viewer = what, 0, nil, nil, nil
    Updater.check()
    if viewer then viewer.buttons_table[1][2].callback() end
    assert(saw_timeout and not timeout_on, "the time limit must be set, then reset")
    return read(plugin .. "/main.lua")
end

-- copies, in order: 1 backup, 2 install, 3 restore
assert(run({}) == "new" and confirmed and not read(backup .. "/main.lua"), "a good update installs")
assert(run({ true }) == "old" and copies == 1 and message:match("manually"), "no backup, no install")
assert(run({ false, true }) == "old" and message:match("restored"), "a failed install is rolled back")
run({ false, true, true })
assert(message:match("manually") and read(backup .. "/main.lua") == "old", "a failed restore keeps the backup")
assert(run("network") == "old" and message:match("broken"), "a network error is reported")
execute("rm -rf '" .. base .. "'")
print("ok")
