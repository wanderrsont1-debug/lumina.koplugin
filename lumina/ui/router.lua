-- lumina/ui/router.lua — Lumina
-- Switches between Lumina screens when a bottom-nav tab is tapped.

local UIManager       = require("ui/uimanager")

local LuminaRouter = {}

-- Tabs that have a screen.
local SCREENS = {
    home  = "lumina.ui.home",
    books = "lumina.ui.mybooks",
}

-- Shows the screen for `tab`, closing `current` first. `restore` is a
-- screen's saved return state (see session.lua), or nil.
-- `refresh` is the e-ink refresh for the new screen. Switching screens
-- flashes once by default ("flashui"), like the e-reader's own software
-- does when changing tabs, so every screen starts free of ghosting.
function LuminaRouter.show(tab, current, restore, refresh)
    local module = SCREENS[tab]
    if not module then return end
    if current and current.lumina_tab == tab then return end

    if current then UIManager:close(current) end
    local ScreenClass = require(module)
    local screen = ScreenClass:new{ restore = restore }
    UIManager:show(screen, refresh or "flashui")
    return screen
end

return LuminaRouter
