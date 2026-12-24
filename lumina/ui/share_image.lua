-- lumina/ui/share_image.lua — Lumina
-- Saves a picture made by Lumina (a highlight, the year of reading) as a PNG in the folder where KOReader
-- keeps its screenshots, and says where it is.
--
--   ShareImage.save(name, draw)   `draw` returns the picture (a Blitbuffer, let go of here). Returns the
--                                 path of the image, or nil when it could not be saved.

local Screen = require("device").screen
local logger = require("logger")
local util   = require("util")
local _      = require("lumina.i18n")
local Toast  = require("lumina.ui.toast")

local ShareImage = {}

-- The folder of the screenshots: the one chosen in KOReader, else its own.
local function folder()
    local dir = G_reader_settings:readSetting("screenshot_dir")
    if type(dir) ~= "string" or not util.makePath(dir) then
        dir = require("datastorage"):getFullDataDir() .. "/screenshots"
        util.makePath(dir)
    end
    return (dir:gsub("/+$", ""))
end

-- A path in `dir` that is not taken: two highlights can be on the same page. (The name is cut short before
-- the number goes on it: cut after, a long one would lose the number and never be free.)
local function freePath(dir, name)
    local n, path = 1, nil
    name = util.getSafeFilename(name, dir, 200)
    repeat
        path = dir .. "/" .. name .. (n > 1 and " (" .. n .. ")" or "") .. ".png"
        n = n + 1
    until not util.fileExists(path)
    return path
end

function ShareImage.save(name, draw)
    -- In night mode the covers are drawn turned over, for the screen to turn them back: not in a file.
    local night = Screen.night_mode
    Screen.night_mode = false
    local drawn, bb = pcall(draw)
    Screen.night_mode = night

    local ok, path = false, nil
    if drawn and bb then
        ok = pcall(function()
            path = freePath(folder(), name)
            bb:writePNG(path)
        end)
        bb:free()
    end
    if not (ok and util.fileExists(path)) then
        logger.warn("Lumina: the image could not be saved:", path or tostring(bb))
        Toast.error(_("The image could not be saved."))
        return nil
    end
    Toast.show(string.format(_("Image saved in %s"), path:match("([^/]+/[^/]+)/[^/]+$") or path), { timeout = 4 })
    return path
end

return ShareImage
