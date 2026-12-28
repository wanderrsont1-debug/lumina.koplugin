-- lumina/ui/folder_index.lua — Lumina
-- The Files tab of the Library with an index (Settings > Library > Folders in the Library, or the adjust button; the
-- tab is called Folders then): on the left the folders, always there, and on the right the books of the one that is
-- chosen, in the view of the Library (list, grid or names). A tap on a folder changes only the right side.
--
--   All books        12        Robots                 2 of 3 read
--   -----------------------    [cover] [cover] [cover]
--   Asimov            3
--   Robots
--   King              4
--
-- The folder that is open is the one of the screen (screen.folder), as without the index: the home folder is "All
-- books", or the ones in no folder when screen.loose is on. What a folder has inside is in data/folders.lua. The screen
-- draws and turns the pages of the right side as it always does, with the measures of FolderIndex.bands.
--
--   FolderIndex.on()                        is it chosen?
--   FolderIndex.bands(full)                 -> the measures of the screen (mybooks.lua) with a narrower list beside
--                                              the index and a title over it
--   FolderIndex.read(books, root, dirs)     -> { folders, loose, all }: folders as in Folders.split, with the ones
--                                              that have no books (dirs: the folders on the disk); all: every file
--   FolderIndex.scope(index, root, folder, loose)   -> the line of the index that is on, and the files it has
--   FolderIndex.build(screen, body)         the index, the title and the body
--   FolderIndex.tap(screen, pos), hold(screen, pos), swipe(screen, ges)   true when it was for the index or the title

local Blitbuffer        = require("ffi/blitbuffer")
local Device            = require("device")
local Geom              = require("ui/geometry")
local TextWidget        = require("ui/widget/textwidget")
local _                 = require("lumina.i18n")
local Alphabet          = require("lumina.data.alphabet")
local Canvas            = require("lumina.ui.canvas")
local Folders           = require("lumina.data.folders")
local LuminaPerf        = require("lumina.data.perf")
local LuminaPrefs       = require("lumina.data.prefs")
local Pins              = require("lumina.data.pins")
local GroupProgress     = require("lumina.ui.group_progress")
local LuminaWidgets     = require("lumina.ui.widgets")
local OptionSheet       = require("lumina.ui.option_sheet")

local Screen = Device.screen
local floor, max, min = math.floor, math.max, math.min
local function U(n) return Screen:scaleBySize(n) end
local BLACK, WHITE, SOFT = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE, Blitbuffer.Color8(0x55)

local ROW, ROW_LEAST = 56, 46        -- dp, a line of the index
local COUNTED = 80                   -- with more books than these in the library, how many were read is not looked up

local FolderIndex = {}

function FolderIndex.on() return LuminaPrefs.choice("library_folders") == "index" end

function FolderIndex.bands(full)
    local L = {}
    for k, v in pairs(full) do L[k] = v end
    L.index_w = min(floor(full.content_w * 0.36), U(250))
    L.index_gap = U(30)              -- with the line between the two sides in the middle
    L.index_y, L.index_h = full.y_list, full.list_h
    L.title_h = Canvas.lineHeight(LuminaWidgets.titleFace(16), true) + U(12)
    L.list_x = full.margin + L.index_w + L.index_gap
    L.list_w = full.content_w - L.index_w - L.index_gap
    L.y_list = full.y_list + L.title_h
    L.list_h = full.list_h - L.title_h
    return L
end

function FolderIndex.read(books, root, dirs)
    local start = LuminaPerf.start()
    local files, volume = {}, {}
    for i, b in ipairs(books) do files[i], volume[b.file] = b.file, b.series_index end
    local folders, loose = Folders.split(root == "/" and "" or root, files, function(file) return volume[file] end)
    local known, all = {}, {}
    for _i, f in ipairs(folders) do known[f.path] = true end
    for _i, d in ipairs(dirs) do
        if not known[d.path] then folders[#folders + 1] = { name = d.name, path = d.path, open = d.path, files = {} } end
    end
    table.sort(folders, function(a, b)
        local x, y = Alphabet.key(a.name), Alphabet.key(b.name)
        if x ~= y then return x < y end
        return a.name < b.name
    end)
    folders = Pins.first(folders, "files", function(f) return f.path end)
    table.sort(loose, function(a, b) return Alphabet.key(a:match("[^/]+$")) < Alphabet.key(b:match("[^/]+$")) end)
    for _i, f in ipairs(folders) do for _j, file in ipairs(f.files) do all[#all + 1] = file end end
    for _i, file in ipairs(loose) do all[#all + 1] = file end
    LuminaPerf.log("folder index", start, "folders=%d books=%d", #folders, #all)
    return { folders = folders, loose = loose, all = all }
end

local function isIn(path, folder) return path == folder or path:sub(1, #folder + 1) == folder .. "/" end

function FolderIndex.scope(index, root, folder, loose)
    if folder == root then
        return loose and "loose" or "all", loose and index.loose or index.all
    end
    for _i, f in ipairs(index.folders) do
        if isIn(folder, f.path) then
            if folder == f.path or folder == f.open then return f, f.files end
            local files = {}
            for _j, file in ipairs(f.files) do
                if isIn(file:gsub("//+", "/"), folder) then files[#files + 1] = file end
            end
            return f, files
        end
    end
    return nil, {}
end

-- ── The index ──
local function pageOf(screen, lines, most)
    if not screen.index_page then                -- the page with the folder that is open
        screen.index_page = 1
        for i, line in ipairs(lines) do
            if line.on then screen.index_page = floor((i - 1) / most) + 1 end
        end
    end
    return screen.index_page
end

local function drawIndex(screen, page, w, h)
    local index, root = screen.index, screen:filesRoot()
    local on = FolderIndex.scope(index, root, screen:currentFolder(), screen.loose)
    local top = { { name = _("All books"), n = #index.all, on = on == "all", all = true } }
    if #index.loose > 0 then top[2] = { name = _("Loose books"), n = #index.loose, on = on == "loose", loose = true } end
    local lines = {}
    for i, f in ipairs(index.folders) do lines[i] = { name = f.name, inner = f.inner, n = #f.files, on = on == f, folder = f } end

    local face, small = LuminaWidgets.face(15), LuminaWidgets.face(12)
    local air = U(10)                             -- around the line under the first ones
    local least = max(U(ROW_LEAST), Canvas.lineHeight(face, true) + Canvas.lineHeight(small) + U(4))
    local row_h, shown, pages = min(max(least, U(ROW)), floor((h - air) / (#top + #lines))), lines, 1
    if row_h < least then                         -- they do not all fit: in pages, with their number at the foot
        local rows = max(#top + 2, floor((h - air) / least))
        row_h = floor((h - air) / rows)
        local most = rows - #top - 1
        pages = math.ceil(#lines / most)
        local at = max(1, min(pages, pageOf(screen, lines, most)))
        screen.index_page, shown = at, {}
        for i = (at - 1) * most + 1, min(#lines, at * most) do shown[#shown + 1] = lines[i] end
    end
    screen.index_pages, screen.index_hits = pages, {}

    local y = 0
    local function row(line)
        local bg, ink, soft = WHITE, BLACK, SOFT
        if line.on then
            bg, ink, soft = BLACK, WHITE, Blitbuffer.Color8(0xDD)
            page:box(0, y + U(2), w, row_h - U(4), 0, U(8))
        end
        local n = TextWidget:new{ text = tostring(line.n), face = LuminaWidgets.face(13), fgcolor = line.on and WHITE or SOFT, bgcolor = bg }
        local size = n:getSize()
        page:put(n, w - U(12) - size.w, y + (row_h - size.h) / 2)
        local room = w - U(12) - U(12) - size.w - U(10)
        if line.folder and Pins.has("files", line.folder.path) then
            local side = U(14)
            local pin = OptionSheet.iconWidget("pin", side, BLACK)
            page:put(line.on and LuminaWidgets.inverted(pin) or pin, w - U(12) - size.w - U(6) - side, y + (row_h - side) / 2)
            room = room - side - U(6)
        end
        local name = LuminaWidgets.fitText(line.name, { 15, 14, 13 }, room, { bold = true, fgcolor = ink, bgcolor = bg })
        local inner = line.inner and TextWidget:new{ text = line.inner, face = small, fgcolor = soft, bgcolor = bg, max_width = room }
        local nh, ih = name:getSize().h, inner and inner:getSize().h or 0
        local ty = y + (row_h - nh - ih) / 2
        page:put(name, U(12), ty)
        if inner then page:put(inner, U(12), ty + nh) end
        screen.index_hits[#screen.index_hits + 1] = { y = y, h = row_h, line = line }
        y = y + row_h
    end
    for _i, line in ipairs(top) do row(line) end
    page:box(0, y + floor(air / 2), w, max(1, U(1)), 0xBB)
    y = y + air
    for _i, line in ipairs(shown) do row(line) end
    if pages > 1 then
        y = h - row_h
        local label = TextWidget:new{ text = string.format(_("%d of %d"), screen.index_page, pages), face = LuminaWidgets.face(14) }
        local size, icon = label:getSize(), U(22)
        page:put(label, (w - size.w) / 2, y + (row_h - size.h) / 2)
        for _i, a in ipairs({ { "chevron-left", (w - size.w) / 2 - icon - U(4), screen.index_page > 1 },
            { "chevron-right", (w + size.w) / 2 + U(4), screen.index_page < pages } }) do
            local arrow = OptionSheet.iconWidget(a[1], icon, BLACK)
            page:put(a[3] and arrow or LuminaWidgets.faded(arrow), a[2], y + (row_h - icon) / 2)
        end
        screen.index_hits[#screen.index_hits + 1] = { y = y, h = row_h, pager = true }
    end
end

-- ── What is over the books: the name of the folder and how many of them were read ──
local function drawTitle(screen, page, x, w, h)
    local root, dir = screen:filesRoot(), screen:currentFolder()
    local on, files = FolderIndex.scope(screen.index, root, dir, screen.loose)
    local name = on == "all" and _("All books") or on == "loose" and _("Loose books") or dir:match("[^/]+$") or dir
    screen.index_up = type(on) == "table" and dir ~= on.open and dir ~= on.path or on == nil     -- a folder inside the one of the index
    local plain = on == "loose" or on == "all" and #files > COUNTED
    local count = #files == 0 and on ~= "loose" and GroupProgress.things(dir)
        or GroupProgress.words(not plain and GroupProgress.of(files) or nil, #files)
    local n = TextWidget:new{ text = count, face = LuminaWidgets.face(12), fgcolor = SOFT }
    local size, icon = n:getSize(), 0
    local mid = (h - U(8)) / 2
    page:put(n, x + w - size.w, mid - size.h / 2)
    if screen.index_up then
        icon = U(18)
        page:put(OptionSheet.iconWidget("chevron-left", icon, BLACK), x, mid - icon / 2)
        icon = icon + U(4)
    end
    local title = TextWidget:new{ text = name, face = LuminaWidgets.titleFace(16), bold = true, max_width = w - size.w - U(14) - icon }
    page:put(title, x + icon, mid - title:getSize().h / 2)
end

function FolderIndex.build(screen, body)
    local L = screen.L
    local page = Canvas.of(L.content_w, L.index_h)
    local x = L.index_w + L.index_gap
    drawIndex(screen, page, L.index_w, L.index_h)
    page:box(L.index_w + floor(L.index_gap / 2), 0, max(1, U(1)), L.index_h - U(6), 0xBB)
    drawTitle(screen, page, x, L.list_w, L.title_h)
    page:put(body, x, L.title_h)
    return page
end

-- ── Taps ──
local function hitAt(screen, pos)
    local L = screen.L
    if pos.x >= L.list_x - floor(L.index_gap / 2) then return nil end
    for _i, hit in ipairs(screen.index_hits or {}) do
        local y = pos.y - L.index_y
        if y >= hit.y and y < hit.y + hit.h then return hit end
    end
    return false             -- the index, but nothing is there
end

local function turn(screen, by)
    local at = max(1, min(screen.index_pages or 1, (screen.index_page or 1) + by))
    if at == screen.index_page then return end
    screen.index_page = at
    screen:refreshList()
end

function FolderIndex.tap(screen, pos)
    local L, hit = screen.L, hitAt(screen, pos)
    if hit == nil then
        if pos.y >= L.y_list then return false end
        if screen.index_up then screen:folderUp() end
        return true
    end
    if not hit then return true end
    if hit.pager then
        turn(screen, pos.x < L.margin + L.index_w / 2 and -1 or 1)
    elseif not hit.line.on or screen.index_up then
        if hit.line.folder then screen:openFolder(hit.line.folder.path) else screen:openRoot(hit.line.loose) end
    end
    return true
end

function FolderIndex.hold(screen, pos)
    local L, hit = screen.L, hitAt(screen, pos)
    if hit == nil then return pos.y < L.y_list end
    if hit and hit.line and hit.line.folder and not screen:selecting() then
        screen:showFolderMenu(hit.line.folder.path,
            Geom:new{ x = L.margin, y = L.index_y + hit.y, w = L.index_w, h = hit.h }, pos.x, hit.line.folder.files)
    end
    return true
end

function FolderIndex.swipe(screen, ges)
    if hitAt(screen, ges.pos) == nil or (screen.index_pages or 1) <= 1 then return false end
    turn(screen, ges.direction == "north" and 1 or -1)
    return true
end

return FolderIndex
