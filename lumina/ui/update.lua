-- lumina/ui/update.lua — Lumina
-- "Check for updates" (Settings > System): asks GitHub what there is for the channel that was chosen, shows
-- what is new in it and, with a yes, downloads it, puts it in and restarts KOReader. The work is in
-- lumina/data/updater.lua.
--
--   Update.check(done)        looks for a new version; done() runs if the channel changes on the way
--   Update.channel()          "stable" or "beta"
--   Update.choose(id, done)   changes the channel, asking first for the beta; done() runs when it changed
--   Update.version()          the version that is here, with its commit when it is known: "1.1.13 (70cf4cc)"
--
-- Nothing is downloaded by choosing a channel. Whatever fails leaves Lumina as it is, and in the beta
-- channel the sheet that says so also takes one back to the stable one.

local Device       = require("device")
local UIManager    = require("ui/uimanager")
local _            = require("lumina.i18n")
local ConfirmSheet = require("lumina.ui.confirm_sheet")
local LuminaMeta   = require("lumina.meta")
local LuminaPrefs  = require("lumina.data.prefs")
local Toast        = require("lumina.ui.toast")
local Updater      = require("lumina.data.updater")

local Update = {}

-- A version was put in and KOReader did not restart yet: what runs is still the one before.
local installed = false
local changed       -- the `done` of the check that is going on

function Update.channel() return LuminaPrefs.choice("update_channel") end

local function named(version, commit)
    return commit and version .. " (" .. commit:sub(1, 7) .. ")" or version
end

function Update.version() return named(LuminaMeta.VERSION, LuminaMeta.COMMIT) end

local function reasonText(reason)
    return ({
        unsafe  = _("The connection to GitHub could not be verified. Check the date and the Wi-Fi network of the device."),
        busy    = _("GitHub is asking to wait. Try again in an hour."),
        none    = _("There is no version of Lumina on GitHub to download."),
        damaged = _("The new version did not arrive as it should. Nothing was changed."),
        disk    = _("The new version could not be saved. Nothing was changed."),
    })[reason] or _("GitHub did not answer. Check the Wi-Fi and try again.")
end

-- What went wrong. In the beta channel, when it is the beta that is not there or not right (`came`: its download
-- had started), the way back to the stable one is offered at once.
local function say(reason, came)
    if Update.channel() ~= "beta" or not came and reason ~= "none" and reason ~= "damaged" then
        return Toast.error(reasonText(reason), { timeout = 6 })
    end
    ConfirmSheet.show{
        title = reason == "none" and _("There is no beta now") or _("The beta could not be used"),
        message = (reason == "none" and _("Nothing was changed.") or reasonText(reason)) .. "\n\n"
            .. _("You can stay in the Beta channel and try later, or go back to Stable, the published versions."),
        confirm_text = _("Go back to Stable"), cancel_text = _("Stay"),
        on_confirm = function()
            LuminaPrefs.set("update_channel", "stable")
            if changed then changed() end
            UIManager:nextTick(Update.check, changed)
        end,
    }
end

local function restart()
    if not Device:canRestart() then
        Toast.show(_("Done. Close KOReader and open it again to use the new version."), { timeout = 8 })
        return
    end
    local ok, ReaderUI = pcall(require, "apps/reader/readerui")
    require("lumina.ui.actions").run("restart", ok and ReaderUI.instance or nil)
end

local function install(info)
    local working = Toast.working(string.format(_("Downloading Lumina %s…"), info.version))
    -- What the restart needs is loaded now, while the files are still the ones of this version.
    require("lumina.ui.actions")
    require("lumina.ui.power_notice")
    local folder, why = Updater.fetch(info)
    local ok = folder
    if folder then ok, why = Updater.install(folder) end
    Toast.dismiss(working)
    if not ok then return say(why, true) end
    installed = true
    restart()
end

local function check()
    local beta = Update.channel() == "beta"
    local working = Toast.working(_("Looking for a new version…"))
    local info, why
    if beta then info, why = Updater.beta() else info, why = Updater.latest() end
    Toast.dismiss(working)
    if not info then return say(why) end
    local step = Updater.step(info, LuminaMeta.VERSION, LuminaMeta.COMMIT)
    if step == "same" then
        local text = beta and string.format(_("You have the latest beta, %s."), Update.version())
            or string.format(_("You have the latest version, %s."), LuminaMeta.VERSION)
        return Toast.show(text, { timeout = 4 })
    end
    if step == "older" and beta then
        return Toast.show(string.format(_("There is no newer beta: it is still %s, and you have %s."), info.version, LuminaMeta.VERSION),
            { timeout = 6 })
    end
    info.by_commit = step == "final"
    local notes = Updater.plain(info.notes, 420, 8)
    local title, message, yes
    if step == "older" then     -- (the stable channel, with a beta here)
        title = string.format(_("Go back to Lumina %s?"), info.version)
        message = string.format(_("You have version %s, which is not published yet. This puts the last published version in its place. KOReader restarts at the end; your settings and books stay as they are."), Update.version())
        yes = _("Go back")
    else
        title = beta and string.format(_("Beta of Lumina: %s"), named(info.version, info.commit))
            or string.format(_("Lumina %s is out"), info.version)
        message = (notes ~= "" and notes .. "\n\n" or "")
            .. string.format(_("You have version %s. KOReader restarts at the end; your settings and books stay as they are."),
                (beta or step == "final") and Update.version() or LuminaMeta.VERSION)
        yes = _("Update")
    end
    ConfirmSheet.show{
        title = title, message = message, confirm_text = yes, cancel_text = _("Not now"),
        on_confirm = function() UIManager:nextTick(install, info) end,
    }
end

function Update.check(done)
    changed = done
    if installed then return restart() end
    local ok, NetworkMgr = pcall(require, "ui/network/manager")
    -- (runWhenOnline drops `check`, and says nothing, when there is Wi-Fi but no internet)
    if ok and NetworkMgr.runWhenConnected then NetworkMgr:runWhenConnected(check) else check() end
end

function Update.choose(id, done)
    if id == Update.channel() then return end
    local function change(text)
        LuminaPrefs.set("update_channel", id)
        if done then done() end
        Toast.show(text, { timeout = 6 })
    end
    if id ~= "beta" then return change(_("Stable channel on. To go back to the published version now, tap Check for updates.")) end
    ConfirmSheet.show{
        title = _("Use the Beta channel?"),
        message = _("A beta comes before the tests on the Kindle are done: it can have bugs, leave shadows on the screen, be slow or still change. Your settings and books stay as they are, and you can go back to Stable here whenever you like."),
        confirm_text = _("Use Beta"),
        on_confirm = function() change(_("Beta channel on. To get the beta, tap Check for updates.")) end,
    }
end

return Update
