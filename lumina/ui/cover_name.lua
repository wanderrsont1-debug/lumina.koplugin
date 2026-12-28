-- lumina/ui/cover_name.lua — Lumina
-- What is written under a cover in the grids of Home and of the Library, the only thing that goes there
-- (Settings > Covers > Name under the covers). It is off until one of these is chosen:
--
--   by_place   what tells the books of that place apart: in a series the volume and the title, with the books of an
--              author the title, anywhere else the title and the author
--   title      the title, on up to two lines
--   author     the first author
--   volume     "Vol. 3", under the books that are in a series
--
--   CoverName.height()        the height it takes under every cover: 0 when it is off
--   CoverName.of(look, o)     what it says: two texts, the second one lighter (or nil); a single text can take both
--                             lines (see LINES). nil when there is nothing to say. o: { title, author, series, volume,
--                             place }; place: "series" or "author", whose books are open
--   CoverName.make(w, o)      the widget, w x height(), or nil
--   CoverName.tellsVolume(place)   whether the volume is in it
--   CoverName.room(places, k, total, pitch)   how wide it can be under the cover k of a row (`places`: { x, w } for each):
--                             the cover is smaller than its column, and the text goes on under the space beside it, up to
--                             the next one or to the end of the row, `total`. pitch: from one column to the next

local Device        = require("device")
local Geom          = require("ui/geometry")
local TextWidget    = require("ui/widget/textwidget")
local Widget        = require("ui/widget/widget")
local _             = require("lumina.i18n")
local LuminaPrefs   = require("lumina.data.prefs")
local Names         = require("lumina.data.names")
local LuminaWidgets = require("lumina.ui.widgets")
local VolumeTitle   = require("lumina.ui.volume_title")

local Screen = Device.screen
local ceil, floor, max, min = math.ceil, math.floor, math.max, math.min
local function U(n) return Screen:scaleBySize(n) end

local CoverName = {}

local LINES = { by_place = 2, title = 2, author = 1, volume = 1 }
local SIZE, LIGHT_SIZE = 13, 12
local ABOVE = 4                    -- dp, between the cover and the text (its shadow goes a little under it)
local BESIDE = 10                  -- dp, between the text of a book and the one of the next

local function strong() return LuminaWidgets.titleFace(SIZE) end
local function light() return LuminaWidgets.secondaryFace(LIGHT_SIZE) end
local function lineHeight() return ceil((1 + VolumeTitle.SPREAD) * strong().size) end

function CoverName.height()
    local lines = LINES[LuminaPrefs.nameLook()]
    return lines and U(ABOVE) + lines * lineHeight() + 1 or 0
end

local function filled(s) return type(s) == "string" and s:find("%S") and s or nil end

local function volumeText(n)
    n = tonumber(n)
    return n and string.format(_("Vol. %s"), n == floor(n) and string.format("%d", n) or tostring(n)) or nil
end

-- What a title says besides its series and its volume, which are told already: "Naruto, Vol. 3" nothing,
-- "Naruto, Vol. 3: Dreams" only "Dreams", "Dune Messiah" all of it.
local function beyond(title, series)
    local head = VolumeTitle.split(title)
    if not head or not series or Names.lower(head) ~= Names.lower(series) then return title end
    local rest = title:sub(#head + 1):match("^%D*%d+%.?%d*[%s%)%]]*(.*)$") or ""
    rest = rest:gsub("^[%s,:;%-%.]+", ""):gsub("^\u{2013}%s*", ""):gsub("^\u{2014}%s*", "")
    return filled(rest)
end

function CoverName.of(look, o)
    local title, author, volume = filled(o.title), filled(o.author), volumeText(o.volume)
    if look == "title" then return title end
    if look == "author" then return author end
    if look == "volume" then return volume end
    if look ~= "by_place" then return nil end
    if o.place == "series" and volume then return volume, title and beyond(title, filled(o.series)) end
    if o.place then return title end
    return title or author, title and author
end

-- Whether it tells the volume of the books of that place already (the cover does not say it again, see cover_labels.lua).
function CoverName.tellsVolume(place)
    local look = LuminaPrefs.nameLook()
    return look == "volume" or look == "by_place" and place == "series"
end

function CoverName.room(places, k, total, pitch)
    local here, following = places[k], places[k + 1]
    local free = (following and following.x - U(BESIDE) or total) - here.x
    return max(here.w, min(free, pitch - U(BESIDE)))
end

local Name = Widget:extend{ width = 0, height = 0 }

function Name:init() self.dimen = Geom:new{ w = self.width, h = self.height } end
function Name:getSize() return self.dimen end

function Name:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    local top = y + U(ABOVE)
    if self.box then return self.box:paintTo(bb, x, top) end
    local line = lineHeight()
    for i, t in ipairs(self) do      -- (the letters are in the middle of their line, which is lower than the widget)
        t:paintTo(bb, x, top + (i - 1) * line + floor((line - t:getSize().h) / 2))
    end
end

function Name:free()
    if self.box then self.box:free() end
    for _i, t in ipairs(self) do t:free() end
end

function CoverName.make(w, o)
    local look = LuminaPrefs.nameLook()
    local first, second = CoverName.of(look, o)
    if not first then return nil end
    local name = Name:new{ width = w, height = CoverName.height() }
    if second or LINES[look] == 1 then
        name[1] = TextWidget:new{ text = VolumeTitle.line(first, strong(), w, true), face = strong(), bold = true, max_width = w }
        if second then
            name[2] = TextWidget:new{ text = VolumeTitle.line(second, light(), w), face = light(),
                fgcolor = LuminaWidgets.subtitleColor(), max_width = w }
        end
    else
        name.box = VolumeTitle.box(first, strong(), w, LINES[look])
    end
    return name
end

return CoverName
