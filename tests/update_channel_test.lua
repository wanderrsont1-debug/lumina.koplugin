-- Run from the plugin folder: luajit tests/update_channel_test.lua
-- "Check for updates" and its two channels (lumina/ui/update.lua): which one is asked, what is offered, the way back to the
-- stable one, and that going from one to the other never leaves an update that is always there.
package.path = "./?.lua;" .. package.path

local function check(want, got) assert(got == want, tostring(got) .. "   and not   " .. tostring(want)) end

-- ── What KOReader has ──
local saved = {}
G_reader_settings = {
    readSetting = function(_s, k) return saved[k] end, saveSetting = function(_s, k, v) saved[k] = v end,
    delSetting = function(_s, k) saved[k] = nil end, isTrue = function() return false end, has = function(_s, k) return saved[k] ~= nil end,
}
local restarts = 0
local meta = { VERSION = "1.1.12", REPO = "x/lumina.koplugin", BETA = "beta", DIR = "/x/lumina.koplugin" }
package.preload["logger"] = function() return { warn = function() end, info = function() end, dbg = function() end } end
package.preload["lumina.meta"] = function() return meta end
package.preload["lumina.i18n"] = function() return function(text) return text end end
package.preload["device"] = function() return { canRestart = function() return true end } end
package.preload["ui/uimanager"] = function() return { nextTick = function(_s, f, ...) f(...) end } end
package.preload["lumina.ui.actions"] = function() return { run = function(id) check("restart", id) restarts = restarts + 1 end } end
package.preload["lumina.ui.power_notice"] = function() return {} end
local sheet, toast      -- the last thing that was shown
package.preload["lumina.ui.confirm_sheet"] = function() return { show = function(o) sheet = o end } end
package.preload["lumina.ui.toast"] = function() return {
    show = function(t) toast = t end, error = function(t) toast = t end, working = function() return {} end, dismiss = function() end,
} end

-- GitHub: the last release and the beta branch, or why there is none. What is put in is what the next start finds.
local Updater = require("lumina.data.updater")
local out, asked, fetch_fails = {}, nil, nil
local function answer(channel)
    asked = channel
    local o = out[channel]
    if type(o) == "string" then return nil, o end
    return { version = o[1], commit = o[2], notes = "New", beta = channel == "beta" or nil }
end
Updater.latest = function() return answer("stable") end
Updater.beta = function() return answer("beta") end
Updater.fetch = function(info) if fetch_fails then return nil, fetch_fails end return info end
Updater.install = function(info) meta.VERSION, meta.COMMIT = info.version, info.commit return true end

local Prefs = require("lumina.data.prefs")
local Update
local function start() package.loaded["lumina.ui.update"] = nil Update = require("lumina.ui.update") end   -- (KOReader starts again)
local function look(done) sheet, toast, asked = nil, nil, nil Update.check(done) end
local function has(version, commit) meta.VERSION, meta.COMMIT = version, commit start() end
local A, B, C = ("a1"):rep(20), ("b2"):rep(20), ("c3"):rep(20)

-- ── The channel ──
start()
check("stable", Update.channel())                       -- who touched nothing
out.stable, out.beta = { "1.1.12", A }, { "1.1.13", B }
look()
check("stable", asked)
check("You have the latest version, 1.1.12.", toast)
for _i, odd in ipairs({ "nightly", 7, true, "" }) do    -- what another version may have written
    Prefs.set("update_channel", odd)
    check("stable", Update.channel())
end
Prefs.set("update_channel", nil)
local changes = 0
local function done() changes = changes + 1 end
Update.choose("stable", done)                           -- the one that is on: nothing to do
check(0, changes)
sheet = nil
Update.choose("beta", done)
assert(sheet and sheet.message:find("bugs", 1, true) and sheet.message:find("shadows", 1, true), "it warns first")
check("stable", Update.channel())                       -- (and nothing changes until the yes)
check(0, changes)
sheet.on_confirm()
check("beta", Update.channel())
check(1, changes)
check("1.1.12", meta.VERSION)                           -- (nothing was downloaded)
sheet = nil
Update.choose("stable", done)                           -- going back asks nothing
check(nil, sheet)
check("stable", Update.channel())

-- ── From the stable one to the beta and back ──
-- Each time: what is offered is put in, and then there is nothing else to put in.
local function taken(version, commit)
    assert(sheet, "nothing was offered: " .. tostring(toast))
    local before = restarts
    sheet.on_confirm()
    check(before + 1, restarts)
    check(version, meta.VERSION)
    check(commit, meta.COMMIT)
    look()                                              -- KOReader did not start again yet: that is all there is to do
    check(before + 2, restarts)
    check(nil, asked)
    start()
    look()
    check(nil, sheet)
    assert(toast:find("You have the latest", 1, true), toast)
end
Prefs.set("update_channel", "beta")
look()
check("beta", asked)
check("Beta of Lumina: 1.1.13 (b2b2b2b)", sheet.title)
taken("1.1.13", B)
check("You have the latest beta, 1.1.13 (b2b2b2b).", toast)
out.beta = { "1.1.13", C }                              -- another beta with the same number
look()
taken("1.1.13", C)
Prefs.set("update_channel", "stable")                   -- to the stable one before the release: it goes back
look()
check("Go back to Lumina 1.1.12?", sheet.title)
taken("1.1.12", A)
Prefs.set("update_channel", "beta")
look()
taken("1.1.13", C)
out.stable = { "1.1.13", C }                            -- the beta is published as it is: there is nothing to download
Prefs.set("update_channel", "stable")
look()
check(nil, sheet)
check("You have the latest version, 1.1.13.", toast)
out.stable = { "1.1.13", A }                            -- it is published with one more change: the release takes its place
look()
check("Lumina 1.1.13 is out", sheet.title)
taken("1.1.13", A)
Prefs.set("update_channel", "beta")                     -- the beta was left behind
out.stable, out.beta = { "1.1.14", A }, { "1.1.13", C }
has("1.1.14", A)
look()
check(nil, sheet)
check("There is no newer beta: it is still 1.1.13, and you have 1.1.14.", toast)

-- ── What goes wrong ──
-- No branch, or one that is not right: Lumina stays as it is, and the way back is one tap away.
for reason, title in pairs({ none = "There is no beta now", damaged = "The beta could not be used" }) do
    has("1.1.13", C)
    Prefs.set("update_channel", "beta")
    out.stable, out.beta = { "1.1.12", A }, reason
    changes = 0
    look(done)
    check(title, sheet.title)
    check("Go back to Stable", sheet.confirm_text)
    check("beta", Update.channel())                     -- (it is asked, not done)
    local back = sheet.on_confirm
    sheet = nil
    back()
    check("stable", Update.channel())
    check(1, changes)                                   -- (the page of Settings shows it)
    check("stable", asked)                              -- and looks there at once
    check("Go back to Lumina 1.1.12?", sheet.title)
    check("1.1.13", meta.VERSION)
end
-- With no internet the stable one would not come either: only the reason.
Prefs.set("update_channel", "beta")
for _i, reason in ipairs({ "offline", "busy", "unsafe" }) do
    out.beta = reason
    look()
    check(nil, sheet)
    assert(toast)
end
-- A download that fails: nothing changes, it can be tried again, and in the beta there is the way back.
out.beta = { "1.1.14", B }
for _i, reason in ipairs({ "offline", "damaged", "disk" }) do
    fetch_fails = reason
    look()
    local before, first = restarts, sheet
    sheet.on_confirm()
    check(before, restarts)
    check("1.1.13", meta.VERSION)
    assert(sheet ~= first)
    check("The beta could not be used", sheet.title)
end
out.stable = { "1.1.14", B }
Prefs.set("update_channel", "stable")
look()
local offered = sheet
sheet.on_confirm()
check(offered, sheet)                                   -- (the stable one only says why)
check("The new version could not be saved. Nothing was changed.", toast)
fetch_fails = nil
look()
taken("1.1.14", B)

print("update_channel_test: ok")
