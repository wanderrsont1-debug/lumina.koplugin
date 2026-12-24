-- lumina/ui/big_cover.lua — Lumina
-- A book's cover at a large size, sharp: the pictures the cover browser keeps are as big as a cover
-- of a shelf, so here the picture comes from the book itself (as KOReader's own sleep screen does).
-- That takes a moment, so the last one is kept, already at its size.
--
--   BigCover.new(file, w, h)   -> the widget (inside w x h, in the shape of the picture, with the
--                                 outline and the corners of every cover), its width and its height
--
-- A book without a picture gets the cover Lumina draws.

local Blitbuffer     = require("ffi/blitbuffer")
local FrameContainer = require("ui/widget/container/framecontainer")
local ImageWidget    = require("ui/widget/imagewidget")
local lfs            = require("libs/libkoreader-lfs")
local Rounded        = require("lumina.ui.rounded")
local LuminaWidgets  = require("lumina.ui.widgets")

local BigCover = {}

local kept      -- { key, bb } the last one; bb is false for a book without a picture

local function currentUI()
    local RU = package.loaded["apps/reader/readerui"]
    local FM = package.loaded["apps/filemanager/filemanager"]
    return (RU and RU.instance) or (FM and FM.instance)
end

-- The picture of the book fitted in w x h, or nil.
local function picture(file, w, h)
    local key = table.concat({ file, w, h, lfs.attributes(file, "modification") or 0 }, "|")
    if kept and kept.key == key and kept.bb then return kept.bb end
    local ui = currentUI()
    if not (ui and ui.bookinfo) then return nil end
    local ok, bb = pcall(function() return ui.bookinfo:getCoverImage(ui.document, file) end)
    if not (ok and bb) then return nil end
    local bw, bh = bb:getWidth(), bb:getHeight()
    if bw < 2 or bh < 2 then return nil end
    local scale = math.min(w / bw, h / bh)
    local ok_s, scaled = pcall(function()
        return require("ui/renderimage"):scaleBlitBuffer(bb,
            math.max(1, math.floor(bw * scale)), math.max(1, math.floor(bh * scale)), true)
    end)
    if not (ok_s and scaled) then return nil end
    kept = { key = key, bb = scaled }
    return scaled
end

function BigCover.new(file, w, h)
    local line = LuminaWidgets.outlineWidth()
    local bb = picture(file, w - 2 * line, h - 2 * line)
    if not bb then
        local cover = Rounded.cover(file, w, h)
        local size = cover:getSize()
        return cover, size.w, size.h
    end
    local cover = Rounded.wrap(FrameContainer:new{
        bordersize = line, padding = 0, margin = 0, color = LuminaWidgets.outlineColor(),
        ImageWidget:new{ image = bb, image_disposable = false },
    }, line)
    return cover, bb:getWidth() + 2 * line, bb:getHeight() + 2 * line
end

return BigCover
