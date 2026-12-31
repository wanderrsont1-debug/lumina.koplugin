-- lumina/ui/case_card.lua — Lumina
-- The books of a group in a pile with a paper band round them, the picture beside a text (see group_card.lua, which asks for it).
-- The drawing is in case_art.lua. And the small example of every picture of a group, for the page of Settings.
--
--   CaseCard.build(name, files, w, h)   a w x h widget
--   CaseCard.covers(files)              the ones of those books that are seen in it, the one the reader is at first
--   CaseCard.example(look, w, h)        the covers of an example in one of the other pictures, a Blitbuffer
--   CaseCard.thumb(look, w, h)          every picture of a group for the page of Settings

local Blitbuffer    = require("ffi/blitbuffer")
local Geom          = require("ui/geometry")
local Widget        = require("ui/widget/widget")
local LuminaPrefs   = require("lumina.data.prefs")
local MyBooksData   = require("lumina.data.mybooks")
local CaseArt       = require("lumina.ui.case_art")
local Pictures      = require("lumina.ui.pictures")

local floor = math.floor

local CaseCard = {}

-- What is known of how far each of the books is (the same order).
local function statesOf(files)
    local entries = {}
    for i, file in ipairs(files) do entries[i] = { file = file } end
    return MyBooksData.resolve(entries)
end

-- The one the reader is at and the ones after it, which are behind it.
local BEHIND = 4
local function shown(files, entries)
    local out, at = {}, CaseArt.current(entries)
    for k = 0, math.min(BEHIND, #files - 1) do out[k + 1] = files[(at - 1 + k) % #files + 1] end
    return out
end

function CaseCard.covers(files) return shown(files, statesOf(files)) end

-- ── The widget ──
local Card = Widget:extend{ w = 0, h = 0, name = "", files = nil }

function Card:init()
    local entries, members = statesOf(self.files), {}
    local key = { "band", self.w, self.h, self.name, tostring(LuminaPrefs.get("group_show")) }
    for i, e in ipairs(entries) do
        members[i] = { file = e.file }
        key[#key + 1] = (e.status or "") .. "," .. floor((tonumber(e.percent) or 0) * 50)
    end
    self.o = { name = self.name, members = members, entries = entries }
    self.shown = shown(self.files, entries)
    self.key = table.concat(key, "|")
end

function Card:getSize() return Geom:new{ w = self.w, h = self.h } end

function Card:paintTo(bb, x, y)
    local w, h = self.w, self.h
    self.dimen = Geom:new{ x = x, y = y, w = w, h = h }
    local pic = Pictures.get(self.key, self.shown, function() return CaseArt.draw(self.o, w, h) end)
    if pic then bb:alphablitFrom(pic, x, y, 0, 0, w, h) end
end

function CaseCard.build(name, files, w, h) return Card:new{ name = name, files = files, w = w, h = h } end

-- ── The drawings of Settings ──
local TIMES = 3        -- (drawn that much larger, as they are on Home, and then made small)
local Thumb = Widget:extend{ w = 0, h = 0, look = nil }

function Thumb:getSize() return Geom:new{ w = self.w, h = self.h } end

-- The covers of the example in each of the other pictures, each in its place ({ x, y, w, h }, parts of the whole).
local PLACES = {
    plain = { { 0, 0, 1, 1 } },
    sheets = { { 0, 0, 1, 1 } },
    mosaic = { { 0, 0, 0.62, 1 }, { 0.62, 0, 0.38, 0.5 }, { 0.62, 0.5, 0.38, 0.5 } },
    four = { { 0, 0, 0.5, 0.5 }, { 0.5, 0, 0.5, 0.5 }, { 0, 0.5, 0.5, 0.5 }, { 0.5, 0.5, 0.5, 0.5 } },
}

local function drawPlaces(bb, look, x0, y0, w, h)
    local gap, example = 2 * TIMES, CaseArt.example()
    for i, p in ipairs(PLACES[look]) do
        local x, y = p[1] > 0 and floor(w * p[1]) + gap or 0, p[2] > 0 and floor(h * p[2]) + gap or 0
        local pw, ph = floor(w * (p[1] + p[3])) - x, floor(h * (p[2] + p[4])) - y
        local pic = CaseArt.cover(example, pw, ph, i)
        bb:blitFrom(pic, x0 + x, y0 + y, 0, 0, pw, ph)
        pic:free()
    end
end

function CaseCard.example(look, w, h)
    local bb = Blitbuffer.new(w, h, Blitbuffer.TYPE_BB8)
    bb:fill(Blitbuffer.COLOR_WHITE)
    drawPlaces(bb, look, 0, 0, w, h)
    return bb
end

function Thumb:paintTo(bb, x, y)
    local w = math.min(self.w, floor(self.h / 1.5))
    local pic = Pictures.get("group thumb|" .. self.look .. "|" .. w .. "x" .. self.h, nil, function()
        local W, H = w * TIMES, self.h * TIMES
        local large, black = Blitbuffer.new(W, H, Blitbuffer.TYPE_BB8), Blitbuffer.COLOR_BLACK
        large:fill(Blitbuffer.COLOR_WHITE)
        if self.look == "band" then
            local pile = CaseArt.draw(CaseArt.example(), W, H)
            large:alphablitFrom(pile, 0, 0, 0, 0, W, H)
            pile:free()
        elseif self.look == "sheets" then      -- (the two sheets, narrower the farther they are)
            local step = floor(H * 0.06)
            for i = 2, 1, -1 do
                local inset = floor(W * 0.06 * i)
                large:paintRect(inset, (2 - i) * step, W - 2 * inset, 3 * step, Blitbuffer.COLOR_WHITE)
                large:paintBorder(inset, (2 - i) * step, W - 2 * inset, 3 * step, TIMES, black)
            end
            drawPlaces(large, self.look, 0, 2 * step, W, H - 2 * step)
        else
            drawPlaces(large, self.look, 0, 0, W, H)
        end
        return require("ui/renderimage"):scaleBlitBuffer(large, w, self.h, true)
    end)
    if pic then bb:blitFrom(pic, x + floor((self.w - w) / 2), y, 0, 0, w, self.h) end
end

function CaseCard.thumb(look, w, h) return Thumb:new{ look = look, w = w, h = h } end

return CaseCard
