-- _meta.lua — Lumina
-- The one file with the plugin's facts. KOReader reads `name`, `fullname` and
-- `description` for Plugin management; the rest (version, repo, license, the
-- folder, icon paths, debug mode) is used by Lumina itself — About, the
-- icons — through require("lumina.meta"), which main.lua points
-- at this file.
-- `name` stays "lumina" so it matches main.lua and any saved enable/disable
-- choice. Change VERSION here when releasing.

local _ = require("lumina.i18n")

local LuminaMeta = {
    -- Read by KOReader.
    name        = "lumina",
    fullname    = _("Lumina"),
    description = _([[A mix of Kindle and Kobo for KOReader: a Home with swipeable recent books, My Books, and page navigation and annotation browsing.]]),

    -- Used by Lumina.
    NAME    = "Lumina",
    VERSION = "3.0.0",
    REPO    = "https://github.com/lautaroelkin/Lumina.koplugin",
    LICENSE = "GPL-3.0",
    -- Developer tools, default state. When on: long-press the clock in the
    -- status bar to save a screenshot (see LuminaWidgets.statusBarFrame).
    -- Tapping the Lumina logo on the About page 10 times toggles it and
    -- saves the choice, which then wins over this default.
    DEBUG   = false,
}

-- Plugin folder (…/Lumina.koplugin), from this file's own path.
LuminaMeta.DIR = (debug.getinfo(1, "S").source or ""):match("^@(.*)/_meta%.lua$")

-- True when debug mode is on: the saved toggle, or DEBUG when never toggled.
function LuminaMeta.debugOn()
    local saved = G_reader_settings and G_reader_settings:readSetting("lumina_settings")
    if type(saved) == "table" and saved.debug ~= nil then return saved.debug == true end
    return LuminaMeta.DEBUG
end

-- Full path of a file in the plugin's icons folder, or nil.
function LuminaMeta.icon(name)
    return LuminaMeta.DIR and (LuminaMeta.DIR .. "/icons/" .. name) or nil
end

return LuminaMeta
