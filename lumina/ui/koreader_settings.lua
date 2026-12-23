-- lumina/ui/koreader_settings.lua — Lumina
-- Popup list of KOReader's global settings (read-only).

local Menu            = require("ui/widget/menu")
local UIManager       = require("ui/uimanager")
local _               = require("lumina.i18n")
local LuminaSettings  = require("lumina.data.settings")

local LuminaKOReaderSettings = {}

function LuminaKOReaderSettings.show()
    local items = LuminaSettings.getKOReaderItems()
    for _i, item in ipairs(items) do
        item.callback = function() end  -- display only, nothing to act on
    end

    local menu = Menu:new{
        title = _("KOReader Settings"),
        item_table = items,
        covers_fullscreen = true,
        is_borderless = true,
        is_popout = false,
    }
    UIManager:show(menu)
    return menu
end

return LuminaKOReaderSettings
