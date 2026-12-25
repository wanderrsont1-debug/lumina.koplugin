-- lumina/ui/grid_picker.lua — Lumina
-- The page of Settings > Home > Covers per page > Custom: a drawing of the page of covers and, under it
-- (beside it when there is little height), three numbers with an arrow over and under each:
-- columns, rows and the size of the covers, in % of the biggest that fits.
--
--   GridPicker.limits(measure, cols, rows)      -> most columns, most rows, least size
--   GridPicker.start(measure)                   -> the grid ("4x2@100") closest to the automatic one
--   GridPicker.build{ w, h, grid, measure, on_change }
--       -> the widget (w x h) and its buttons, { x, y, w, h, run } inside it
--
-- `measure(grid)` says how a page of covers comes out on the screen (LuminaHome.measureGrid,
-- LuminaMyBooks.measureGrid): the same sums the screen itself is laid out with, so what is drawn
-- here is what it will show. `grid` is an id of data/prefs.lua; nil asks for the automatic one.

local Blitbuffer    = require("ffi/blitbuffer")
local Device        = require("device")
local Geom          = require("ui/geometry")
local OverlapGroup  = require("ui/widget/overlapgroup")
local TextWidget    = require("ui/widget/textwidget")
local Widget        = require("ui/widget/widget")
local _             = require("lumina.i18n")
local LuminaMetrics = require("lumina.ui.metrics")
local LuminaPrefs   = require("lumina.data.prefs")
local LuminaWidgets = require("lumina.ui.widgets")
local OptionSheet   = require("lumina.ui.option_sheet")

local Screen = Device.screen
local function U(n) return Screen:scaleBySize(n) end

local PANEL     = Blitbuffer.COLOR_GRAY_E or Blitbuffer.COLOR_LIGHT_GRAY
local COVER     = Blitbuffer.Color8(0x55)
local BOARD     = Blitbuffer.Color8(0xAA)
local BUTTON    = Blitbuffer.Color8(0xDD)
local SIZE_STEP = 5

local GridPicker = {}

-- ── What can be chosen ──

-- How many columns and rows leave the covers no smaller than LuminaMetrics.minCoverW() (each with the
-- other as it is), and from what size on.
function GridPicker.limits(measure, cols, rows)
    local least = LuminaMetrics.minCoverW()
    local function fits(c, r)
        local m = measure(LuminaPrefs.gridId(c, r, 100))
        return m.rows == r and m.w >= least, m
    end
    local max_c = cols
    while max_c < LuminaMetrics.maxGridCols() and fits(max_c + 1, rows) do max_c = max_c + 1 end
    local max_r = rows
    while max_r < LuminaPrefs.GRID_ROWS_MAX and fits(cols, max_r + 1) do max_r = max_r + 1 end
    local _ok, m = fits(cols, rows)
    local min_s = math.ceil(least / m.w * 100 / SIZE_STEP) * SIZE_STEP
    return max_c, max_r, math.min(100, math.max(LuminaPrefs.GRID_SIZE_MIN, min_s))
end

function GridPicker.start(measure)
    local m = measure(nil)
    return LuminaPrefs.gridId(m.cols, m.rows, 100)
end

-- ── The drawing ──

local Preview = Widget:extend{ width = 0, height = 0, m = nil, pad = 14, radius = 16 }

function Preview:init() self.dimen = Geom:new{ w = self.width, h = self.height } end
function Preview:getSize() return self.dimen end

function Preview:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    local m, pad = self.m, U(self.pad)
    bb:paintRoundedRect(x, y, self.width, self.height, PANEL, U(self.radius))
    local k = math.min((self.width - 2 * pad) / m.width, (self.height - 2 * pad) / m.height)
    local x0 = x + math.floor((self.width - m.width * k) / 2)
    local y0 = y + math.floor((self.height - m.height * k) / 2)
    local function at(v) return math.floor(v * k + 0.5) end
    local w, h = math.max(1, at(m.w)), math.max(1, at(m.h))
    for r = 0, m.rows - 1 do
        local top = m.first + r * m.pitch
        for c = 0, m.cols - 1 do
            bb:paintRoundedRect(x0 + at(c * (m.w + m.gap)), y0 + at(top), w, h, COVER, math.min(U(4), math.floor(w / 6)))
        end
        if m.board then
            bb:paintRect(x0, y0 + at(top + m.h + m.tag), at(m.width), math.max(2, at(m.board)), BOARD)
        end
    end
end

-- A small one, for the row of a grid.
function GridPicker.thumb(m, w, h)
    return Preview:new{ width = w, height = h, m = m, pad = 5, radius = 7 }
end

-- ── The numbers ──

local Pill = Widget:extend{ width = 0, height = 0, icon = nil, enabled = true }

function Pill:init()
    self.dimen = Geom:new{ w = self.width, h = self.height }
    self.size = U(28)
    self.glyph = OptionSheet.iconWidget(self.icon, self.size)
    if not self.enabled then self.glyph = LuminaWidgets.faded(self.glyph) end
end
function Pill:getSize() return self.dimen end
function Pill:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    -- at its limit only the outline is left, with a light arrow
    local radius = math.floor(self.height / 2)
    if self.enabled then
        bb:paintRoundedRect(x, y, self.width, self.height, BUTTON, radius)
    else
        bb:paintBorder(x, y, self.width, self.height, math.max(1, U(1)), BUTTON, radius)
    end
    self.glyph:paintTo(bb, x + math.floor((self.width - self.size) / 2), y + math.floor((self.height - self.size) / 2))
end
function Pill:free() if self.glyph.free then self.glyph:free() end end

local function label(text, size, bold, max_w)
    return TextWidget:new{ text = text, face = LuminaWidgets.face(size), bold = bold, max_width = max_w }
end

function GridPicker.build(o)
    local W, H = o.w, o.h
    local cols, rows, size = LuminaPrefs.gridParts(o.grid)
    -- (saved with the screen or the fonts another way: what does not fit any more is shown as it comes out)
    local m = o.measure(o.grid)
    rows = math.min(rows, m.rows)
    local max_c, max_r, min_s = GridPicker.limits(o.measure, cols, rows)
    size = math.max(size, min_s)

    local fields = {
        { _("Columns"), tostring(cols), cols < max_c, cols > LuminaPrefs.GRID_COLS_MIN,
            function(d) return cols + d, rows, size end },
        { _("Rows"), tostring(rows), rows < max_r, rows > 1,
            function(d) return cols, rows + d, size end },
        { _("Size"), size .. "%", size < 100, size > min_s,
            function(d) return cols, rows, math.max(min_s, math.min(100, size + d * SIZE_STEP)) end },
    }

    local name_h  = label("Ag", 17):getSize().h
    local value_h = label("0", 42, true):getSize().h
    local pill_h, space = U(52), U(8)
    local block_h = name_h + space + pill_h + value_h + pill_h
    local total   = label(string.format(_("%d covers per page"), cols * rows), 18)
    local total_h = total:getSize().h
    local under_h = block_h + U(16) + total_h

    -- the drawing over the numbers, or beside them on a short page
    local px, py, pw, prev_w, prev_h
    if H - under_h - U(18) >= U(150) and W < U(700) then
        prev_w, prev_h = W, math.min(U(290), H - under_h - U(18))
        px, py, pw = 0, prev_h + U(18), W
    else
        prev_w, prev_h = math.floor(W * 0.46), math.min(H, U(330))
        px = prev_w + U(24)
        pw = W - px
        py = math.max(0, math.floor((prev_h - under_h) / 2))
    end

    local out = OverlapGroup:new{ dimen = Geom:new{ w = W, h = H } }
    local zones = {}
    local function put(widget, x, y)
        widget.overlap_offset = { x, y }
        out[#out + 1] = widget
    end
    put(Preview:new{ width = prev_w, height = prev_h, m = m }, 0, 0)

    local gap = U(14)
    local fw = math.floor((pw - 2 * gap) / 3)
    for i, f in ipairs(fields) do
        local x = px + (i - 1) * (fw + gap)
        local function centred(widget, y) put(widget, x + math.floor((fw - widget:getSize().w) / 2), y) end
        local function pill(icon, enabled, y, d)
            put(Pill:new{ width = fw, height = pill_h, icon = icon, enabled = enabled }, x, y)
            if not enabled then return end
            zones[#zones + 1] = {
                x = x, y = y, w = fw, h = pill_h,
                run = function()
                    local c, r, s = f[5](d)
                    -- more covers are smaller ones: the size may not go as low any more
                    local _c, _r, least = GridPicker.limits(o.measure, c, r)
                    o.on_change(LuminaPrefs.gridId(c, r, math.max(s, least)))
                end,
            }
        end
        local y = py
        centred(label(f[1], 17, false, fw), y)
        y = y + name_h + space
        pill("chevron-up", f[3], y, 1)
        y = y + pill_h
        centred(label(f[2], 42, true, fw), y)
        y = y + value_h
        pill("chevron-down", f[4], y, -1)
    end
    put(total, px + math.floor((pw - total:getSize().w) / 2), py + block_h + U(16))
    return out, zones
end

return GridPicker
