-- tests/share_image_test.lua — saving a picture (ui/share_image.lua): where it goes, that it never writes over
-- another, that night mode is off while it is drawn and back after it, and what happens when it fails.
-- Run from the plugin folder: luajit tests/share_image_test.lua
package.path = "./?.lua;" .. package.path
local screen, files, said = { night_mode = true }, {}, nil
package.preload["device"] = function() return { screen = screen } end
package.preload["logger"] = function() return { warn = function() end } end
package.preload["datastorage"] = function() return { getFullDataDir = function() return "/ko" end } end
package.preload["lumina.i18n"] = function() return function(s) return s end end
package.preload["lumina.ui.toast"] = function()
    return { show = function(t) said = t end, error = function(t) said = "error: " .. t end }
end
package.preload["util"] = function()
    return {
        makePath = function(dir) return dir ~= "/gone" end,
        getSafeFilename = function(s, _dir, limit) return (s:gsub("/", "_"):sub(1, limit or 240)) end,
        fileExists = function(p) return files[p] ~= nil end,
    }
end
local chosen
G_reader_settings = { readSetting = function() return chosen end }
local Share = require("lumina.ui.share_image")
local freed, full = 0, false
local function draw()
    assert(screen.night_mode == false, "drawn as in the day")
    return {
        writePNG = function(_, path) if full then error("no room") end files[path] = true end,
        free = function() freed = freed + 1 end,
    }
end

assert(Share.save("Dom Casmurro - Page 10", draw) == "/ko/screenshots/Dom Casmurro - Page 10.png")
assert(said == "Image saved in ko/screenshots" and screen.night_mode == true and freed == 1, said)
assert(Share.save("Dom Casmurro - Page 10", draw) == "/ko/screenshots/Dom Casmurro - Page 10 (2).png", "the first one stays")
assert(Share.save("Dom Casmurro - Page 10", draw) == "/ko/screenshots/Dom Casmurro - Page 10 (3).png")
local long = ("x"):rep(400)
local one, two = Share.save(long, draw), Share.save(long, draw)
assert(one ~= two and #one < 255 and two:match(" %(2%)%.png$"), "a very long name is cut, and still has its number")
chosen = "/sd/pictures/"
assert(Share.save("a/b", draw) == "/sd/pictures/a_b.png", "the folder chosen in KOReader")
chosen = "/gone"
assert(Share.save("c", draw) == "/ko/screenshots/c.png", "a folder that is not there any more")

full, freed = true, 0
assert(Share.save("d", draw) == nil and said:match("^error") and freed == 1, "no room left")
full = false
assert(Share.save("e", function() error("broken") end) == nil and said:match("^error"), "the drawing failed")
assert(screen.night_mode == true, "night mode is back even then")
print("ok")
