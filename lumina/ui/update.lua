-- lumina/ui/update.lua — Lumina
-- "Check for updates" (Settings > System): asks GitHub for the last release of Lumina, shows what
-- is new in it and, with a yes, downloads it, puts it in and restarts KOReader. The work is in
-- lumina/data/updater.lua.

local Device       = require("device")
local UIManager    = require("ui/uimanager")
local _            = require("lumina.i18n")
local ConfirmSheet = require("lumina.ui.confirm_sheet")
local LuminaMeta   = require("lumina.meta")
local Toast        = require("lumina.ui.toast")
local Updater      = require("lumina.data.updater")

local Update = {}

local function say(reason)
    local text = ({
        unsafe  = _("The connection to GitHub could not be verified. Check the date and the Wi-Fi network of the device."),
        busy    = _("GitHub is asking to wait. Try again in an hour."),
        none    = _("There is no version of Lumina on GitHub to download."),
        damaged = _("The new version did not arrive as it should. Nothing was changed."),
        disk    = _("The new version could not be saved. Nothing was changed."),
    })[reason] or _("GitHub did not answer. Check the Wi-Fi and try again.")
    Toast.error(text, { timeout = 6 })
end

-- What a release says of itself, as plain text and short enough for the sheet.
function Update.notes(text, max)
    max = max or 420
    local lines, size = {}, 0
    for line in (tostring(text or ""):gsub("\r", "") .. "\n"):gmatch("(.-)\n") do
        line = line:gsub("^%s*#+%s*", ""):gsub("^%s*[%-%*]%s+", "• "):gsub("%[([^%]]*)%]%([^%)]*%)", "%1")
            :gsub("[%*`]", ""):gsub("%s+$", "")
        if line ~= "" then
            if size + #line > max then
                lines[#lines + 1] = "…"
                break
            end
            lines[#lines + 1] = line
            size = size + #line
        end
    end
    return table.concat(lines, "\n")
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
    if not ok then return say(why) end
    restart()
end

local function check()
    local working = Toast.working(_("Looking for a new version…"))
    local info, why = Updater.latest()
    Toast.dismiss(working)
    if not info then return say(why) end
    if not Updater.isNewer(info.version, LuminaMeta.VERSION) then
        Toast.show(string.format(_("You have the latest version, %s."), LuminaMeta.VERSION), { timeout = 4 })
        return
    end
    local notes = Update.notes(info.notes)
    ConfirmSheet.show{
        title = string.format(_("Lumina %s is out"), info.version),
        message = (notes ~= "" and notes .. "\n\n" or "")
            .. string.format(_("You have version %s. KOReader restarts at the end; your settings and books stay as they are."), LuminaMeta.VERSION),
        confirm_text = _("Update"), cancel_text = _("Not now"),
        on_confirm = function() UIManager:nextTick(install, info) end,
    }
end

function Update.check()
    local ok, NetworkMgr = pcall(require, "ui/network/manager")
    if ok and NetworkMgr.runWhenOnline then NetworkMgr:runWhenOnline(check) else check() end
end

return Update
