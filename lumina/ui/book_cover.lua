-- lumina/ui/book_cover.lua — Lumina
-- The page of the cover of a book, from Edit: the cover it has now, what can be done (look for others on the internet, with
-- words of one's own, take a picture of the device, go back to the one of the book) and, under them, the covers that were
-- found, with where each one is from and its size. Tapping one asks, and then saves it as KOReader's own custom cover: the
-- file of the book is not touched. What is here are methods of the window of the book (book_details.lua): self is the window.
--
--   self:openCover(), self:closeCover(), self:buildCover()
--   self:searchCovers{ query }     Apple Books, Google Books and Open Library (data/cover_online.lua). It goes in steps, so
--                                  the screen keeps answering: a tap, or Back, stops it
--   self:stopCovers()              a tap while it searches: true when it was that

local ImageWidget   = require("ui/widget/imagewidget")
local UIManager     = require("ui/uimanager")
local lfs           = require("libs/libkoreader-lfs")
local logger        = require("logger")
local _             = require("lumina.i18n")
local BookKit       = require("lumina.ui.book_kit")
local EditorText    = require("lumina.ui.editor_text")
local ListPicker    = require("lumina.ui.list_picker")
local LuminaWidgets = require("lumina.ui.widgets")
local Metadata      = require("lumina.data.metadata")
local Rounded       = require("lumina.ui.rounded")
local Toast         = require("lumina.ui.toast")

local U, floor, max, min = BookKit.U, math.floor, math.max, math.min
local trim = EditorText.trim

local Cover = {}

-- Seconds, with decimals when the socket library has them.
local function clock()
    local ok, socket = pcall(require, "socket")
    if ok and socket and socket.gettime then return socket.gettime() end
    return os.time()
end

-- The pictures of the grid are freed when it is drawn again or left.
function Cover:freeCoverWidgets()
    for _i, w in ipairs(self.cover_widgets or {}) do
        pcall(function() w:free() end)
    end
    self.cover_widgets = nil
end

function Cover:openCover()
    self.cover_results = nil
    self.cover_page = 1
    self.view = "cover"
    self:refresh()
end

-- Stops the search that is running. It takes effect between two requests: one
-- that is already on its way has to end first (a few seconds at most).
function Cover:cancelCoverSearch()
    if not self.cover_busy or self.cover_cancel then return end
    self.cover_cancel = true
    Toast.show(_("Search cancelled."))
end

function Cover:closeCover()
    if self.cover_busy then return self:cancelCoverSearch() end      -- (Back while it searches: the search stops)
    self:freeCoverWidgets()
    self.cover_results = nil
    self.view = "edit"
    self:refresh()
end

-- The tap that started it, or its double, does not stop it.
function Cover:stopCovers()
    if self.cover_busy then
        if clock() - (self.cover_started or 0) >= 1 then self:cancelCoverSearch() end
        return true
    end
    return self.cover_settle == true
end

function Cover:stepCoverPage(by)
    if self.cover_busy or self.cover_settle then return end
    local page = max(1, min(self.cover_pages or 1, (self.cover_page or 1) + by))
    if page == self.cover_page then return end
    self.cover_page = page
    self:refresh()
end

-- Looks for covers of this book on the internet. The search runs in steps
-- (a coroutine the screen resumes every moment, see CoverOnline.search), so
-- the screen keeps answering between requests: a tap while it works is
-- ignored (Back cancels it) instead of piling up behind a blocked screen.
function Cover:searchCovers(opts)
    if self.cover_busy then return end
    opts = opts or {}
    local CoverOnline = require("lumina.data.cover_online")
    local title = self:metaValue("title")
    local isbn = CoverOnline.isbnFrom(self.meta.props.identifiers)
    isbn = self:metaValue("isbn") or isbn   -- the one corrected here wins
    local author = self:metaValue("authors")
    if author then author = author:match("([^\n]+)") end
    local language = self:metaValue("language")
    local book
    if opts.query and opts.query ~= "" then
        -- typed by hand: only these words count (no ISBN, no author), and the
        -- stores of several countries are asked, to find other languages
        book = { filepath = self.file, title = opts.query, language = language, wide = true }
    else
        if not title and not isbn then
            Toast.error(_("The book needs a title to look for its cover."))
            return
        end
        book = { filepath = self.file, title = title, author = author, isbn = isbn, language = language }
    end

    local function run()
        if self.closed or self.view ~= "cover" or self.cover_busy then return end
        self.cover_searched = true
        self.cover_busy = true
        self.cover_cancel = false
        self.cover_started = clock()
        local working
        local function progress(text)
            Toast.dismiss(working)
            working = Toast.working(text .. "\n" .. _("Tap to cancel"), { timeout = 120 })
        end
        local co = coroutine.create(function() return CoverOnline.search(book, progress) end)

        -- Taps made while it worked are still waiting to be delivered: for a
        -- moment after the end they are ignored.
        local function stop()
            Toast.dismiss(working)
            self.cover_busy = false
            self.cover_settle = true
            UIManager:scheduleIn(0.7, function() self.cover_settle = false end)
        end
        local function failedSources()
            local parts = {}
            for _i, r in ipairs(CoverOnline.report or {}) do
                parts[#parts + 1] = string.format("%s (%s)", r.source, tostring(r.reason))
            end
            return table.concat(parts, ", ")
        end
        local function finish(list, err)
            stop()
            if self.closed then return end
            if err then
                logger.warn("Lumina: the cover search failed:", tostring(err))
                Toast.error(_("The search failed. Check the connection and try again."))
                return
            end
            local failed = failedSources()
            if #list == 0 then
                local msg = _("No covers found. Check the title and the author of the book, and the connection.")
                if failed ~= "" then msg = msg .. "\n" .. string.format(_("Failed: %s"), failed) end
                Toast.show(msg, { timeout = 7 })
                return
            end
            self.cover_results = list
            self.cover_page = 1
            self:refresh()
            if failed ~= "" then
                Toast.show(string.format(_("Some sources failed: %s"), failed), { timeout = 6 })
            end
        end
        local function tick()
            if self.closed then
                Toast.dismiss(working)
                return
            end
            if self.cover_cancel then
                stop()
                pcall(CoverOnline.cleanup)
                return
            end
            local ok, res = coroutine.resume(co)
            if not ok then return finish(nil, res) end
            if coroutine.status(co) == "dead" then return finish(res) end
            UIManager:scheduleIn(0.05, tick)
        end
        tick()
    end

    local ok_nm, NetworkMgr = pcall(require, "ui/network/manager")
    -- (runWhenOnline drops `run`, and says nothing, when there is Wi-Fi but no internet)
    if ok_nm and NetworkMgr and NetworkMgr.runWhenConnected then
        NetworkMgr:runWhenConnected(run)
    else
        run()
    end
end

-- Looks for covers with words typed by hand: another title, the title in
-- another language, the author's name... The text starts as the book's title
-- and author (or the last words that were typed).
function Cover:askCoverQuery()
    if self.cover_busy then return end
    local title = self:metaValue("title")
    local author = self:metaValue("authors")
    if author then author = author:match("([^\n]+)") end
    local start = self.cover_query
    if not start or start == "" then
        start = title or ""
        if author and start ~= "" then start = start .. " " .. author end
    end
    self:openEditor{
        heading = _("Cover"),
        placeholder = _("Title, author, another language…"),
        value = start, max = 120, multiline = false,
        save_text = _("Search"), always = true,
        hint = function()
            return _("Apple Books looks in the stores of several countries.")
        end,
        save = function(text)
            text = trim(text or "")
            if text == "" then return false end
            self.cover_query = text
            -- when the editor has closed and the covers screen is back
            UIManager:nextTick(function()
                if not self.closed then self:searchCovers{ query = text } end
            end)
            return true
        end,
    }
end

-- A picture already on the device (JPG or PNG) as the cover: the folders are
-- browsed on the same full-screen list the Copy / Move destination uses. A
-- folder says how many pictures it holds and a picture shows itself instead of
-- the icon. Nothing here is read for the rows that are not on screen: the
-- folder counts and the pictures are asked row by row, and the pictures come
-- one moment after the list (see list_picker.lua), so opening a folder never
-- waits for them.
local SCAN_MAX = 1000   -- entries looked at to count the pictures of a folder
local NOT_FOLDERS = {   -- files that are not worth asking whether they are folders
    epub = true, pdf = true, mobi = true, azw = true, azw3 = true, kepub = true, cbz = true,
    cbr = true, fb2 = true, djvu = true, txt = true, zip = true, rar = true, json = true,
    xml = true, html = true, htm = true, db = true, lua = true, mp3 = true, mp4 = true,
    gif = true, webp = true, bmp = true, doc = true, docx = true, odt = true,
}

function Cover:pickLocalCover()
    if self.cover_busy then return end
    local CoverOnline = require("lumina.data.cover_online")
    local Thumbs = require("lumina.data.image_thumbs")
    local function isDir(path) return path ~= nil and lfs.attributes(path, "mode") == "directory" end
    local function parentOf(dir)
        local parent = dir:match("^(.*)/[^/]+/*$")
        if not parent or parent == "" then return "/" end
        return parent
    end
    local function isPicture(name)
        local l = name:lower()
        return l:match("%.jpe?g$") ~= nil or l:match("%.png$") ~= nil
    end
    -- where it opens: the last folder used, else the book's folder, else home
    local start = self.cover_pick_dir
    if not isDir(start) then start = self.file and self.file:match("^(.*)/[^/]+$") end
    if not isDir(start) then
        start = G_reader_settings and G_reader_settings:readSetting("home_dir")
    end
    if not isDir(start) then start = "/" end
    start = (start:gsub("(.)/+$", "%1"))

    -- The pictures a folder holds, counted by name alone (no file is opened or
    -- measured), looking at no more than SCAN_MAX entries.
    local function countPictures(dir)
        local ok, iter, st = pcall(lfs.dir, dir)
        if not ok then return false end
        local n, seen = 0, 0
        for name in iter, st do
            seen = seen + 1
            if name:sub(1, 1) ~= "." and isPicture(name) then n = n + 1 end
            if seen >= SCAN_MAX then return { n = n, cut = true } end
        end
        return { n = n, cut = false }
    end

    ListPicker.show{
        title = _("Choose an image"),
        action_label = _("Use image"),
        empty_text = _("No folders or images here."),
        row_scale = 1.3, tile = 72,
        state = { dir = start, counts = {} },
        subtitle = function(picker) return picker.state.dir end,
        rows = function(picker)
            local dir = picker.state.dir
            local rows, folders, pictures = {}, {}, {}
            local ok, iter, st = pcall(lfs.dir, dir)
            if ok then
                for name in iter, st do
                    if name:sub(1, 1) ~= "." and not name:match("%.sdr$") then
                        local path = (dir == "/" and "" or dir) .. "/" .. name
                        if isPicture(name) then
                            -- a picture by its name: no need to ask the disk
                            pictures[#pictures + 1] = { name = name, key = name:lower(), path = path }
                        else
                            local ext = name:match("%.(%w+)$")
                            if not (ext and NOT_FOLDERS[ext:lower()])
                                and lfs.attributes(path, "mode") == "directory" then
                                folders[#folders + 1] = { name = name, key = name:lower(), path = path }
                            end
                        end
                    end
                end
            end
            table.sort(folders, function(a, b) return a.key < b.key end)
            table.sort(pictures, function(a, b) return a.key < b.key end)
            if dir ~= "/" then
                rows[#rows + 1] = {
                    id = "__up", icon = "arrow-left", text = _("Parent folder"),
                    sub = parentOf(dir), dir = parentOf(dir),
                }
            end
            for _i, f in ipairs(folders) do
                rows[#rows + 1] = { id = f.path, icon = "folder", text = f.name, marker = "chevron", dir = f.path }
            end
            for _i, pic in ipairs(pictures) do
                rows[#rows + 1] = {
                    id = pic.path, icon = "image", text = pic.name, marker = "tick",
                    selected = (picker.state.picked == pic.path), picture = pic.path,
                }
            end
            return rows
        end,
        -- the small line of a row on screen: how many pictures a folder holds,
        -- the size of a picture
        row_sub = function(row, picker)
            if row.dir then
                local counts = picker.state.counts
                local c = counts[row.dir]
                if c == nil then
                    c = countPictures(row.dir)
                    counts[row.dir] = c
                end
                if not c then return "" end
                if c.n == 0 then return c.cut and "" or _("No images") end
                if c.cut then return string.format(_("%d+ images"), c.n) end
                return (c.n == 1) and _("1 image") or string.format(_("%d images"), c.n)
            end
            if row.picture then
                local info = Thumbs.info(row.picture)
                if not info then return "" end
                return string.format(_("%d × %d · %d KB"), info.width or 0, info.height or 0,
                    math.max(1, math.floor((info.size or 0) / 1024)))
            end
        end,
        row_thumb = function(row, size, load)
            if not row.picture then return nil end
            return Thumbs.widget(row.picture, size, load)
        end,
        on_close = function() Thumbs.clear() end,
        can_finish = function(picker) return picker.state.picked ~= nil end,
        on_tap = function(row, picker)
            if row.dir then
                picker.state.dir = row.dir
                picker.state.picked = nil
                picker:reload(true)
            else
                -- one picture at a time: tapping it again lets it go
                picker.state.picked = (picker.state.picked ~= row.picture) and row.picture or nil
                picker:reload()
            end
        end,
        on_finish = function(picker)
            local path = picker.state.picked
            if not path then return end
            self.cover_pick_dir = picker.state.dir
            local cand = CoverOnline.inspect(path)
            if not cand then
                Toast.error(_("That file is not a JPG or PNG picture."))
                return
            end
            self:confirmCover(cand)
        end,
    }
end

-- A cover of the grid was tapped: ask first.
function Cover:confirmCover(cand)
    local lines = {
        string.format(_("%s, %d × %d px."), cand.label or "", cand.width or 0, cand.height or 0),
        "",
        _("It is saved as the cover of this book only. The book file is not changed."),
    }
    if self.meta.cover_custom then
        lines[#lines + 1] = ""
        lines[#lines + 1] = _("It replaces the custom cover the book has now.")
    end
    require("lumina.ui.confirm_sheet").show{
        title = _("Use this cover?"),
        message = table.concat(lines, "\n"),
        confirm_text = _("Use cover"),
        on_confirm = function() self:applyCover(cand) end,
    }
end

-- Back to Edit once a cover was saved or removed.
function Cover:coverChanged(message)
    Metadata.invalidate(self.file)
    -- the same as "Refresh metadata" in the book's configuration: the cover
    -- browser's row and Lumina's pictures of the cover are dropped and read again
    pcall(function() require("lumina.data.covers").refreshBook(self.file) end)
    self.meta_changed = true
    self.changed = true
    self:loadMeta()
    self.cover_results = nil
    self:forgetFacts()
    self:freeCoverWidgets()
    self.view = "edit"
    Toast.show(message)
    self:refresh()
end

function Cover:applyCover(cand)
    local ok, err = require("lumina.data.cover_online").apply(self.file, cand.path)
    if not ok then
        logger.warn("Lumina: the cover could not be saved:", tostring(err))
        Toast.error(_("The cover could not be saved."))
        return
    end
    self:coverChanged(_("Cover changed."))
end

function Cover:askRevertCover()
    require("lumina.ui.confirm_sheet").show{
        title = _("Use the book's own cover?"),
        message = _("The custom cover is removed and the cover of the book itself comes back."),
        confirm_text = _("Use the book's cover"),
        on_confirm = function()
            if require("lumina.data.cover_online").revert(self.file) then
                self:coverChanged(_("The book's own cover is back."))
            else
                Toast.error(_("The cover could not be changed."))
            end
        end,
    }
end

-- ── The page ──

-- The covers that were found, from y down to `bottom`.
function Cover:drawFound(p, x, y, w, bottom)
    local results, gap, under = self.cover_results, U(12), U(40)
    -- as many to a line as leave the fewest pages, and among those the biggest covers (a little lower than a cover is, when
    -- one more line fits like that)
    local cols, rows, cw, ch, pages
    for n = 3, max(3, floor((w + gap) / (U(90) + gap))) do
        local cell = floor((w - (n - 1) * gap) / n)
        local full = floor(cell * BookKit.SPINE)
        for _i, room in ipairs({ bottom - y, bottom - y - U(46) }) do       -- (the second one with a pager under them)
            local lines = max(1, floor(room / (full * 0.85 + under)))
            local h = min(full, max(U(60), floor(room / lines) - under))
            local count = max(1, math.ceil(#results / (lines * n)))
            if count == 1 or room < bottom - y then
                if not pages or count < pages or count == pages and h > ch then
                    cols, rows, cw, ch, pages = n, lines, cell, h, count
                end
                break
            end
        end
    end
    local page = max(1, min(pages, self.cover_page or 1))
    self.cover_page, self.cover_pages = page, pages
    self.cover_widgets = {}
    for i = 1, rows * cols do
        local cand = results[(page - 1) * rows * cols + i]
        if not cand then break end
        local cx, cy = x + ((i - 1) % cols) * (cw + gap), y + floor((i - 1) / cols) * (ch + under)
        local iw, ih = cw, ch
        if (cand.width or 0) > 0 and (cand.height or 0) > 0 then
            local scale = min(cw / cand.width, ch / cand.height)
            iw, ih = max(1, floor(cand.width * scale)), max(1, floor(cand.height * scale))
        end
        local ok, picture = pcall(function()
            local image = ImageWidget:new{ file = cand.path, width = iw, height = ih, file_do_cache = false }
            image:getSize()      -- (it is read here: a file that is no picture stops at this line)
            return image
        end)
        if ok and picture then
            self.cover_widgets[#self.cover_widgets + 1] = picture
            p:middle(Rounded.wrap(picture, 0), cx, cy + ch - ih, cw, ih)
        else
            p:box(cx, cy, cw, ch, nil, U(6))
        end
        p:middle(BookKit.quiet(cand.label or "", 12, cw), cx, cy + ch + U(2), cw, U(17))
        p:middle(BookKit.quiet(string.format("%d × %d", cand.width or 0, cand.height or 0), 12, cw), cx, cy + ch + U(18), cw, U(17))
        p:spot("found:" .. i, cx - gap / 2, cy, cw + gap, ch + under, function() self:confirmCover(cand) end)
    end
    if pages > 1 then require("lumina.ui.book_page").pager(p, page, pages, function(step) self:stepCoverPage(step) end, bottom - U(44)) end
    p:zone("found", 0, y, p.W, p.H - y, page .. "|" .. tostring(results))
end

function Cover:buildCover()
    if not self.meta then self:loadMeta() end
    self:freeCoverWidgets()
    local p = BookKit.page()
    local y = p:bar(_("Cover"), function() self:dismiss() end, function() self:closeCover() end)
    local own = self.meta.cover_custom
    local w = p.wide and floor(p.w * 0.5) or p.w      -- (held sideways, the covers that were found go beside the rest)
    local cw = min(U(140), floor(w * 0.3))
    local ch = floor(cw * BookKit.SPINE)
    p:put(Rounded.cover(self.file, cw, ch), p.x, y)
    p:spot("now", p.x, y, cw, ch, function() self:showCover() end)
    local x, rows = p.x + cw + U(18), {
        { "search", "globe", _("Search online"), function() self:searchCovers() end },
        { "words", "search", _("Search with other words"), function() self:askCoverQuery() end },
        { "device", "image", _("Pick one from this device"), function() self:pickLocalCover() end },
        { "revert", "undo", _("Back to the cover of the book"), own and function() self:askRevertCover() end },
    }
    local bw, rh = p.x + w - x, ch / #rows
    p:box(x, y, bw, ch)
    for i, row in ipairs(rows) do
        local ry = y + (i - 1) * rh
        if i > 1 then p:line(x + U(16), ry, bw - U(32)) end
        local icon = BookKit.icon(row[2], 19)
        p:lead(row[4] and icon or LuminaWidgets.faded(icon), x + U(16), ry, rh)
        p:lead(LuminaWidgets.fitText(row[3], { 16, 15, 14, 13, 12 }, bw - U(60), { fgcolor = not row[4] and BookKit.PALE or nil }), x + U(48), ry, rh)
        if row[4] then p:spot(row[1], x, ry, bw, rh, row[4]) end
    end
    p:zone("rows", 0, 0, p.x + w, y + ch, tostring(own))
    if self.cover_results then
        local gx, gy, gw = p.x, y + ch + U(16), p.w
        if p.wide then gx, gy = p.x + w + U(28), y end
        gw = p.right - gx
        p:put(BookKit.text(_("Found online"), 15, { bold = true }), gx, gy)
        p:ends(BookKit.quiet(_("tap to use"), 13), p.right, gy + U(1))
        self:drawFound(p, gx, gy + U(28), gw, p.H - U(16))
    else
        local note = BookKit.para(_("Only this book gets the new cover. Its file is not changed."), 15, w, nil, { face = LuminaWidgets.secondaryFace, color = BookKit.QUIET })
        p:put(note, p.x, y + ch + U(16))
        p:zone("found", 0, y + ch + U(10), p.W, p.H - y - ch - U(10), "")
    end
    return p:done(), p
end

return Cover
