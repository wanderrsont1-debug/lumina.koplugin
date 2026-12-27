-- lumina/ui/book_menu.lua — Lumina
-- The menu of holding a book or a folder, and of the other things that have a few options: a small box next to what was
-- held, black on white. Like the menu of the three dots (more_menu.lua, which says why), it darkens nothing, only its own
-- area is refreshed, and it opens in the panel's quickest mode, "fast". So there is nothing grey in it, and no cover:
-- the book is there, beside it.
--
-- From top to bottom, the same for a book and for a folder:
--   * the name, and a line about it. Tapping it opens the book or the folder;
--   * what to read in a folder (group_menu.lua);
--   * the tiles: what every book (or folder of its kind) has, side by side, an icon over a short name. One or two of
--     them have the name beside the icon;
--   * the other rows;
--   * what deletes or takes away, under a line of its own.
-- Who opens it:
--   * a book, wherever it is (`file`): Details, Annotations, Collections and Edit, then the rows of the queue and Select;
--   * an author, a series, a genre, a collection or a folder (`items` and `header`);
--   * the selection mode (`items` and `selected`);
--   * a tab or an action of Home, the end of a book, an action that is a menu: rows only.
--
--   LuminaBookMenu.show{ file | items, header, selected, anchor, near, screen, on_change, on_select, koreader }
--
-- items     a list of { text, icon, action = function, note, tile, danger, always }. The rows before the first tile stay
--           over the tiles, the others under them. `note` goes at the end of a row ("Dune, 42%"). `tile`: it is a tile, so
--           `text` is one short word. `danger`: at the end, under a line. `icon` can be a list: the first that exists
-- header    { title, subtitle, action }. With `path` (a folder) and no subtitle, it says how many items the folder has
-- selected  how many books are ticked: the title says it, and with none only the items with `always` are there
-- anchor    the area of the screen (a Geom) of what was held: the box goes under it, over it or beside it, where there is
--           room, and in the middle of the screen when there is no anchor
-- near      the x of the finger: an anchor that is wider than the box (a row of a list) has the box under the finger
--
-- For the tests, menu.hits is what can be tapped: { text, action, rect }, and menu.box is its area.

local Blitbuffer     = require("ffi/blitbuffer")
local Device         = require("device")
local Geom           = require("ui/geometry")
local GestureRange   = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local TextWidget     = require("ui/widget/textwidget")
local UIManager      = require("ui/uimanager")
local lfs            = require("libs/libkoreader-lfs")
local _              = require("lumina.i18n")
local Kit            = require("lumina.ui.home_kit")
local LuminaMeta     = require("lumina.meta")
local LuminaPopup    = require("lumina.ui.popup")
local LuminaWidgets  = require("lumina.ui.widgets")
local OptionSheet    = require("lumina.ui.option_sheet")
local Refresh        = require("lumina.ui.refresh")

local Screen = Device.screen
local floor, max, min = math.floor, math.max, math.min
local BLACK, WHITE = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE

local function U(n) return Screen:scaleBySize(n) end

local LuminaBookMenu = InputContainer:extend{
    modal = true,
    name = "lumina_book_menu",
    file = nil,
    items = nil,
    header = nil,
    selected = nil,
    anchor = nil,
    near = nil,
    screen = nil,     -- the Lumina screen it opened from
    on_change = nil,  -- runs after something changed in the book
    on_select = nil,  -- adds "Select" to a book, and runs when it is tapped
    koreader = false, -- the details page it opens has the "..." to KOReader's own menu
}

-- The first icon of `names` (a name or a list of names) whose svg exists in
-- the plugin's icons folder, so a missing file never shows as a stray glyph.
local function pickIcon(names)
    if type(names) ~= "table" then return names end
    for _i, name in ipairs(names) do
        local path = LuminaMeta.icon(name .. ".svg")
        if path and lfs.attributes(path, "mode") == "file" then return name end
    end
    return names[#names]
end

-- Title, author and format of a book, for its header.
local function bookText(file)
    local title, author
    local ok, BookInfo = pcall(require, "lumina.data.bookinfo")
    if ok and BookInfo then
        local ok_get, info = pcall(BookInfo.get, file)
        if ok_get and type(info) == "table" then
            if type(info.title) == "string" and info.title ~= "" then title = info.title end
            if type(info.authors) == "string" and info.authors ~= "" then
                local names = {}
                for name in info.authors:gmatch("[^\n]+") do
                    name = name:match("^%s*(.-)%s*$")
                    if name ~= "" then names[#names + 1] = name end
                end
                if #names > 0 then author = table.concat(names, ", ") end
            end
        end
    end
    if not title then
        title = (file:match("([^/]+)%.[^%.]+$") or file):gsub("[_]+", " "):gsub("%s+", " ")
    end
    local ext = (file:match("%.([^%./]+)$") or ""):upper()
    return title, author, ext
end

-- How many things a folder holds (the .sdr folders of the books do not count).
local function folderCount(path)
    local count = 0
    local ok, iter, state = pcall(lfs.dir, path)
    if ok then
        for name in iter, state do
            if name:sub(1, 1) ~= "." and not name:match("%.sdr$") then count = count + 1 end
        end
    end
    return count
end

local function itemsText(count)
    return count == 1 and _("1 item") or string.format(_("%d items"), count)
end

-- The rows about the reader's queue (see data/queue.lua), only when Home shows it.
function LuminaBookMenu:queueRows()
    local rows = {}
    local Queue = require("lumina.data.queue")
    if not Queue.on() then return rows end
    local function add(text, icon, change, done)
        rows[#rows + 1] = { text = text, icon = icon, action = function()
            local Toast = require("lumina.ui.toast")
            if not change(self.file) then
                Toast.error(_("The collections could not be saved."))
                return
            end
            Toast.show(type(done) == "function" and done() or done)
            if self.on_change then self.on_change() end
        end }
    end
    local function whereIsIt() return string.format(_("In the queue, in place %d."), Queue.place(self.file) or 0) end
    local place = Queue.place(self.file)
    if place then
        if place > 1 then add(_("Put first in the queue"), "arrow-up-wide-narrow", Queue.first, whereIsIt) end
        if place > 2 then add(_("One place up in the queue"), "chevron-up", Queue.up, whereIsIt) end
        add(_("Take out of the queue"), "square-minus", Queue.remove, _("Out of the queue."))
    elseif Queue.takes(self.file) then
        add(_("Put in the queue"), "square-plus", Queue.add, whereIsIt)
    end
    return rows
end

local function selectedText(n)
    if n == 0 then return _("No books selected") end
    return n == 1 and _("1 book selected") or string.format(_("%d books selected"), n)
end

-- The header (nil when there is none) and the items of this menu.
function LuminaBookMenu:collect()
    if self.selected then
        local items = {}
        for _i, item in ipairs(self.items) do
            if self.selected > 0 or item.always then items[#items + 1] = item end
        end
        return { title = selectedText(self.selected) }, items
    elseif self.items then
        local h = self.header
        if h and h.path and not h.subtitle then
            h = { title = h.title, action = h.action, subtitle = itemsText(folderCount(h.path)) }
        end
        return h, self.items
    end
    local title, author, ext = bookText(self.file)
    local items = {
        { text = _("Details"), action = "details", icon = "notepad-text", tile = true },
        { text = _("Annotations"), action = "annotations", icon = "bookmark", tile = true },
        { text = _("Collections"), action = "collections", icon = "book-marked", tile = true },
        { text = _("Edit"), action = "edit", icon = "pencil", tile = true },
    }
    -- the queue, when it is what Home shows; and what depends on where the book is: Select (Files, a collection, Uncollected)
    for _i, row in ipairs(self:queueRows()) do items[#items + 1] = row end
    if self.on_select then items[#items + 1] = { text = _("Select"), action = "select", icon = "crop" } end
    return { title = title, subtitle = author and author .. " \u{00B7} " .. ext or ext, action = "read" }, items
end

-- The groups of the menu, from top to bottom: lists of items, one of them with tiles = true. A line goes between them.
local function groupsOf(items)
    local over, tiles, under, danger = {}, { tiles = true }, {}, {}
    for _i, item in ipairs(items) do
        local list = item.danger and danger or item.tile and tiles or #tiles > 0 and under or over
        list[#list + 1] = item
    end
    local groups = {}
    for _i, list in ipairs{ over, tiles, under, danger } do
        if #list > 0 then groups[#groups + 1] = list end
    end
    return groups
end

-- Where a box of w x h goes, for what is at `a`.
local function place(a, w, h, near)
    local W, H, edge, air = Screen:getWidth(), Screen:getHeight(), U(8), U(4)
    if not a then return floor((W - w) / 2), floor((H - h) / 2) end
    local x = a.x + a.w / 2 <= W / 2 and a.x or a.x + a.w - w
    if near and a.w > w then x = near - w / 2 end
    local y = a.y + a.h + air
    if y + h > H - edge then y = a.y - air - h end
    if y < edge then
        -- (no room under it nor over it)
        y = a.y + (a.h - h) / 2
        if a.x + a.w + air + w <= W - edge then
            x = a.x + a.w + air
        elseif a.x - air - w >= edge then
            x = a.x - air - w
        end
    end
    return floor(max(edge, min(x, W - edge - w))), floor(max(edge, min(y, H - edge - h)))
end

-- The biggest letter that shows all these names whole in `room`, from `size` down.
local function sizeFor(items, size, room)
    while size > 9 do
        local widest = 0
        for _i, item in ipairs(items) do
            local t = TextWidget:new{ text = item.text, face = LuminaWidgets.face(size) }
            widest = max(widest, t:getSize().w)
            t:free()
        end
        if widest <= room then break end
        size = size - 1
    end
    return size
end

function LuminaBookMenu:build()
    self.widgets, self.drawn, self.lines, self.hits = {}, {}, {}, {}
    local function keep(w)
        self.widgets[#self.widgets + 1] = w
        return w
    end
    local function text(str, size, max_width)
        return keep(TextWidget:new{ text = str, face = LuminaWidgets.face(size), max_width = max_width })
    end
    local W, H = Screen:getWidth(), Screen:getHeight()
    local edge, side, gap, icon_size = U(8), U(18), U(16), U(22)
    local text_x = side + icon_size + gap
    self.border = U(2)
    local rim = self.border + U(6)
    local header, items = self:collect()
    local groups = groupsOf(items)

    -- How wide it is: as wide as its rows and its name need, between two limits.
    local widest = min(W - 2 * edge, U(400))
    local w, rows = (header or groups[1] and groups[1].tiles) and U(330) or U(200), 0
    for _i, group in ipairs(groups) do
        if not group.tiles then
            rows = rows + #group
            for j, item in ipairs(group) do
                local row = { item = item, label = text(item.text, 18, widest - text_x - side) }
                local need = text_x + row.label:getSize().w + side
                if item.note then
                    row.note = text(item.note, 14)
                    need = need + gap + row.note:getSize().w
                end
                group[j] = row
                w = max(w, need)
            end
        end
    end
    local arrow = header and header.action and U(20) + U(8) or 0
    if header then
        local t = TextWidget:new{ text = header.title, face = LuminaWidgets.titleFace(18), bold = true }
        w = max(w, t:getSize().w + U(2) + arrow + 2 * side)
        t:free()
    end
    w = min(w, widest)

    -- How tall: the rows get tighter when there are too many for the screen.
    local head_h, title, subtitle = 0, nil, nil
    if header then
        title = keep(Kit.title(header.title, { { 18, 1 }, { 18, 2 }, { 16, 3 } }, w - 2 * side - arrow, nil, WHITE))
        head_h = title:getSize().h
        if header.subtitle then
            subtitle = text(header.subtitle, 14, w - 2 * side - arrow)
            head_h = head_h + subtitle:getSize().h
        end
        head_h = head_h + U(12)
    end
    local line_h, row_h = U(9), U(48)
    local fixed = 2 * rim + head_h + line_h * (#groups - (header and 0 or 1))
    for _i, group in ipairs(groups) do
        if group.tiles then
            group.h = #group > 2 and U(68) or U(50)
            fixed = fixed + group.h
        end
    end
    if rows > 0 then row_h = min(row_h, floor((H - 2 * edge - fixed) / rows)) end
    local h = fixed + rows * row_h
    local x, y = place(self.anchor, w, h, self.near)
    self.box = Geom:new{ x = x, y = y, w = w, h = h }

    local function put(widget, wx, wy) self.drawn[#self.drawn + 1] = { widget = widget, x = floor(wx), y = floor(wy) } end
    local function hit(item, hx, hy, hw, hh)
        self.hits[#self.hits + 1] = { text = item.text or item.title, action = item.action,
            rect = Geom:new{ x = floor(hx), y = hy, w = floor(hw), h = hh } }
    end
    local function middle(widget, top, height) return top + (height - widget:getSize().h) / 2 end

    y = y + rim
    if header then
        put(title, x + side, y + U(4))
        if subtitle then put(subtitle, x + side, y + U(4) + title:getSize().h) end
        if header.action then
            local chevron = keep(OptionSheet.iconWidget("chevron-right", U(20), BLACK))
            put(chevron, x + w - side - U(20) + U(4), middle(chevron, y, head_h))
            hit(header, x, y, w, head_h)
        end
        y = y + head_h
    end
    for i, group in ipairs(groups) do
        if header or i > 1 then
            self.lines[#self.lines + 1] = { x = x + side, y = y + floor(line_h / 2), w = w - 2 * side }
            y = y + line_h
        end
        if group.tiles then
            local flat, air = #group <= 2, U(8)
            local tile_w = (w - 2 * air) / #group
            local room = floor(tile_w) - (flat and icon_size + U(24) or U(6))
            local size = sizeFor(group, flat and 16 or 14, room)
            for j, item in ipairs(group) do
                local tx = x + air + (j - 1) * tile_w
                local icon, name = keep(OptionSheet.iconWidget(pickIcon(item.icon), icon_size, BLACK)), text(item.text, size, room)
                local name_w = name:getSize().w
                if flat then
                    local ix = tx + (tile_w - icon_size - U(9) - name_w) / 2
                    put(icon, ix, middle(icon, y, group.h))
                    put(name, ix + icon_size + U(9), middle(name, y, group.h))
                else
                    put(icon, tx + (tile_w - icon_size) / 2, y + U(9))
                    put(name, tx + (tile_w - name_w) / 2, y + U(9) + icon_size + U(6))
                end
                hit(item, tx, y, tile_w, group.h)
            end
            y = y + group.h
        else
            for _j, row in ipairs(group) do
                local item, label, note = row.item, row.label, row.note
                local icon = keep(OptionSheet.iconWidget(pickIcon(item.icon), icon_size, BLACK))
                put(icon, x + side, middle(icon, y, row_h))
                put(label, x + text_x, middle(label, y, row_h))
                if note then
                    local room = w - text_x - label:getSize().w - gap - side
                    if note:getSize().w > room then note = room >= U(40) and text(item.note, 14, room) or nil end
                    if note then put(note, x + w - side - note:getSize().w, middle(note, y, row_h)) end
                end
                hit(item, x, y, w, row_h)
                y = y + row_h
            end
        end
    end
end

function LuminaBookMenu:init()
    self.dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    if Device:hasKeys() then self.key_events = { Close = { { Device.input.group.Back } } } end
    if Device:isTouchDevice() then
        self.ges_events = {
            TapMenu   = { GestureRange:new{ ges = "tap",   range = self.dimen } },
            SwipeMenu = { GestureRange:new{ ges = "swipe", range = self.dimen } },
        }
    end
    self:build()
end

function LuminaBookMenu:paintTo(bb)
    local b, r = self.box, LuminaPopup.boxRadius()
    bb:paintRoundedRect(b.x, b.y, b.w, b.h, BLACK, r)
    bb:paintRoundedRect(b.x + self.border, b.y + self.border, b.w - 2 * self.border, b.h - 2 * self.border, WHITE, r - self.border)
    for _i, line in ipairs(self.lines) do bb:paintRect(line.x, line.y, line.w, max(1, U(1)), BLACK) end
    for _i, d in ipairs(self.drawn) do d.widget:paintTo(bb, d.x, d.y) end
end

function LuminaBookMenu:onTapMenu(_ev, ges)
    -- What was tapped runs before the screen is painted again, so a page it opens does not wait for this one.
    for _i, hit in ipairs(self.hits) do
        if ges.pos:intersectWith(hit.rect) then
            self:onClose()
            self:run(hit.action)
            return true
        end
    end
    -- On the box but on nothing: it stays open.
    if not ges.pos:intersectWith(self.box) then self:onClose() end
    return true
end

function LuminaBookMenu:onSwipeMenu() return self:onClose() end

function LuminaBookMenu:run(action)
    if type(action) == "function" then
        action()
    elseif action == "read" then
        require("lumina.ui.reader").open(self.screen, self.file)
    elseif action == "details" then
        -- Outside the Library tab the details page has no "..." to KOReader's menu either.
        require("lumina.ui.book_details").show(self.file, self.screen, self.on_change, not self.koreader)
    elseif action == "select" then
        if self.on_select then self.on_select() end
    elseif action == "annotations" then
        -- Straight to the list of annotations of the details page (the bookmark).
        require("lumina.ui.book_details").show(self.file, self.screen, self.on_change, false, "annotations")
    elseif action == "collections" then
        -- The picker of the Collections row of Edit, on its own (no details page behind it).
        require("lumina.ui.book_details").pickCollections(self.file, self.on_change)
    elseif action == "edit" then
        -- Straight to the Edit screen of the details page (the pencil).
        require("lumina.ui.book_details").show(self.file, self.screen, self.on_change, false, "edit")
    end
end

function LuminaBookMenu:onClose()
    UIManager:close(self, "ui", self.box)
    return true
end

function LuminaBookMenu:onCloseWidget()
    for _i, w in ipairs(self.widgets) do
        if w.free then w:free() end
    end
    self.widgets, self.drawn = {}, {}
end

function LuminaBookMenu.show(opts)
    local menu = LuminaBookMenu:new(opts)
    UIManager:show(menu, "fast", menu.box)
    Refresh.settle(menu, menu.box, "fast")
    return menu
end

return LuminaBookMenu
