-- lumina/ui/case_card.lua — Lumina
-- The case of a series (see data/series_case.lua): its volumes together, in the drawing chosen in Settings > Covers > Series
-- in a case. The drawings are in case_art.lua.
--
--   CaseCard.build(case, w, h)     a w x h widget. case: { name, members }, the members with file, title and volume
--   CaseCard.thumb(look, w, h)     that drawing for the page of Settings; "off": a cover by itself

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

local Screen = Device.screen
local floor = math.floor

local CaseCard = {}

-- ── The widget ──
local Card = Widget:extend{ w = 0, h = 0, case = nil }

function Card:init()
    local files, entries = {}, {}
    for i, m in ipairs(self.case.members) do files[i], entries[i] = m.file, { file = m.file } end
    MyBooksData.resolve(entries)
    self.look = LuminaPrefs.choice("case_look")
    self.files = files
    self.o = { name = self.case.name, members = self.case.members, entries = entries }
    local key = { "case", self.look, self.w, self.h, self.o.name, tostring(LuminaPrefs.get("group_show")) }
    for i, m in ipairs(self.case.members) do
        local e = entries[i]
        key[#key + 1] = table.concat({ m.title, m.volume or "", e.status or "", floor((tonumber(e.percent) or 0) * 50) }, ",")
    end
    self.key = table.concat(key, "|")
end

function Card:getSize() return Geom:new{ w = self.w, h = self.h } end

function Card:paintTo(bb, x, y)
    local w, h, loose = self.w, self.h, CaseArt.loose(self.look)
    self.dimen = Geom:new{ x = x, y = y, w = w, h = h }
    local pic = Pictures.get(self.key, self.files, function()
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

function CaseCard.build(case, w, h) return Card:new{ case = case, w = w, h = h } end

-- ── The drawings of Settings ──
local TIMES = 3        -- (drawn that much larger, as they are on Home, and then made small)
local Thumb = Widget:extend{ w = 0, h = 0, look = nil }

function Thumb:getSize() return Geom:new{ w = self.w, h = self.h } end

function Thumb:paintTo(bb, x, y)
    local w = math.min(self.w, floor(self.h / 1.5))
    local pic = Pictures.get("case thumb|" .. self.look .. "|" .. w .. "x" .. self.h, nil, function()
        local W, H, example = w * TIMES, self.h * TIMES, CaseArt.example()
        local large = Blitbuffer.new(W, H, Blitbuffer.TYPE_BB8)
        large:fill(Blitbuffer.COLOR_WHITE)
        if self.look == "off" then
            large:blitFrom(CaseArt.cover(example, W, H), 0, 0, 0, 0, W, H)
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
