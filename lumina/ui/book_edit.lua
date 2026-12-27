-- lumina/ui/book_edit.lua — Lumina
-- Two pages of the window of a book (book_details.lua is the window, book_kit.lua the pieces):
--
--   BookEdit.build(win)      Edit: the cover, the data of the book, each one with what it says now (a tap writes it), what
--                            the internet can fill in, and the file: rename, copy, move, select, delete
--   BookEdit.options(win)    More options: the stable pages of this book, reading its file again, the buttons of other
--                            plugins, erasing the progress, where the file is
--   Both give back the widget and the page (its spots and zones).
--
-- A field with nothing in it says "Add"; one that was corrected has a small pencil. "Restore original" and "Write to book"
-- are only there when something was corrected.

local _             = require("lumina.i18n")
local BookFacts     = require("lumina.data.book_facts")
local BookKit       = require("lumina.ui.book_kit")
local Fields        = require("lumina.ui.book_fields")
local LuminaWidgets = require("lumina.ui.widgets")
local Metadata      = require("lumina.data.metadata")
local Rounded       = require("lumina.ui.rounded")

local U, floor, max, min = BookKit.U, math.floor, math.max, math.min
local text, quiet, icon = BookKit.text, BookKit.quiet, BookKit.icon
local DOT = "  \u{00B7}  "

local BookEdit = {}

-- ── What each field says ──

-- The beginning of a synopsis, in one line: measuring all of it, to show a few words, takes long.
local function start(s)
    if not s then return nil end
    return (require("lumina.ui.editor_text").cut(s:sub(1, 600):gsub("%s+", " "), 120))
end

local function shown(win, key)
    local value = win:metaValue(key)
    if key == "pages" and not value then      -- (nobody wrote them down: the ones KOReader counted, in grey)
        local counted = win.facts.pages
        return counted and tostring(counted), true
    end
    if not value then return nil end
    if key == "authors" then return (value:gsub("%s*\n%s*", ", ")) end
    if key == "language" then return Metadata.languageName(value) end
    if key == "keywords" then return table.concat(BookFacts.words(value), ", ") end
    if key == "description" then return start(BookFacts.plain(value)) end
    if key == "series" then
        local n = win:metaValue("series_index")
        return value .. (n and DOT .. string.format(_("volume %s"), n) or "")
    end
    return value
end

local function isCustom(win, key)
    local custom = win.meta.custom
    return custom[key] ~= nil or key == "series" and custom.series_index ~= nil
end

-- One field: its name, what it says and, when it was corrected, a pencil.
local function field(p, win, key, x, y, w, h, label_w)
    local corrected = isCustom(win, key)
    local value, soft = shown(win, key)
    p:lead(LuminaWidgets.fitText(Fields.fieldLabel(key), { 14, 13, 12 }, label_w - U(8), { fgcolor = BookKit.QUIET }), x, y, h)
    local room = w - label_w - (corrected and U(22) or U(4))
    p:lead(value and text(value, 16, { color = soft and BookKit.QUIET or nil, max_w = room })
        or LuminaWidgets.fitText(_("Add"), { 16, 15, 14, 13, 12 }, room, { fgcolor = BookKit.PALE }), x + label_w, y, h)
    if corrected then p:tail(icon("pencil", 13), x + w, y, h) end
    p:spot("field:" .. key, x - U(8), y, w + U(12), h, function() win:editField(key) end)
end

-- ── The blocks ──

-- In one line, or in two when it needs them and they fit.
local function title(str, w, room)
    local line = text(str, 19, { bold = true })
    if line:getSize().w <= w then return line end
    line:free()
    local body = BookKit.para(str, 18, w, nil, { face = LuminaWidgets.face, bold = true, paper = require("ffi/blitbuffer").Color8(BookKit.PANEL) })
    local line_h = body:getLineHeight()
    if 2 * line_h > room then
        body:free()
        return text(str, 19, { bold = true, max_w = w })
    end
    if body:getSize().h <= 2 * line_h + 1 then return body end
    body:free()
    return BookKit.para(str, 18, w, 2 * line_h, { face = LuminaWidgets.face, bold = true, paper = require("ffi/blitbuffer").Color8(BookKit.PANEL) })
end

local function bookBlock(p, win, x, y, w, h)
    local cw = floor(min((h - U(24)) / BookKit.SPINE, w * 0.27))
    local ch = floor(cw * BookKit.SPINE)
    local pad = (h - ch) / 2
    p:box(x, y, w, h)
    p:put(Rounded.cover(win.file, cw, ch), x + U(14), y + pad)
    local size = U(30)
    local bx, by = x + U(14) + cw - size * 0.72, y + pad + ch - size * 0.72
    p:box(bx, by, size, size, 0, size / 2)
    p:middle(icon("image", 16, true), bx, by, size, size)
    p:spot("cover", x, y, cw + U(26), h, function() win:openCover() end)
    local tx = x + cw + U(42)
    local tw, half = w - cw - U(58), h / 2
    for i, key in ipairs({ "title", "authors" }) do
        local fy = y + (i - 1) * half
        if i > 1 then p:line(tx, fy, tw) end
        local label = quiet(Fields.fieldLabel(key), 13, tw)
        local value = shown(win, key)
        if not value then
            value = text(_("Add"), 16, { secondary = true, color = BookKit.PALE })
        elseif i == 1 then
            value = title(value, tw - U(22), half - label:getSize().h - U(8))
        else
            value = text(value, 17, { max_w = tw - U(22) })
        end
        local lh, vh = label:getSize().h, value:getSize().h
        local top = fy + (half - lh - vh - U(2)) / 2
        p:put(label, tx, top)
        p:put(value, tx, top + lh + U(2))
        if isCustom(win, key) then p:tail(icon("pencil", 13), tx + tw, top + lh + U(2), vh) end
        p:spot("field:" .. key, tx - U(10), fy, tw + U(20), half, function() win:editField(key) end)
    end
end

local ROWS = { { "series" }, { "keywords" }, { "description" }, { "language", "pages" }, { "publisher", "year" }, { "isbn" } }

local function dataBlock(p, win, x, y, w, row_h)
    p:box(x, y, w, #ROWS * row_h + U(10))
    local lx, inner = x + U(16), w - U(32)
    local label_w = min(U(96), floor(inner * 0.24))
    for i, keys in ipairs(ROWS) do
        local ry = y + U(5) + (i - 1) * row_h
        if i > 1 then p:line(lx, ry, inner) end
        if #keys == 1 then
            field(p, win, keys[1], lx, ry, inner, row_h, label_w)
        else
            local first = floor(inner * (p.wide and 0.53 or 0.57))
            field(p, win, keys[1], lx, ry, first - U(10), row_h, label_w)
            p:post(lx + first, ry + U(12), row_h - U(24))
            field(p, win, keys[2], lx + first + U(14), ry, inner - first - U(14), row_h, min(U(70), floor((inner - first) * 0.4)))
        end
    end
    return #ROWS * row_h + U(10)
end

local FILE_ACTIONS = {
    { "rename", "square-pen", _("Rename") }, { "copy", "copy", _("Copy") }, { "cut", "scissors", _("Move") },
    { "select", "list-checks", _("Select") }, { "delete", "trash-2", _("Delete") },
}

local function fileBlock(p, win, x, y, w, h, more_h)
    p:box(x, y, w, h + more_h)
    local list = {}
    for i, a in ipairs(FILE_ACTIONS) do
        list[i] = { name = "file:" .. a[1], icon = a[2], text = a[3], action = function() win:runFileAction(a[1]) end }
    end
    p:tiles(list, y, h, x, w)
    p:line(x + U(16), y + h, w - U(32))
    p:lead(icon("settings-2", 18), x + U(16), y + h, more_h)
    p:lead(LuminaWidgets.fitText(_("Stable pages and more options"), { 16, 15, 14 }, w - U(80), {}), x + U(46), y + h, more_h)
    p:tail(icon("chevron-right", 16), x + w - U(14), y + h, more_h)
    p:spot("options", x, y + h, w, more_h, function() win:openOptions() end)
end

function BookEdit.build(win)
    if not win.meta then win:loadMeta() end
    local p = BookKit.page()
    local y = p:bar(_("Edit"), function() win:dismiss() end, function() win:closeEdit() end)
    local any, writable = win:corrected()
    local gap, bh = U(12), U(44)
    local name = win.facts.name

    -- what does not change with the room there is; the rest goes to the rows
    local tile_h, more_h, head = U(62), U(46), U(26)
    local buttons = bh + (any and U(8) + bh or 0)
    local w, right_x = p.w, p.x
    local book_h, row_h = U(150), U(43)
    local room = p.H - U(p.wide and 16 or 24) - y
    if p.wide then
        w = floor((p.w - U(24)) / 2)
        right_x = p.right - w
        row_h = max(U(36), min(U(72), floor((room - U(10)) / #ROWS)))
        book_h = max(U(110), #ROWS * row_h + U(10) - gap - buttons - gap - head - tile_h - more_h)      -- (both sides end together)
    else
        local free = room - book_h - gap - U(10) - #ROWS * row_h - gap - buttons - gap - head - tile_h - more_h
        if free > 0 then
            local more = min(U(20), floor(free / 8))      -- (the cover takes two parts of it, and each row one)
            row_h, book_h = row_h + more, book_h + 2 * more
        else
            row_h = max(U(34), row_h + floor(free / #ROWS))
            book_h = max(U(110), book_h + min(0, free + #ROWS * (U(43) - row_h)))
        end
    end
    bookBlock(p, win, p.x, y, w, book_h)
    local ly = y + book_h + gap
    if p.wide then
        dataBlock(p, win, right_x, y, w, row_h)
    else
        ly = ly + dataBlock(p, win, p.x, ly, w, row_h) + gap
    end
    p:button{ name = "online", x = p.x, y = ly, w = w, h = bh, icon = "globe", text = _("Complete from the internet"), action = function() win:openOnline("edit") end }
    ly = ly + bh
    if any then
        ly = ly + U(8)
        local half = writable and floor((w - U(10)) / 2) or w
        p:button{ name = "restore", x = p.x, y = ly, w = half, h = bh, icon = "undo", text = _("Restore original"), action = function() win:restoreAllMeta() end }
        if writable then
            p:button{ name = "write", x = p.x + w - half, y = ly, w = half, h = bh, icon = "save", dark = true, text = _("Write to book"), action = function() win:writeMetaToBook() end }
        end
        ly = ly + bh
    end
    ly = ly + gap
    local tw = p:put(text(_("File"), 15, { bold = true }), p.x, ly)
    p:ends(quiet(name, 14, w - tw - U(20)), p.x + w, ly)
    fileBlock(p, win, p.x, ly + head, w, tile_h, more_h)
    return p:done(), p
end

-- ── More options ──

-- (the names they have in Settings > Reading a book > Stable pages)
local MODES = {
    { id = "off", text = _("Off") }, { id = "koreader", text = _("KOReader") }, { id = "metadata", text = _("Metadata") },
}

local function modeLine(win)
    local mode = win.sp_effective
    if mode == "off" then return _("The number of the page changes with the size of the letters.") end
    if mode == "koreader" then return _("The count of KOReader, or the one of the publisher when the book has it.") end
    if win.sp_pages then return string.format(_("The %d pages written in the data of the book."), win.sp_pages) end
    return _("There are no pages in the data of the book: the count of KOReader is used.")
end

local function block(p, x, y, w, rows)
    local h = U(60)
    p:box(x, y, w, #rows * h)
    for i, row in ipairs(rows) do
        local ry = y + (i - 1) * h
        if i > 1 then p:line(x + U(16), ry, w - U(32)) end
        p:lead(icon(row.icon, 20), x + U(16), ry, h)
        local a, b = text(row.text, 17, { max_w = w - U(68) }), quiet(row.detail, 13, w - U(68))
        local ah, b_h = a:getSize().h, b:getSize().h
        local top = ry + (h - ah - b_h - U(1)) / 2
        p:put(a, x + U(52), top)
        p:put(b, x + U(52), top + ah + U(1))
        p:spot(row.name, x, ry, w, h, row.action)
    end
    return y + #rows * h
end

function BookEdit.options(win)
    local p = BookKit.page()
    local y = p:bar(_("More options"), function() win:dismiss() end, function() win:closeOptions() end)
    local gap = U(p.wide and 16 or 22)

    y = p:heading(_("Stable pages"), y, win.sp_own and _("only in this book") or _("as in Settings"))
    p:choices{ name = "stable", x = p.x, y = y, w = p.w, h = U(42), items = MODES, id = win.sp_effective, pick = function(id) win:stableChoose(id) end }
    y = y + U(42) + U(8)
    p:put(quiet(modeLine(win), 14, p.w - U(8)), p.x + U(4), y)
    y = y + U(20)
    if win.sp_own then p:put(quiet(_("Tap the black one to follow Settings again."), 14, p.w - U(8)), p.x + U(4), y) end
    p:zone("stable", p.x, 0, p.w, y + U(20), tostring(win.sp_effective) .. tostring(win.sp_own))
    y = y + U(20) + gap

    y = p:heading(_("This book"), y)
    y = block(p, p.x, y, p.w, {
        { name = "again", icon = "refresh-cw", text = _("Read the data of the file again"), detail = _("For when you changed the book on the computer"),
          action = function() win:runOption("refresh") end },
        { name = "reset", icon = "undo", text = _("Erase the progress and the annotations"), detail = _("The book is as new again. It asks first"),
          action = function() win:runOption("reset") end },
    }) + gap

    local path = BookKit.para(win.file, 14, p.w, nil, { face = LuminaWidgets.secondaryFace, color = BookKit.QUIET })
    local path_h = path:getSize().h
    local list = win.plugin_buttons or {}
    if #list > 0 then
        local h, cell = U(44), floor((p.w - U(10)) / 2)
        local room = p.H - U(24) - path_h - U(26) - gap - y - U(26)
        local rows = max(1, floor((room + U(8)) / (h + U(8))))
        if rows * 2 < #list then rows = max(1, floor((room - U(48) + U(8)) / (h + U(8)))) end
        local pages = math.ceil(#list / (rows * 2))
        win.set_pages, win.set_page = pages, max(1, min(pages, win.set_page or 1))
        local first = (win.set_page - 1) * rows * 2
        y = p:heading(_("Other plugins"), y)
        local top, n = y, min(rows * 2, #list - first)
        for i = 1, n do
            local item = list[first + i]
            p:button{ name = "plugin:" .. (first + i), x = p.x + ((i - 1) % 2) * (cell + U(10)), y = y + floor((i - 1) / 2) * (h + U(8)), w = cell, h = h,
                text = item.text, off = not item.enabled, action = function() win:runPluginButton(item) end }
        end
        y = y + math.ceil(n / 2) * (h + U(8))
        if pages > 1 then
            require("lumina.ui.book_page").pager(p, win.set_page, pages, function(step) win:stepOptions(step) end, y)
            y = y + U(44)
        end
        p:zone("plugins", p.x, top, p.w, y - top, win.set_page)
        y = y + gap - U(8)
    end

    y = p:heading(_("Where the file is"), y)
    p:put(path, p.x, y)
    return p:done(), p
end

return BookEdit
