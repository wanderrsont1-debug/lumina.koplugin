-- lumina/ui/option_sheet.lua — Lumina
-- The icons of the screen: OptionSheet.iconWidget(name, size, fg), used by every file that draws one.
--
--   name   an svg of the icons folder ("grid", "list", ...), or the whole path of a picture the user chose
--   fg     its colour (black when nil)
--
-- "grid", "list" and "adjust" are drawn when the file is missing. (The name is from the sheet of options this file also had
-- until 1.1.8. It darkened the whole screen, which is slow on e-ink; what it did is in book_menu.lua, letter_card.lua and
-- number_card.lua.)

local Blitbuffer  = require("ffi/blitbuffer")
local Geom        = require("ui/geometry")
local ImageWidget = require("ui/widget/imagewidget")
local Widget      = require("ui/widget/widget")
local lfs         = require("libs/libkoreader-lfs")

local BLACK = Blitbuffer.COLOR_BLACK

local OptionSheet = {}

local function iconPath(name)
    -- (a picture the user chose, from any folder: see action_icon.lua)
    if name:find("/", 1, true) then return lfs.attributes(name, "mode") == "file" and name or nil, { name } end
    local ok, meta = pcall(require, "lumina.meta")
    local dir = ok and meta and meta.DIR
    if not dir then return nil, {} end
    local tried = {}
    for _i, sub in ipairs({ "/icons/", "/lumina/icons/", "/icons/toolbar/" }) do
        local path = dir .. sub .. name .. ".svg"
        tried[#tried + 1] = path
        if lfs.attributes(path, "mode") == "file" then return path, tried end
    end
    return nil, tried
end

local Glyph = Widget:extend{ kind = "adjust", size = 24, color = nil }

function Glyph:getSize() return Geom:new{ w = self.size, h = self.size } end
function Glyph:free() end

function Glyph:paintTo(bb, x, y)
    local s, t = self.size, math.max(2, math.floor(self.size / 12))
    local ink = self.color or BLACK
    if self.kind == "grid" then
        local c = math.floor((s - 2 * t) / 2)
        for i = 0, 1 do for j = 0, 1 do
            bb:paintBorder(x + i * (c + 2 * t), y + j * (c + 2 * t), c, c, t, ink, math.floor(c / 5))
        end end
    elseif self.kind == "list" then
        for i = 0, 2 do
            local ly = y + math.floor(s * (0.2 + 0.3 * i)) - math.floor(t / 2)
            bb:paintRect(x, ly, t * 2, t * 2, ink)
            bb:paintRect(x + t * 3, ly + math.floor(t / 2), s - t * 3, t, ink)
        end
    else -- adjust: two sliders
        for i = 0, 1 do
            local ly = y + math.floor(s * (0.3 + 0.4 * i))
            bb:paintRect(x, ly, s, t, ink)
            local kx = x + math.floor(s * (i == 0 and 0.65 or 0.3)) - t * 2
            bb:paintRoundedRect(kx, ly - t * 2, t * 4 + 2, t * 4 + 2, ink, t * 2 + 1)
        end
    end
end

-- An icon widget by name, tinted with fg (default black). The tint goes
-- through fgcolor with alpha = true, which keeps the svg background
-- transparent on a grey fill instead of painting it white.
local function iconWidget(name, size, fg)
    fg = fg or BLACK
    local path, tried = iconPath(name)
    if path then
        local ok, w = pcall(function()
            return ImageWidget:new{
                file = path, width = size, height = size,
                alpha = true, fgcolor = fg,
                original_in_nightmode = false,
                file_do_cache = false,
            }
        end)
        if ok and w then return w end
    end
    local okl, logger = pcall(require, "logger")
    if okl and logger then
        logger.warn("Lumina: icon '" .. name .. ".svg' not found, tried: " .. table.concat(tried, ", "))
    end
    return Glyph:new{ kind = name, size = size, color = fg }
end

OptionSheet.iconWidget = iconWidget

return OptionSheet
