-- lumina/ui/case_card.lua — Lumina
-- The books of a group, a series, an author, a genre, a collection or a folder, together in a case (see group_card.lua, which asks
-- for it). The drawings are in case_art.lua.
--
--   CaseCard.build(name, files, w, h, look)   a w x h widget. look: one of the cases of case_art.lua
--   CaseCard.covers(files)                    the ones of those books whose covers any of the drawings shows
--   CaseCard.example(look, w, h)              the covers of an example in one of the pictures with no case, a Blitbuffer
--   CaseCard.thumb(look, w, h)                every picture of a group for the page of Settings, also the ones with no case

local Blitbuffer    = require("ffi/blitbuffer")
local Device        = require("device")
local Geom          = require("ui/geometry")
local Widget        = require("ui/widget/widget")
local LuminaPrefs   = require("lumina.data.prefs")
local MyBooksData   = require("lumina.data.mybooks")
local CaseArt       = require("lumina.ui.case_art")
local LuminaWidgets = require("lumina.ui.widgets")
local Pictures      = require("lumina.ui.pictures")
local Rounded       = require("lumina.ui.rounded")
local Spine         = require("lumina.ui.spine")

local Screen = Device.screen
local floor = math.floor

local CaseCard = {}

-- What is known of how far each of the books is (the same order).
local function statesOf(files)
    local entries = {}
    for i, file in ipairs(files) do entries[i] = { file = file } end
    return MyBooksData.resolve(entries)
end

-- The one the reader is at and the ones after it, which are behind it in some drawings, and the first ones, whose spines are in
-- the others.
local BEHIND = 4
local function shown(files, at)
    local out, there = {}, {}
    local function add(file)
        if file and not there[file] then out[#out + 1], there[file] = file, true end
    end
    for k = 0, math.min(BEHIND, #files - 1) do add(files[(at - 1 + k) % #files + 1]) end
    for i = 1, CaseArt.SPINES do add(files[i]) end
    return out
end

function CaseCard.covers(files) return shown(files, CaseArt.current(statesOf(files))) end

-- ── The widget ──
local Card = Widget:extend{ w = 0, h = 0, name = "", files = nil, look = "box" }

function Card:init()
    local entries, members = statesOf(self.files), {}
    local key = { "case", self.look, self.w, self.h, self.name, tostring(LuminaPrefs.get("group_show")) }
    local meta = require("lumina.ui.library_shelf").bookMeta
    for i, e in ipairs(entries) do
        local m = { file = e.file }
        if i <= CaseArt.SPINES then      -- (only there is it read)
            local known = meta(e.file)
            m.title, m.volume = known.title, Spine.volume(known.series_index)
        end
        members[i] = m
        key[#key + 1] = table.concat({ m.title or "", m.volume or "", e.status or "", floor((tonumber(e.percent) or 0) * 50) }, ",")
    end
    self.o = { name = self.name, members = members, entries = entries }
    self.shown = shown(self.files, CaseArt.current(entries))
    self.key = table.concat(key, "|")
end

function Card:getSize() return Geom:new{ w = self.w, h = self.h } end

function Card:paintTo(bb, x, y)
    local w, h, loose = self.w, self.h, CaseArt.loose(self.look)
    self.dimen = Geom:new{ x = x, y = y, w = w, h = h }
    local pic = Pictures.get(self.key, self.shown, function()
        local made = CaseArt.draw(self.look, self.o, w, h)
        if not loose then
            LuminaWidgets.boxOutline(made, w, h)
            if Screen.night_mode then made:invertRect(0, 0, w, h) end       -- (it keeps its colours, as the covers do)
        end
        return made
    end)
    if not pic then return end
    if loose then return bb:alphablitFrom(pic, x, y, 0, 0, w, h) end
    Rounded.card(bb, pic, x, y, w, h, Rounded.enabled() and Rounded.boxRadius() or 0, LuminaWidgets.boxLine())
end

function CaseCard.build(name, files, w, h, look) return Card:new{ name = name, files = files, w = w, h = h, look = look } end

-- ── The drawings of Settings ──
local TIMES = 3        -- (drawn that much larger, as they are on Home, and then made small)
local Thumb = Widget:extend{ w = 0, h = 0, look = nil }

function Thumb:getSize() return Geom:new{ w = self.w, h = self.h } end

-- The pictures with no case: the covers of the example, each in its place ({ x, y, w, h }, parts of the whole).
local PLACES = {
    plain = { { 0, 0, 1, 1 } },
    sheets = { { 0, 0, 1, 1 } },
    mosaic = { { 0, 0, 0.62, 1 }, { 0.62, 0, 0.38, 0.5 }, { 0.62, 0.5, 0.38, 0.5 } },
    four = { { 0, 0, 0.5, 0.5 }, { 0.5, 0, 0.5, 0.5 }, { 0, 0.5, 0.5, 0.5 }, { 0.5, 0.5, 0.5, 0.5 } },
}

local function drawPlaces(bb, look, example, w, h)
    local gap = 2 * TIMES
    for i, p in ipairs(PLACES[look]) do
        local x, y = p[1] > 0 and floor(w * p[1]) + gap or 0, p[2] > 0 and floor(h * p[2]) + gap or 0
        local pw, ph = floor(w * (p[1] + p[3])) - x, floor(h * (p[2] + p[4])) - y
        local pic = CaseArt.cover(example, pw, ph, i)
        bb:blitFrom(pic, x, y, 0, 0, pw, ph)
        pic:free()
    end
    if look ~= "sheets" then return end
    -- (the white band with the name, and the line round the card)
    bb:paintRect(0, 0, w, floor(h * 0.3), Blitbuffer.COLOR_WHITE)
    bb:paintRect(floor(w * 0.15), floor(h * 0.12), floor(w * 0.55), floor(h * 0.06), Blitbuffer.COLOR_BLACK)
    bb:paintBorder(0, 0, w, h, TIMES, Blitbuffer.COLOR_BLACK)
end

function CaseCard.example(look, w, h)
    local bb = Blitbuffer.new(w, h, Blitbuffer.TYPE_BB8)
    bb:fill(Blitbuffer.COLOR_WHITE)
    drawPlaces(bb, look, CaseArt.example(), w, h)
    return bb
end

function Thumb:paintTo(bb, x, y)
    local w = math.min(self.w, floor(self.h / 1.5))
    local pic = Pictures.get("case thumb|" .. self.look .. "|" .. w .. "x" .. self.h, nil, function()
        local W, H, example = w * TIMES, self.h * TIMES, CaseArt.example()
        local large = Blitbuffer.new(W, H, Blitbuffer.TYPE_BB8)
        large:fill(Blitbuffer.COLOR_WHITE)
        if PLACES[self.look] then
            drawPlaces(large, self.look, example, W, H)
        elseif CaseArt.loose(self.look) then
            large:alphablitFrom(CaseArt.draw(self.look, example, W, H), 0, 0, 0, 0, W, H)
        else
            large:blitFrom(CaseArt.draw(self.look, example, W, H), 0, 0, 0, 0, W, H)
        end
        return require("ui/renderimage"):scaleBlitBuffer(large, w, self.h, true)
    end)
    if pic then bb:blitFrom(pic, x + floor((self.w - w) / 2), y, 0, 0, w, self.h) end
end

function CaseCard.thumb(look, w, h) return Thumb:new{ look = look, w = w, h = h } end

return CaseCard
