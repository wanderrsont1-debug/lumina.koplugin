-- _meta.lua — Lumina
-- The one file with the plugin's facts. KOReader reads `name`, `fullname` and
-- `description` for Plugin management; the rest (version, repo, license, the
-- folder, icon paths, debug mode) is used by Lumina itself — About, the
-- icons — through require("lumina.meta"), which main.lua points
-- at this file.
-- `name` is "lumina", as in main.lua. Recent versions of KOReader ignore it and
-- take the name of the folder, so the folder has to be called lumina.koplugin.
-- Change VERSION here when releasing (tools/release.sh publishes it).

local _ = require("lumina.i18n")

local LuminaMeta = {
    -- Read by KOReader.
    name        = "lumina",
    fullname    = _("Lumina"),
    description = _([[A calm home screen for KOReader: your recent books, your library, reading statistics and annotations.]]),

    -- Used by Lumina.
    NAME    = "Lumina",
    VERSION = "1.1.40",
    -- Where new versions come from (lumina/data/updater.lua): its releases on GitHub and, for who chose
    -- the Beta channel, what is in this branch.
    REPO    = "wanderrsont1-debug/lumina.koplugin",
    BETA    = "beta",
    -- The commit this copy was made from. Git writes it when it makes a package (export-subst, in
    -- .gitattributes); nil where the code is written.
    COMMIT  = ("$Format:%H$"):match("^%x+$"),
    LICENSE = "GPL-3.0",
    -- Developer tools, default state. When on: long-press the clock in the
    -- status bar to save a screenshot (see LuminaWidgets.statusBarFrame).
    -- Tapping the Lumina logo on the About page 10 times toggles it and
    -- saves the choice, which then wins over this default.
    DEBUG   = false,
}

-- Plugin folder (…/lumina.koplugin), from this file's own path.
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
