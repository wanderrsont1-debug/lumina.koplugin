-- lumina/ui/book_details.lua — Lumina
-- The window of a book: its page (Details), Edit, More options, its annotations, its cover and what the internet says of it.
-- Full screen, one view at a time. This file is the window: what is on show, the taps, the keys, what is refreshed and what is
-- done to the book. The rest is in files of their own:
--
--   book_page     draws Details and the whole synopsis        book_edit     draws Edit and More options
--   book_kit      the pieces all the pages are made of        book_fields   the data that can be corrected, saving them
--   book_editor   writing one field, or the review            book_online   what the internet says
--   book_cover    the page of the cover                       book_notes    the annotations
--
--   BookDetails.show(file, screen, on_change, nil, start_view)
--       over `screen` (the Lumina screen it opens from). on_change runs after it closes, if something was changed.
--       start_view: "edit" or "annotations", to begin there; Back then goes to Details
--   BookDetails.pickCollections(file, on_change)      only the list of collections
--
-- A view is built by VIEWS[view].build(win), that gives the widget and the page with its spots (what a tap does) and its
-- zones. win:refresh() builds the view again and sends to the panel only the zones that are not the same, so a star is a
-- star on the panel, not the whole screen (see BookKit.changed).
--
-- What is kept while the window is open: facts (data/book_facts.lua; getFacts reads them, forgetFacts after a change), rv
-- (the stars, the heart, the status, the review), meta (what can be corrected).

local Device          = require("device")
local Geom            = require("ui/geometry")
local InputContainer  = require("ui/widget/container/inputcontainer")
local UIManager       = require("ui/uimanager")
local lfs             = require("libs/libkoreader-lfs")
local logger          = require("logger")
local _               = require("lumina.i18n")
local Alphabet        = require("lumina.data.alphabet")
local BookEdit        = require("lumina.ui.book_edit")
local BookFacts       = require("lumina.data.book_facts")
local BookKit         = require("lumina.ui.book_kit")
local BookPage        = require("lumina.ui.book_page")
local BookState       = require("lumina.ui.book_state")
local Clipboard       = require("lumina.data.clipboard")
local FDButtons       = require("lumina.data.file_dialog_buttons")
local FileActions     = require("lumina.ui.file_actions")
local Keyboard        = require("lumina.ui.keyboard")
local ListPicker      = require("lumina.ui.list_picker")
local LuminaTabs      = require("lumina.data.tabs")
local LuminaTaps      = require("lumina.ui.taps")
local LuminaWidgets   = require("lumina.ui.widgets")
local Metadata        = require("lumina.data.metadata")
local Refresh         = require("lumina.ui.refresh")
local Review          = require("lumina.data.review")
local Toast           = require("lumina.ui.toast")

local Screen = Device.screen

local LuminaBookDetails = InputContainer:extend{
    name = "lumina_book_details",
    covers_fullscreen = true,
    file = nil,
    screen = nil,    -- the Lumina screen it opened from
    on_change = nil, -- runs when the window closes, if something was changed
    view = "details",
}

for _i, part in ipairs({ "book_fields", "book_editor", "book_online", "book_cover", "book_notes" }) do
    for name, value in pairs(require("lumina.ui." .. part)) do
        if type(value) == "function" then LuminaBookDetails[name] = value end
    end
end

-- build: the widget and the page. back: what the Back key does. step(win, by): the page keys and a swipe sideways;
-- scroll(win, by): a swipe up or down on the zone called `scrolls`.
local VIEWS = {
    details = { build = BookPage.build, back = function(win) return win:dismiss() end },
    synopsis = {
        build = BookPage.synopsis, back = function(win) return win:closeSynopsis() end,
        step = function(win, by) win:stepSynopsis(by) end, scroll = function(win, by) win:stepSynopsis(by) end, scrolls = "text",
    },
    edit = { build = BookEdit.build, back = function(win) return win:closeEdit() end },
    options = { build = BookEdit.options, back = function(win) return win:closeOptions() end, step = function(win, by) win:stepOptions(by) end },
    editor = { build = function(win) return win:buildEditor() end, back = function(win) return win:closeEditor(false) end },
    online = { build = function(win) return win:buildOnline() end, back = function(win) return win:closeOnline() end, step = function(win, by) win:stepFound(by) end },
    cover = { build = function(win) return win:buildCover() end, back = function(win) return win:closeCover() end, step = function(win, by) win:stepCoverPage(by) end },
    annotations = {
        build = function(win) return win:buildAnnotations() end, back = function(win) return win:closeAnnotations() end,
        step = function(win, by) win:stepAnnotationPage(by) end,
    },
    annotation = {
        build = function(win) return win:buildAnnotation() end, back = function(win) return win:closeAnnotation() end,
        step = function(win, by) win:stepAnnotation(by) end, scroll = function(win, by) win:stepQuote(by) end, scrolls = "quote",
    },
}

-- ── What is known of the book ──

function LuminaBookDetails:getFacts()
    if not self.facts then
        self.facts = BookFacts.of(self.file)
        self.estimate = nil
        if self.rv.status == "unread" and not self.facts.stats then
            local ok, estimate = pcall(BookFacts.estimate, self.file)
            self.estimate = ok and estimate or nil
        end
    end
    return self.facts
end

function LuminaBookDetails:forgetFacts() self.facts = nil end

-- ── Drawing ──

function LuminaBookDetails:build()
    self:getFacts()
    local widget, page = VIEWS[self.view].build(self)
    self.page = page
    return widget
end

-- Draws the view again. With `rect` only that part of the screen is refreshed; without it, the zones that are not the same
-- when it is still the same view, and else the whole screen.
function LuminaBookDetails:refresh(rect)
    if self.closed then return end
    local before, view = self.page and self.page.zones, self.shown_view
    self[1] = self:build()
    self.shown_view = self.view
    if rect then return UIManager:setDirty(self, function() return "ui", rect end) end
    local changed = view == self.view and BookKit.changed(before, self.page.zones) or nil
    if not changed then return UIManager:setDirty(self, "ui") end
    for _i, r in ipairs(changed) do UIManager:setDirty(self, function() return "ui", r end) end
end

-- The cover browser has read some books, this one among them maybe (its file was written, or is to be read again): the cover
-- that was missing comes now. In Edit the whole page is refreshed only if the book says something else too.
function LuminaBookDetails:onLuminaCoversUpdated()
    if self.closed then return end
    self:forgetFacts()
    local said = self.view == "edit" and self:allValues()
    if self.meta then self:loadMeta() end      -- (while a field is written too: Edit is drawn from it after)
    local drawn = self.page and self.page.cover_drawn
    if not drawn or drawn.version == require("lumina.data.covers").version(self.file) then return end
    local same = self.view == "cover" or said and said == self:allValues()
    self:refresh(same and drawn.rect or nil)
end

-- ── Details ──

function LuminaBookDetails:showCover() require("lumina.ui.cover_splash").show(self.file) end

function LuminaBookDetails:toggleFavorite()
    local want = not self.rv.favorite
    if not Review.setFavorite(self.file, want) then
        Toast.error(_("The Favorites collection could not be changed."))
        return
    end
    self.rv.favorite, self.changed = want, true
    self:refresh()
end

-- Tapping the star that is already the rating clears it.
function LuminaBookDetails:setRating(n)
    local new = (self.rv.rating == n) and 0 or n
    if not Review.setRating(self.file, new > 0 and new or nil) then
        Toast.error(_("The rating could not be saved."))
        return
    end
    self.rv.rating, self.changed = new, true
    self:refresh()
end

function LuminaBookDetails:openStatus()
    local items = {}
    for i, id in ipairs({ "reading", "onhold", "finished" }) do
        items[i] = {
            text = BookPage.statusText(id), icon = BookState.ICONS[id], selected = self.rv.status == id,
            action = function() self:setStatus(id) end,
        }
    end
    if self.rv.status ~= "unread" then
        items[#items + 1] = { text = _("Reset the progress"), icon = "undo", action = function() self:runOption("reset") end }
    end
    require("lumina.ui.more_menu").show{ anchor = self.status_rect, items = items, only = true }
end

function LuminaBookDetails:setStatus(id)
    if self.rv.status == id then return end
    if not Review.setStatus(self.file, id) then
        Toast.error(_("The status could not be saved."))
        return
    end
    self.rv.status, self.changed = id, true
    self:refresh()
end

-- A day of the last week: its bar turns black and its reading is told; the same one again goes back to the week.
function LuminaBookDetails:tapDay(i)
    self.day = self.day ~= i and i or nil
    self:refresh()
end

function LuminaBookDetails:openSynopsis()
    self.view, self.syn_page = "synopsis", 1
    self:refresh()
end

function LuminaBookDetails:closeSynopsis()
    self.view = "details"
    self:refresh()
end

function LuminaBookDetails:stepSynopsis(by)
    local page = math.max(1, math.min(self.syn_pages or 1, (self.syn_page or 1) + by))
    if page == self.syn_page then return end
    self.syn_page = page
    self:refresh()
end

-- ── Edit ──

function LuminaBookDetails:openEdit()
    self:loadMeta()
    self.view = "edit"
    self:refresh()
end

function LuminaBookDetails:closeEdit()
    self.view = "details"
    self:refresh()
end

-- Once the page is gone, if Edit saved anything: Home and the Library show the
-- new status, Favorites or metadata. A change of metadata is announced to
-- everyone (KOReader and Lumina's own screens reload from it); the rest only
-- needs on_change.
function LuminaBookDetails:notifyChange()
    if not self.changed then return end
    self.changed = false
    local announce = self.meta_changed
    self.meta_changed = false
    local callback = self.on_change
    local file = self.file
    UIManager:nextTick(function()
        if announce then
            Metadata.announce(file)
        elseif callback then
            pcall(callback)
        end
    end)
end

-- ── More options ──

function LuminaBookDetails:openOptions()
    local StablePages = require("lumina.data.stable_pages")
    self.set_page = 1
    self.plugin_buttons = FDButtons.collect(self.file)
    self.sp_pages = StablePages.pagesOf(self.file)
    self.sp_effective, self.sp_own = StablePages.choice(self.file)
    self.view = "options"
    self:refresh()
end

function LuminaBookDetails:closeOptions()
    self.view, self.plugin_buttons = "edit", nil
    self:refresh()
end

-- The pages of the buttons of other plugins.
function LuminaBookDetails:stepOptions(by)
    local page = math.max(1, math.min(self.set_pages or 1, (self.set_page or 1) + by))
    if page == self.set_page then return end
    self.set_page = page
    self:refresh()
end

-- The work, and the questions, are in file_actions.lua.
function LuminaBookDetails:runOption(id)
    local function done()
        self.changed, self.meta_changed = true, true      -- (Home and the Library show it)
        self.rv = Review.get(self.file)
        self:forgetFacts()
        if self.meta then self:loadMeta() end
        self:refresh()
    end
    if id == "reset" then FileActions.resetDocument(self.file, done) else FileActions.refreshMetadata(self.file, done) end
end

-- The stable pages of this book (lumina/data/stable_pages.lua), the same three choices as Settings > Your reading > Stable
-- pages: none, KOReader's own numbers, or the pages written in the data of the book. The one that is black is the one the
-- book follows, from Settings or chosen for it alone; a tap on that last one takes the choice away.
-- What was picked is kept for the book, and applied now if the book is open.
function LuminaBookDetails:stableChoose(id)
    local StablePages = require("lumina.data.stable_pages")
    local file = self.file
    if id ~= "off" and id ~= "koreader" and id ~= "metadata" then return end
    -- (the one that was chosen for this book alone: it follows Settings again)
    local saved
    if id == self.sp_own then saved = StablePages.clearMode(file) else saved = StablePages.setMode(file, id) end
    if not saved then
        Toast.error(_("The setting could not be saved."))
        return
    end
    self.sp_effective, self.sp_own = StablePages.choice(file)
    self:forgetFacts()
    self:refresh()
    local ui = StablePages.liveUi(file)
    if not ui then
        Toast.show(_("Saved. The stable pages are set when the book opens."), { timeout = 4 })
        return
    end
    -- open (or parked): the pages are made now, not at the next opening
    local ok, status, size = pcall(function() return StablePages.apply(ui, { force = true }) end)
    if ok and status == "koreader_later" then
        local Park = require("lumina.ui.park")
        if Park.isParked() and Park.parkedFile() == file then
            -- KOReader's own numbering is only built when a book loads, and a parked
            -- book does not load again: it closes for real, so that the next opening is fresh
            local Transition = require("lumina.ui.transition")
            pcall(Transition.closing, file)
            UIManager:nextTick(function()
                Park.finish("stable pages")
                Transition.close()
                Toast.show(_("The book was closed. It opens with KOReader's numbering."), { timeout = 5 })
            end)
            return
        end
    end
    if ok then
        StablePages.announce(ui, status, size, true)
    else
        logger.warn("Lumina: stable pages failed:", tostring(status))
        Toast.error(_("The stable pages could not be set."))
    end
end

-- The page count of Metadata changed: a book that is open (parked under Lumina
-- too, where it would not load again) gets its stable pages at once.
function LuminaBookDetails:applyStablePages()
    local StablePages = require("lumina.data.stable_pages")
    local ui = StablePages.liveUi(self.file)
    if not ui then return end
    local status, size, _c, changed = StablePages.apply(ui)
    if changed then StablePages.announce(ui, status, size) end
end

-- A button another plugin added to KOReader's file dialog. With a book parked
-- there is no file browser (the plugins' buttons belong to it): it is made
-- first (the book closes) and the same button is looked up in the new one.
function LuminaBookDetails:runPluginButton(item)
    local callback = item.callback
    local ok_park, Park = pcall(require, "lumina.ui.park")
    if ok_park and Park and Park.isParked() then
        pcall(Park.fm)
        for _i, it in ipairs(FDButtons.collect(self.file)) do
            if it.key == item.key then
                callback = it.callback
                break
            end
        end
    end
    self.changed = true
    local ok, err = pcall(callback)
    if not ok then
        logger.warn("Lumina: plugin button failed:", tostring(err))
        Toast.error(_("That plugin action failed."))
    end
end

-- ── Collections and the file ──

-- Collections: a full-screen list of KOReader's collections (the same screen
-- as Add to collection, with collections where it has books). The ones that
-- already hold the book show ticked ("Already added") and can be unticked to
-- take it out; tick the others to put it in. Nothing changes until Save.
function LuminaBookDetails:openCollectionsPicker()
    local ok_rc, RC = pcall(require, "readcollection")
    if ok_rc and RC and not RC.coll and RC._read then pcall(RC._read, RC) end
    if not ok_rc or not RC or type(RC.coll) ~= "table" then
        Toast.error(_("KOReader's collections are not available."))
        return
    end
    -- To be read is listed here too, even if nobody made it yet
    pcall(function() require("lumina.data.chips").ensureTbrIfWanted() end)
    local file = self.file
    local default_name = RC.default_collection_name or "favorites"
    local function title(name)
        if name == default_name then return _("Favorites") end
        return name
    end
    local function size(name)
        local n = 0
        for _k in pairs(RC.coll[name] or {}) do n = n + 1 end
        return n
    end
    local names = {}
    for name in pairs(RC.coll) do names[#names + 1] = name end
    -- Favorites first, then A to Z.
    table.sort(names, function(a, b)
        if (a == default_name) ~= (b == default_name) then return a == default_name end
        return Alphabet.key(title(a)) < Alphabet.key(title(b))
    end)
    local function holds(name)
        return type(RC.coll[name]) == "table" and RC.coll[name][file] ~= nil
    end
    local held = {}   -- the collections that hold the book now
    local want = {}   -- what the ticks say: it starts as it is, a tap flips one
    for _i, name in ipairs(names) do
        held[name] = holds(name)
        want[name] = held[name]
    end
    -- what Save would do: the collections to put the book in and to take it out of
    local function changes()
        local add, remove = {}, {}
        for _i, name in ipairs(names) do
            if want[name] and not held[name] then
                add[#add + 1] = name
            elseif held[name] and not want[name] then
                remove[#remove + 1] = name
            end
        end
        return add, remove
    end
    local function count()
        local add, remove = changes()
        return #add + #remove
    end
    local book_title = BookFacts.props(file).title or (file:match("([^/]+)$") or file)
    ListPicker.show{
        title = _("Add to collections"),
        action_label = _("Save"),
        empty_text = _("You have no collections yet."),
        subtitle = book_title,
        rows = function()
            local rows = {}
            for _i, name in ipairs(names) do
                local n = size(name)
                local sub
                if held[name] and want[name] then
                    sub = _("Already added")
                elseif held[name] then
                    sub = _("Will be removed")
                else
                    sub = (n == 1) and _("1 book") or (n .. _(" books"))
                end
                rows[#rows + 1] = {
                    id = name, icon = "book-marked", text = title(name), sub = sub,
                    marker = "tick", selected = want[name] == true, locked = false,
                }
            end
            return rows
        end,
        count = count,
        can_finish = function() return count() > 0 end,
        on_tap = function(row, picker)
            want[row.id] = not want[row.id]
            picker:reload()
        end,
        on_finish = function()
            local add, remove = changes()
            local ok = pcall(function()
                local touched = {}
                if #add > 0 then
                    local picked = {}
                    for _i, name in ipairs(add) do
                        picked[name] = true
                        touched[name] = true
                    end
                    RC:addItemsMultiple({ [file] = true }, picked)
                end
                for _i, name in ipairs(remove) do
                    local coll = RC.coll[name]
                    if coll and coll[file] ~= nil then
                        if RC.removeItem then pcall(RC.removeItem, RC, file, name, true) end
                        if coll[file] ~= nil then coll[file] = nil end   -- whatever the version does
                    end
                    touched[name] = true
                end
                RC:write(touched)
            end)
            if not ok then
                Toast.error(_("The collections could not be saved."))
                return
            end
            self.changed = true
            -- Favorites may be one of them: the heart follows.
            self.rv = Review.get(file)
            if self.forgetFacts then self:forgetFacts() end
            self:refresh()
            local na, nr = #add, #remove
            if na > 0 and nr > 0 then
                Toast.show(_("Collections updated."))
            elseif na > 0 then
                Toast.show(na == 1 and _("Added to 1 collection.")
                    or string.format(_("Added to %d collections."), na))
            else
                Toast.show(nr == 1 and _("Removed from 1 collection.")
                    or string.format(_("Removed from %d collections."), nr))
            end
        end,
    }
end

-- The same picker without the window: what a book's menu (book_menu.lua) opens on its Collection
-- row. `on_change` runs after Save, so the list behind it reloads.
function LuminaBookDetails.pickCollections(file, on_change)
    local stub = { file = file, changed = false }
    function stub:refresh()
        if on_change then pcall(on_change) end
    end
    LuminaBookDetails.openCollectionsPicker(stub)
end

-- Copy and Move: a full-screen list of folders to choose the destination (the
-- New folder screen, with folders where it has books). Tap a folder to open it,
-- the first row goes up; the pill at the top puts the book in the folder that
-- is open. The move itself is the one of the selection mode (file_actions.lua).
function LuminaBookDetails:openFolderPicker(mode)
    local file = self.file
    local book_dir = file:match("^(.*)/[^/]+$") or "/"
    local home = G_reader_settings and G_reader_settings:readSetting("home_dir")
    if home and lfs.attributes(home, "mode") == "directory" then
        home = home:gsub("/+$", "")
    else
        home = nil
    end
    -- It starts in the home folder (where the Files tab starts), or in the
    -- book's own folder when the book is outside it.
    local start = book_dir
    if home and (book_dir == home or book_dir:sub(1, #home + 1) == home .. "/") then start = home end

    local function parentOf(dir)
        local parent = dir:match("^(.*)/[^/]+$")
        if not parent or parent == "" then return "/" end
        return parent
    end
    local function folders(dir)
        local out = {}
        local ok, iter, st = pcall(lfs.dir, dir)
        if not ok then return out end
        for name in iter, st do
            if name:sub(1, 1) ~= "." and not name:match("%.sdr$") then
                local path = (dir == "/" and "" or dir) .. "/" .. name
                if lfs.attributes(path, "mode") == "directory" then
                    out[#out + 1] = { name = name, path = path }
                end
            end
        end
        table.sort(out, function(a, b) return Alphabet.key(a.name) < Alphabet.key(b.name) end)
        return out
    end
    -- The folder as the Files tab shows it: from the home folder on.
    local function shown(dir)
        if home and dir:sub(1, #home) == home then
            dir = dir:sub(#home + 1)
        end
        return dir == "" and "/" or dir
    end

    local cut = (mode == "cut")
    ListPicker.show{
        title = cut and _("Move to") or _("Copy to"),
        action_label = cut and _("Move here") or _("Copy here"),
        empty_text = _("No folders here."),
        state = { dir = start },
        subtitle = function(picker) return shown(picker.state.dir) end,
        rows = function(picker)
            local dir = picker.state.dir
            local rows = {}
            if dir ~= "/" then
                rows[#rows + 1] = {
                    id = "__up", icon = "arrow-left", text = _("Parent folder"),
                    sub = shown(parentOf(dir)), dir = parentOf(dir),
                }
            end
            for _i, f in ipairs(folders(dir)) do
                rows[#rows + 1] = {
                    id = f.path, icon = "folder", text = f.name,
                    sub = f.path == book_dir and _("This book is here") or nil,
                    marker = "chevron", dir = f.path,
                }
            end
            return rows
        end,
        -- the book is already in the folder that is open: nothing to do
        can_finish = function(picker) return picker.state.dir ~= book_dir end,
        on_tap = function(row, picker)
            picker.state.dir = row.dir
            picker:reload(true)
        end,
        on_finish = function(picker)
            FileActions.transfer({ file }, picker.state.dir, mode, function(summary)
                if not summary or summary.done == 0 then return end
                self.changed = true
                -- A moved book has another path: this page is about the old one.
                if cut then self:dismiss() end
            end)
        end,
    }
end

-- Rename, Copy, Move ("cut"), Select, Delete: the book's file.
function LuminaBookDetails:runFileAction(id)
    local file = self.file
    if id == "rename" then
        FileActions.renameBook(file, function()
            self.changed = true
            self:dismiss()   -- the book has another name now
        end)
    elseif id == "copy" then
        self:openFolderPicker("copy")
    elseif id == "cut" then
        self:openFolderPicker("cut")
    elseif id == "delete" then
        FileActions.confirmDelete({ file }, function(summary)
            if not summary or summary.done == 0 then return end
            self.changed = true
            self:dismiss()
        end)
    elseif id == "select" then
        self:selectBook()
    end
end

-- Select: the Library's Files tab, in the folder of this book, in selection
-- mode with the book already ticked (its Selection menu is then at hand). From
-- Home the Library is opened first. When there is no Files tab (it can be
-- turned off in Settings), or the clipboard still holds a pending copy / move
-- (Files has no selection mode then), a full-screen Files of its own opens
-- instead (file_selector.lua): the same folders, books, ticks and Selection
-- menu, with the book already ticked. The page closes first either way: a
-- moved or deleted book would leave it about a file that is gone.
function LuminaBookDetails:selectBook()
    local file = self.file
    local screen, on_change = self.screen, self.on_change
    local in_library = LuminaTabs.isEnabled("files") and not Clipboard.hasBoard()
    self:dismiss()
    UIManager:nextTick(function()
        if not in_library then
            require("lumina.ui.file_selector").show{ file = file, on_change = on_change }
            return
        end
        local library = screen
        if not (library and library.selectBookInFiles and not library.closed) then
            -- Opened from Home (or from a screen that is not the Library).
            library = require("lumina.ui.router").show("books", screen)
        end
        if library and library.selectBookInFiles then library:selectBookInFiles(file) end
    end)
end

-- ── Opening the book ──

-- Opens the book, and with `annotation` (an annotation as KOReader saved it)
-- at that annotation: "Show in book" in the annotations list.
function LuminaBookDetails:openBook(annotation)
    if require("lumina.ui.transition").enabled() then
        -- Stays open under the "Opening" strip, and closes once the book is open.
        self.opening = true
        require("lumina.ui.reader").open(self.screen, self.file, {
            annotation = annotation,
            on_ready = function()
                self:leave()
                UIManager:close(self)
            end,
            on_fail = function() self.opening = false end,
        })
    else
        self:dismiss()
        require("lumina.ui.reader").open(self.screen, self.file, { annotation = annotation })
    end
end

-- ── The window ──

function LuminaBookDetails:onTap(ges)
    if self.opening then return end   -- the book is opening: taps wait
    require("lumina.data.publishers").touch()   -- a background scan waits while this is used
    if self.view == "editor" then return self:onEditorTap(ges.pos) end
    if self:stopOnline() or self:stopCovers() then return end
    local spots = self.page.spots
    for i = #spots, 1, -1 do
        if ges.pos:intersectWith(spots[i].rect) then
            -- whatever goes wrong in here is logged and shown, never left to stop KOReader
            local ok, err = xpcall(spots[i].action, debug.traceback)
            if not ok then
                logger.warn("Lumina: a tap on the window of a book failed:", spots[i].name, tostring(err))
                Toast.error(_("Something went wrong."))
            end
            return
        end
    end
end

-- Sideways turns the page, or goes to the annotation before or after; up and down, a text that is longer than its place.
function LuminaBookDetails:onSwipePage(ges)
    if self.opening then return false end
    local view, dir = VIEWS[self.view], ges.direction
    if view.step and (dir == "west" or dir == "east") then
        view.step(self, dir == "west" and 1 or -1)
        return true
    end
    local zone = view.scroll and self.page.zones[view.scrolls]
    if zone and (dir == "north" or dir == "south") and ges.pos and ges.pos:intersectWith(zone.rect) then
        view.scroll(self, dir == "north" and 1 or -1)
        return true
    end
    return false
end

function LuminaBookDetails:init()
    local W, H = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = W, h = H }
    if Device:hasKeys() then
        self.key_events = { Close = { { Device.input.group.Back } } }
        local group = Device.input.group
        if group and group.PgFwd and group.PgBack then
            self.key_events.LuminaPageNext = { { group.PgFwd } }
            self.key_events.LuminaPagePrev = { { group.PgBack } }
        end
    end
    self.rv = Review.get(self.file)
    if self.view == "edit" then self:loadMeta() end
    if self.view == "annotations" then self:loadAnnotations() end
    self[1] = self:build()
    self.shown_view = self.view
    LuminaTaps.add(self, "LuminaDetailsTap", 0, 0, W, H, function(ges) self:onTap(ges) end)
    -- Holding a key of the keyboard: the accents of a letter; on delete, the text goes.
    LuminaTaps.hold(self, "LuminaDetailsHold", 0, 0, W, H, function(ges)
        if self.view == "editor" then self:onEditorHold(ges.pos) end
    end)
    local full = { ratio_x = 0, ratio_y = 0, ratio_w = 1, ratio_h = 1 }
    -- (whatever a widget on the page takes, a long note, never gets here)
    self:registerTouchZones({
        { id = "LuminaDetailsSwipe", ges = "swipe", screen_zone = full, handler = function(ges) return self:onSwipePage(ges) end },
    })
    -- Sliding the finger over the keyboard's space bar (in the text editor)
    -- moves the caret. Registered after the swipe zone above, so its swipe
    -- zone answers first and eats the swipe that can close a quick slide.
    local function slide(ges)
        local st = self.editor
        if not (self.view == "editor" and self.kb and st and st.kb_open and st.kb_y) then return false end
        local handled, moved = self.kb:pan(ges, st.kb_y)
        if moved then
            self[1] = self:build()
            local rect = st.field_rect
            -- while the finger is down: the fast mode
            UIManager:setDirty(self, function() return Keyboard.REFRESH, rect end)
        end
        return handled
    end
    -- the finger lets go: the field is drawn properly again ("ui")
    local function slideEnd()
        local was = self.kb ~= nil and self.kb:panEnd()
        local st = self.editor
        if was and self.view == "editor" and st and st.kb_open and st.field_rect then
            local rect = st.field_rect
            UIManager:setDirty(self, function() return "ui", rect end)
        end
        return was
    end
    self:registerTouchZones({
        { id = "LuminaKbPan", ges = "pan", screen_zone = full, handler = slide },
        { id = "LuminaKbHoldPan", ges = "hold_pan", screen_zone = full, handler = slide },
        { id = "LuminaKbPanRelease", ges = "pan_release", screen_zone = full, handler = slideEnd },
        { id = "LuminaKbHoldRelease", ges = "hold_release", screen_zone = full, handler = slideEnd },
        { id = "LuminaKbSwipe", ges = "swipe", screen_zone = full, handler = function(ges) return self:onEditorSwipe(ges) end },
    })
    -- Hold the knob of the page bar of a long text (the box of the editor) and
    -- slide it up or down: the text follows, as the bar of the Library.
    -- Registered last, so it is asked before the zones above.
    LuminaWidgets.registerBarDrag(self, {
        rect = function() local b = self:textBar() return b and b.rect end,
        bar  = function() local b = self:textBar() return b and b.opts end,
        top  = function() local b = self:textBar() return b and b.top or 0 end,
        goTo = function(page) local b = self:textBar() if b then b.goTo(page) end end,
    })
end

local function turn(win, by)
    if win.opening then return false end
    if win.view == "editor" then return win:scrollEditorPage(by) end
    local view = VIEWS[win.view]
    if not view.step then return false end
    view.step(win, by)
    return true
end
function LuminaBookDetails:onLuminaPageNext() return turn(self, 1) end
function LuminaBookDetails:onLuminaPagePrev() return turn(self, -1) end

-- The screen was turned: the same view, in its new shape.
function LuminaBookDetails:onSetDimensions()
    self.dimen.w, self.dimen.h = Screen:getWidth(), Screen:getHeight()
    if self.kb then self.kb:free() end
    self.ann_heights, self.ann_starts, self.ann_page = nil, { 1 }, 1
    self[1] = self:build()
    UIManager:setDirty(self, "ui")
end
LuminaBookDetails.onScreenResize = LuminaBookDetails.onSetDimensions

-- What is done once, before the window goes: the covers that were downloaded are deleted, and what changed is told.
function LuminaBookDetails:leave()
    if self.kb then
        self.kb:free()
        self.kb = nil
    end
    self.closed = true
    self:freeCoverWidgets()
    if self.cover_searched then
        pcall(function() require("lumina.data.cover_online").cleanup() end)
    end
    self:notifyChange()
end

function LuminaBookDetails:dismiss()
    if self.closed then return true end
    self:leave()
    UIManager:close(self, "ui")
    return true
end

-- The Back key: one view back, and from Details out.
function LuminaBookDetails:onClose()
    if not self.opening then VIEWS[self.view].back(self) end
    return true
end

function LuminaBookDetails.show(file, screen, on_change, _unused, start_view)
    local win = LuminaBookDetails:new{
        file = file, screen = screen, on_change = on_change,
        view = (start_view == "edit" or start_view == "annotations") and start_view or "details",
    }
    UIManager:show(win, "ui")
    Refresh.settle(win, function() return win.dimen end)
    return win
end

return LuminaBookDetails
