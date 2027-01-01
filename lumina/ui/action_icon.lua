-- lumina/ui/action_icon.lua — Lumina
-- The picture of a custom action (data/custom_actions.lua): an svg or png file,
-- or "lumina:<name>" for one of the plugin's own icons. Used by the card
-- at the top of Home (home_actions.lua), the Action center (controls.lua) and the icon picker (icon_picker.lua).
--
--   ActionIcon.path(spec)               the file of an icon spec, or nil when it is
--                                       not there (a file that was deleted)
--   ActionIcon.widget(spec, size, fallback)   a size x size widget; the plugin's
--                                       `fallback` icon (default "sparkles") when
--                                       the spec is empty or cannot be drawn
--   ActionIcon.isIconFile(name)         true for the files the picker lists (svg, png)
--   ActionIcon.builtinDir()             the plugin's own icons folder, or nil

local Blitbuffer = require("ffi/blitbuffer")
local IconWidget = require("ui/widget/iconwidget")
local lfs        = require("libs/libkoreader-lfs")
local LuminaMeta = require("lumina.meta")
local OptionSheet = require("lumina.ui.option_sheet")

local ActionIcon = {}

-- Icons that had another name up to 1.1.1, or that gave place to a drawing in the style of the others: an action
-- that was given one of them keeps its picture.
local RENAMED = {
    ["house"] = "home", ["droplet"] = "type-outline",
    ["square-arrow-right-enter"] = "square-pen", ["2square-arrow-right-enter"] = "enter",
    ["battery-classic"] = "battery", ["battery-empty"] = "battery",
    ["battery-classic-charging"] = "battery-charging", ["battery-lightning"] = "battery-charging",
    ["wifi-strong"] = "wifi",
    ["brick-wall"] = "grid-3x3",
    ["boxicons--highlight"] = "highlight", ["boxicons--highlight-filled"] = "highlight",
}

function ActionIcon.isIconFile(name)
    local l = tostring(name):lower()
    return l:match("%.svg$") ~= nil or l:match("%.png$") ~= nil
end

function ActionIcon.builtinDir()
    local probe = LuminaMeta.icon("plus.svg")
    return probe and probe:match("^(.*)/[^/]+$") or nil
end

function ActionIcon.path(spec)
    if type(spec) ~= "string" or spec == "" then return nil end
    local name = spec:match("^lumina:(.+)$")
    local path = name and LuminaMeta.icon((RENAMED[name] or name) .. ".svg") or spec
    if path and lfs.attributes(path, "mode") == "file" then return path end
    return nil
end

function ActionIcon.widget(spec, size, fallback)
    local path = ActionIcon.path(spec)
    if path then
        local ok, widget = pcall(function()
            return IconWidget:new{
                file = path, width = size, height = size,
                alpha = true, original_in_nightmode = false,
            }
        end)
        if ok and widget then return widget end
    end
    return OptionSheet.iconWidget(fallback or "sparkles", size, Blitbuffer.COLOR_BLACK)
end

return ActionIcon
