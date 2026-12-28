-- lumina/ui/home_pages.lua — Lumina
-- The Home tab when the home folder is open. It shows one thing at a time, on the whole shelf (Settings > Home > The Home tab shows, the
-- adjust button, or a tap on the name of the page):
--
--   volumes   the next volume of each series that is being read             (home_books.lua)
--   folders   the folders, and the books that are in none as one more card  (home_folders.lua)
--   picks     a few books to begin, at random                               (home_books.lua)
--   queue     what the reader wants to read, in order                       (home_books.lua)
--
-- A page with nothing to show says why, and offers two others. Inside a folder, and while books are being selected or are
-- waiting to be pasted, the tab has the files as they are (library_shelf.lua) and nothing of this.
--
--   HomePages.IDS                    the words above, in the order they are offered
--   HomePages.name(id), HomePages.icon(id)
--   HomePages.build(shelf, content, avail, list, draw)
--       the page shelf.page, body_w x avail. content: { folders, books } of the home folder. list: is it List and not
--       Grid? draw(entries, room): the entries (see toEntries) as the shelf draws them. Like the other pages of the shelf it
--       leaves in it what is where: total_pages, page_items, page_kinds and item_rects. Kinds: "reading" (a book: a tap opens
--       it), "details" (a book: a tap opens its page), "cards" (a folder) and "run" (a function)
--   HomePages.choose(shelf, anchor)  the menu with the four, next to `anchor` (the name of the page)
--   HomePages.set(shelf, id)         changes it
--   HomePages.shows(shelf, file)     is this book on it? (Recent does not repeat it)
--   HomePages.frame(w, h)            a Frame with only f.page, f.w and f.h: for f:text, f:lines, f:cover... on another screen
--
-- The other two files draw with a Frame, `f`: f.shelf, f.page (a Canvas), f.w x f.h, f.wide (held sideways), f.list, and
--   f:head(count, action)            the name of the page, with the arrow, and its rule. action: { text, icon, run }, a button
--                                    at the end of the line. Returns where the rest starts, as f:top(action) does
--   f:turn(total)                    how many pages there are; returns the one to draw
--   f:slot(item, kind, x, y, w, h)   what is where
--   f:cover(file, x, y, w, h, n)     n: a number over it
--   f:text(text, size, o), f:lines(text, size, w, most, o)   widgets: one line, or up to `most` (and its height). o: title,
--                                    bold, soft (grey), tile (over a card), max_width
--   f:button(x, y, w, h, text, icon)
--   f:empty(title, text, others)     nothing to show: why, and the pages to go to

local Blitbuffer    = require("ffi/blitbuffer")
local Device        = require("device")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TextWidget    = require("ui/widget/textwidget")
local _             = require("lumina.i18n")
local Canvas        = require("lumina.ui.canvas")
local CoverBadge    = require("lumina.ui.cover_badge")
local CoverProgress = require("lumina.ui.cover_progress")
local Kit           = require("lumina.ui.home_kit")
local LuminaMetrics = require("lumina.ui.metrics")
local LuminaPrefs   = require("lumina.data.prefs")
local LuminaWidgets = require("lumina.ui.widgets")
local Queue         = require("lumina.data.queue")
local Rounded       = require("lumina.ui.rounded")
local Tabs          = require("lumina.data.tabs")

local Screen = Device.screen
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
local function U(n) return Screen:scaleBySize(n) end
local TILE, SOFT, PILL = Blitbuffer.Color8(0xEE), Blitbuffer.Color8(0x55), Blitbuffer.Color8(0xDD)

local HomePages = { IDS = { "volumes", "folders", "picks", "queue" } }

-- (made each time, so they follow the language)
function HomePages.name(id)
    return ({ volumes = _("Next volumes"), folders = _("Folders"), picks = _("Random picks"), queue = _("My queue") })[id]
end

function HomePages.icon(id)
    return ({ volumes = "arrow-right", folders = "folder", picks = "dices", queue = "list-ordered" })[id]
end

function HomePages.set(shelf, id)
    if Tabs.setHome(id) then
        require("lumina.ui.toast").show(string.format(_("Also turned on: %s"), _("Folders in the Library")))
    end
    local now = shelf:live()
    now:rebuild()
    -- (only the shelf changed: Home does not have to be built again for it)
    if now.home then
        now.home.shelf_sig, now.home.queue_rev = LuminaPrefs.shelfSignature(), Queue.revision()
    end
end

function HomePages.choose(shelf, anchor)
    local items, now = {}, LuminaPrefs.choice("home_folders")
    for i, id in ipairs(HomePages.IDS) do
        items[i] = { text = HomePages.name(id), icon = HomePages.icon(id), checked = id == now, action = function()
            if id ~= now then HomePages.set(shelf, id) end
        end }
    end
    require("lumina.ui.book_menu").show{ items = items, anchor = anchor }
end

-- ── The frame ──
local Frame = {}
Frame.__index = Frame

function Frame:slot(item, kind, x, y, w, h)
    local s = self.shelf
    local i = #s.page_items + 1
    s.page_items[i], s.page_kinds[i], s.item_rects[i] = item, kind, { x = floor(x), y = floor(y), w = floor(w), h = floor(h) }
end

function Frame:turn(total)
    local s = self.shelf
    s.total_pages = max(1, total)
    s.page = max(1, min(s.page or 1, s.total_pages))
    return s.page
end

function Frame:text(text, size, o)
    o = o or {}
    return TextWidget:new{
        text = text, face = o.title and LuminaWidgets.titleFace(size) or LuminaWidgets.face(size), bold = o.bold,
        fgcolor = o.soft and SOFT or nil, bgcolor = o.tile and TILE or o.bgcolor, max_width = o.max_width,
    }
end

-- The size at which no word of a title is wider than `w` (it would be cut anywhere), or o.cut, a few points less than
-- `size`, when a word is wider even at o.least.
local function wholeWords(f, text, size, w, o)
    local longest = 0
    for word in text:gmatch("%S+") do longest = max(longest, #word) end
    for word in text:gmatch("%S+") do
        while #word >= longest - 3 do
            local t = f:text(word, size, { title = true, bold = o.bold })
            local fits = t:getSize().w <= w
            t:free()
            if fits then break end
            if size <= o.least then return o.cut end
            size = size - 1
        end
    end
    return size
end

function Frame:wholeWords(text, size, w, o) return wholeWords(self, text, size, w, o) end

-- (o.least: how small the letters of a title may get so that no word is cut in two. A word that is cut even so, as a name
-- without spaces, does not need them that small)
function Frame:lines(text, size, w, most, o)
    o = o or {}
    if o.title then size = wholeWords(self, text, size, floor(w), { bold = o.bold, least = o.least or size - 5, cut = size - 5 }) end
    local face = o.title and LuminaWidgets.titleFace(size) or LuminaWidgets.face(size)
    local spread = o.title and 0.1 or 0.3
    local box = TextBoxWidget:new{
        text = text, face = face, bold = o.bold, width = floor(w), alignment = "left", line_height = spread,
        fgcolor = o.soft and SOFT or nil, bgcolor = o.tile and TILE or nil,
        height = most * ceil((1 + spread) * face.size) + 1, height_adjust = true, height_overflow_show_ellipsis = true,
    }
    return box, box:getSize().h
end

-- How many lines of f:lines at this size there are in `room`.
function Frame:fits(size, room) return floor((room - 1) / ceil(1.3 * LuminaWidgets.face(size).size)) end

function Frame:lineHeight(size, bold) return Canvas.lineHeight(LuminaWidgets.face(size), bold) end

function Frame:cover(file, x, y, w, h, n)
    w, h = floor(w), floor(h)
    self.page:put(Rounded.cover(file, w, h, { fill = true }), x, y)
    if n then
        local number, size = CoverProgress.number(n)
        self.page:put(CoverBadge.Overlay:new{ w = w, h = h, rect = { x = 0, y = 0, w = w, h = h }, more = number, more_size = size }, x, y)
    end
end

-- "35%", unless the covers do not tell how far a book is.
function Frame:percent(b)
    if LuminaPrefs.progressLook() == "off" then return nil end
    return CoverProgress.text({ pct = max(0, min(1, b.percent or 0)) })
end

function Frame:bar(x, y, w, b)
    if LuminaPrefs.progressLook() ~= "off" then self.page:put(Kit.bar(floor(w), U(4), max(0, min(1, b.percent or 0))), x, y) end
end

local ICON = 15      -- dp
function Frame:button(x, y, w, h, text, icon)
    local t = self:text(text, 13, { bold = true, bgcolor = PILL, max_width = w - U(20) - (icon and U(ICON + 7) or 0) })
    local size = t:getSize()
    self.page:box(x, y, w, h, 0xDD, floor(h / 2))
    local tx = x + floor((w - size.w - (icon and U(ICON + 7) or 0)) / 2)
    if icon then
        self.page:put(Kit.icon(icon, U(ICON)), tx, y + (h - U(ICON)) / 2)
        tx = tx + U(ICON + 7)
    end
    self.page:put(t, tx, y + (h - size.h) / 2)
end

local function buttonWidth(f, o)
    local t = f:text(o.text, 13, { bold = true })
    local w = t:getSize().w
    t:free()
    return w + U(ICON + 7) + U(24)
end

function Frame:top(action) return Canvas.headingHeight() + (action and U(3) or 0) end

local ABOVE = 6      -- dp: the name and the button answer also a little over them
function Frame:head(count, action, name)
    local page, w, top = self.page, self.w, self:top(action)
    local tw, th = page:put(self:text(name or self.name, 15, { bold = true, max_width = floor(w * 0.6) }), 0, 0)
    page:put(Kit.icon("chevron-down", U(ICON)), tw + U(4), (th - U(ICON)) / 2 + U(1))
    local x = tw + U(ICON + 10)
    if count then
        local n = self:text(tostring(count), 14, { soft = true })
        x = x + page:put(n, x, (th - n:getSize().h) / 2) + U(12)
    end
    self:slot(function(rect) HomePages.choose(self.shelf, rect) end, "run", 0, -U(ABOVE), x, top + U(ABOVE) - U(2))
    local right = w
    if action then
        local bw, bh = buttonWidth(self, action), U(26)
        self:button(w - bw, floor((th - bh) / 2), bw, bh, action.text, action.icon)
        self:slot(action.run, "run", w - bw - U(6), -U(ABOVE), bw + U(6), top + U(ABOVE) - U(2))
        right = w - bw - U(12)
    end
    if right > x then page:box(x, th / 2, right - x, max(1, U(1)), 0xBB) end
    return top
end

function Frame:empty(title, text, others)
    local top = self:head()
    local w = min(self.w, U(430))
    local name, name_h = self:lines(title, 21, w, 2, { title = true, bold = true })
    local why, why_h = self:lines(text, 15, w, 3, { soft = true })
    local bh = U(40)
    local tall = name_h + U(8) + why_h + U(20) + bh
    local x, y = floor((self.w - w) / 2), top + max(0, floor((self.h - top - tall) * 0.4))
    self.page:put(name, x, y)
    self.page:put(why, x, y + name_h + U(8))
    y = y + tall - bh
    local half = floor((w - U(12)) / 2)
    for i, id in ipairs(others) do
        local bx = x + (i - 1) * (half + U(12))
        self:button(bx, y, half, bh, HomePages.name(id), HomePages.icon(id))
        self:slot(function() HomePages.set(self.shelf, id) end, "run", bx, y, half, bh)
    end
end

-- Cards that share the page: how many across and down, and their size, so that the most of the `n` there are show, and the
-- larger of two that show as many. o: most, how many across at the most; least, the least they can be high; height(w), how
-- high they look well with that width.
function HomePages.fill(width, room, gap, n, o)
    local down = max(1, floor((room + gap) / (o.least + gap)))
    local best, cols, rows, w, h = nil, nil, nil, nil, nil
    for c = o.most, 2, -1 do
        local r = min(down, ceil(n / c))
        local cw = floor((width - (c - 1) * gap) / c)
        local ch = min(floor((room + gap) / r) - gap, floor(o.height(cw)))
        local score = min(n, c * r) * 1e9 + cw * ch
        if not best or score > best then best, cols, rows, w, h = score, c, r, cw, ch end
    end
    return cols, rows, w, h
end

-- A frame with only its page, for a screen that wants the same text and covers (see group_page.lua).
function HomePages.frame(w, h) return setmetatable({ page = Canvas.of(w, h), w = w, h = h }, Frame) end

-- ── The page ──
function HomePages.build(shelf, content, avail, list, draw)
    local id = LuminaPrefs.choice("home_folders")
    local f = setmetatable({
        shelf = shelf, page = Canvas.of(shelf.body_w, avail), w = shelf.body_w, h = avail, wide = LuminaMetrics.isLandscape(),
        list = list, draw = draw, name = HomePages.name(id),
    }, Frame)
    shelf.page_items, shelf.page_kinds, shelf.item_rects, shelf.total_pages = {}, {}, {}, 1
    if id == "folders" then
        require("lumina.ui.home_folders").draw(f, content)
    else
        require("lumina.ui.home_books").draw[id](f)
    end
    return f.page
end

function HomePages.shows(shelf, file)
    return require("lumina.ui.home_books").shows(shelf, LuminaPrefs.choice("home_folders"), file)
end

return HomePages
