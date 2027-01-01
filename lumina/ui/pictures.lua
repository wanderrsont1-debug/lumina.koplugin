-- lumina/ui/pictures.lua — Lumina
-- Pictures that take a while to draw (the case of a group of books, the labels of a cover, the round marks of the progress),
-- kept in memory: Home is painted whole at every tap, and drawing them each time would make a tap slow.
--
--   Pictures.get(key, files, draw)   the picture of that key, made by draw() (a Blitbuffer) when it is not there.
--                                    key: everything it depends on, except the covers of `files` and the
--                                    settings of the corners, the outline, the fonts and the night mode,
--                                    which are added here. nil when it could not be drawn.
--   Pictures.canvas(w, h, grey)      a new picture to draw on, all of that grey (by default, the one of the page)
--   Pictures.on(grey, paint)         runs paint() with that grey as the one of the page: what is drawn meanwhile has
--                                    it around the covers. White the rest of the time
--   Pictures.paper()                 the grey of the page (0 to 255)
--   Pictures.tone(grey)              that grey as it is on the page: darker on a grey one
--   Pictures.clear()                 lets go of all of them (a book is about to open, see data/memory.lua)
--
-- A picture belongs to this module: draw it and leave it. As the covers (data/covers.lua), the ones that are let
-- go are not freed by hand: something may still be drawing them, and Blitbuffer frees its memory by itself.

local Blitbuffer    = require("ffi/blitbuffer")
local Device        = require("device")
local logger        = require("logger")
local LuminaCovers  = require("lumina.data.covers")
local LuminaFonts   = require("lumina.data.fonts")
local LuminaPrefs   = require("lumina.data.prefs")

local Screen = Device.screen

-- A part of what the covers may take, but always enough for a page of them.
local SHARE, LEAST = 0.25, 1.5 * 1024 * 1024

local Pictures = {}

local kept, bytes, clock = {}, 0, 0      -- [key] = { bb, bytes, used }
local paper = 0xFF
local failed = {}

function Pictures.canvas(w, h, grey)
    -- (the covers have colours only on a screen that shows them)
    local kind = Screen:isColorEnabled() and Blitbuffer.TYPE_BBRGB32 or Blitbuffer.TYPE_BB8
    local bb = Blitbuffer.new(w, h, kind)
    bb:paintRect(0, 0, w, h, Blitbuffer.Color8(grey or paper))
    return bb
end

function Pictures.paper() return paper end

function Pictures.tone(grey) return math.floor(grey * paper / 0xFF + 0.5) end

function Pictures.on(grey, paint)
    local before = paper
    paper = grey
    local ok, err = pcall(paint)
    paper = before
    if not ok then error(err, 0) end
end

local function makeRoom()
    local most = math.max(LEAST, LuminaCovers.budget() * SHARE)
    while bytes > most do
        local oldest, used = nil, clock
        for key, p in pairs(kept) do
            if p.used < used then oldest, used = key, p.used end
        end
        if not oldest then return end        -- only the last one is left
        bytes = bytes - kept[oldest].bytes
        kept[oldest] = nil
    end
end

function Pictures.get(key, files, draw)
    local parts = {
        key, LuminaPrefs.coversSignature(), paper,
        tostring(Screen.night_mode), tostring(LuminaFonts.signature()),
    }
    for _i, file in ipairs(files or {}) do parts[#parts + 1] = file .. ":" .. LuminaCovers.version(file) end
    key = table.concat(parts, "|")
    clock = clock + 1
    local p = kept[key]
    if p then
        p.used = clock
        return p.bb
    end
    local ok, bb = pcall(draw)
    if not ok or not bb then
        if failed[key] then return nil end      -- (said once)
        failed[key] = true
        logger.warn("Lumina: could not draw a picture of the shelf:", tostring(bb))
        return nil
    end
    p = { bb = bb, bytes = tonumber(bb.stride) * bb:getHeight(), used = clock }
    kept[key] = p
    bytes = bytes + p.bytes
    makeRoom()
    return bb
end

function Pictures.clear()
    kept, bytes = {}, 0
end

return Pictures
