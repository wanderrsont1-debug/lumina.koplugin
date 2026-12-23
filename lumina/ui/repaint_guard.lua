-- lumina/ui/repaint_guard.lua — Lumina
-- Stops windows hidden under a full-screen Lumina screen from refreshing
-- the display. The file browser below Lumina (and plugins drawing on it,
-- such as a clock in its title bar) can redraw itself every minute; KOReader
-- then repaints and refreshes the screen although nothing visible changed.
--
-- UIManager:setDirty is wrapped: a request for a window that has a
-- full-screen Lumina screen above it in the window stack is dropped.
-- Everything else goes through untouched, including requests for Lumina's
-- own screens, popups and dialogs, and requests not naming a window. When
-- a Lumina screen closes it is removed from the stack first, so the windows
-- below are repainted normally then.

local UIManager = require("ui/uimanager")

local LuminaRepaintGuard = {}

local function isLuminaScreen(w)
    return w and w.covers_fullscreen and type(w.name) == "string" and w.name:sub(1, 7) == "lumina_"
end

-- True when `widget` is a window in the stack that is fully covered: any
-- window under a full-screen Lumina screen, or a Lumina screen parked under
-- the reader (or another full-screen window) while a book is open.
local function hiddenUnderLumina(widget)
    if type(widget) ~= "table" then return false end
    local stack = UIManager._window_stack
    if type(stack) ~= "table" then return false end
    local lumina_above, fullscreen_above = false, false
    for i = #stack, 1, -1 do
        local w = stack[i].widget
        if w == widget then
            return lumina_above or (isLuminaScreen(widget) and fullscreen_above)
        end
        if isLuminaScreen(w) then lumina_above = true end
        if w and w.covers_fullscreen then fullscreen_above = true end
    end
    return false  -- not a window (a part of one): leave it alone
end

-- Installs the wrapper once per KOReader session (Restart Lumina reloads
-- this module, so the flag lives on UIManager).
function LuminaRepaintGuard.install()
    if UIManager._lumina_repaint_guard then return end
    local orig = UIManager.setDirty
    UIManager._lumina_repaint_guard = orig
    UIManager.setDirty = function(um, widget, ...)
        if hiddenUnderLumina(widget) then return end
        return orig(um, widget, ...)
    end
end

return LuminaRepaintGuard
