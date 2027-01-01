-- main.lua — Lumina (internal module name: lumina)
-- Plugin entry point. Adds a "Lumina" entry to the file browser main menu
-- and a "Lumina" option to the "Start with" menu. When that option is
-- selected, Lumina opens right away, and again at every boot. Nothing else is
-- changed.

-- The plugin's facts live in _meta.lua (the file KOReader also reads). The
-- rest of Lumina asks for them as require("lumina.meta"); this points that
-- name at _meta.lua, so there is no second meta file.
do
    local dir = (debug.getinfo(1, "S").source or ""):match("^@(.*)/main%.lua$")
    if dir and not package.loaded["lumina.meta"] then
        package.preload["lumina.meta"] = function() return dofile(dir .. "/_meta.lua") end
    end
end

local WidgetContainer = require("ui/widget/container/widgetcontainer")
local UIManager       = require("ui/uimanager")
local _               = require("lumina.i18n")

local START_WITH_VALUE = "lumina_home"
local boot_handled = false  -- set once per KOReader session, on the file browser

local Lumina = WidgetContainer:extend{
    name = "lumina",
}

-- True when a Lumina screen (Home, My Books, ...) is already in the window stack.
local function luminaScreenShown()
    for _i, entry in ipairs(UIManager._window_stack or {}) do
        local w = entry.widget
        if w and w.lumina_tab then return true end
    end
    return false
end

-- Adds the "Lumina" radio item to the "Start with" submenu. Patched once
-- per session. The native items are left untouched; each radio item reads the
-- setting directly, so the checkmarks stay in sync.
local function patchStartWithMenu()
    local ok, FileManagerMenu = pcall(require, "apps/filemanager/filemanagermenu")
    if not ok or not FileManagerMenu then return end
    if FileManagerMenu._lumina_startwith_patched then return end

    local orig_fn = FileManagerMenu.getStartWithMenuTable
    if not orig_fn then return end
    FileManagerMenu._lumina_startwith_patched = true

    FileManagerMenu.getStartWithMenuTable = function(fmm_self)
        local result = orig_fn(fmm_self)
        local sub = result.sub_item_table
        if type(sub) ~= "table" then return result end

        local item_text = _("Lumina")
        for _i, item in ipairs(sub) do
            if item.text == item_text then return result end
        end

        table.insert(sub, math.max(1, #sub), {
            text = item_text,
            checked_func = function()
                return G_reader_settings:readSetting("start_with") == START_WITH_VALUE
            end,
            callback = function(touchmenu_instance)
                G_reader_settings:saveSetting("start_with", START_WITH_VALUE)
                G_reader_settings:flush()
                -- Takes effect now, without restarting KOReader (as Bookshelf does):
                -- the menu closes first (a radio item does not close it by itself,
                -- and a screen shown above it would leave it orphaned in the stack),
                -- then Lumina opens over the file browser. Books opened from it
                -- then return to it, as after a restart.
                if touchmenu_instance and touchmenu_instance.closeMenu then
                    pcall(function() touchmenu_instance:closeMenu() end)
                end
                if not luminaScreenShown() then
                    local plugin = fmm_self and fmm_self.ui and fmm_self.ui.lumina
                    if plugin and plugin.showHome then
                        pcall(function() plugin:showHome() end)
                    end
                end
            end,
            radio = true,
        })

        local orig_text_func = result.text_func
        result.text_func = function()
            if G_reader_settings:readSetting("start_with") == START_WITH_VALUE then
                return _("Start with") .. ": " .. item_text
            end
            return orig_text_func and orig_text_func() or _("Start with")
        end
        return result
    end
end

-- Lumina's windows are all named "lumina_*".
local function isLuminaWindow(w)
    return w.lumina_tab or (type(w.name) == "string" and w.name:sub(1, 7) == "lumina_")
end

-- Closes every Lumina window in KOReader's window stack: the screens (Home, My
-- Books, ...) and whatever sits on them (book details, menus, a toast). Also
-- forgets the book parked under them.
local function closeAllLuminaWindows()
    local found = {}
    for _i, entry in ipairs(UIManager._window_stack or {}) do
        local w = entry.widget
        if w and isLuminaWindow(w) then found[#found + 1] = w end
    end
    for i = #found, 1, -1 do
        local w = found[i]
        pcall(function() UIManager:close(w) end)
    end
    local Park = package.loaded["lumina.ui.park"]
    if Park then pcall(Park.noteRealClose) end
    local Session = package.loaded["lumina.ui.session"]
    if Session then pcall(Session.take) end
end

-- KOReader quits when its window stack is empty. Its Exit closes the file
-- browser (or the book) and nothing else, so the Lumina screens left on top
-- kept KOReader alive until "Exit Lumina" closed them. Exit and Restart (the
-- file browser menu and the reader menu) now close Lumina first. Patched once
-- per session; a menu without exitOrRestart is left as it is.
local function patchExitMenus()
    for _i, module_name in ipairs({ "apps/filemanager/filemanagermenu", "apps/reader/modules/readermenu" }) do
        local ok, Menu = pcall(require, module_name)
        if ok and type(Menu) == "table" and type(Menu.exitOrRestart) == "function"
                and not Menu._lumina_exit_patched then
            Menu._lumina_exit_patched = true
            local orig = Menu.exitOrRestart
            Menu.exitOrRestart = function(menu_self, ...)
                pcall(closeAllLuminaWindows)
                return orig(menu_self, ...)
            end
        end
    end
end

function Lumina:init()
    -- Settings of KiKome / Kobold, copied once (see lumina/data/migrate.lua).
    pcall(function()
        local Migrate = require("lumina.data.migrate")
        Migrate.settings()
        Migrate.home()
        Migrate.grid()
        Migrate.top()
        Migrate.look()
        Migrate.clock()
        Migrate.groups()
        Migrate.covers()
        if self.ui and self.ui.document then Migrate.book(self.ui.doc_settings) end
    end)
    patchStartWithMenu()
    patchExitMenus()
    -- Lumina's own screen while the device sleeps and its page at the end of a book.
    pcall(function() require("lumina.ui.koreader_hooks").install() end)
    self:_extendMenuOrder()
    -- Windows hidden under Lumina must not refresh the screen (see the module).
    pcall(function() require("lumina.ui.repaint_guard").install() end)

    if self.ui and self.ui.menu then
        self.ui.menu:registerToMainMenu(self)
    end

    -- In a book: the File browser tab of the reader menu parks the book under
    -- Lumina instead of closing it (see lumina/ui/park.lua). The menu may
    -- build its items a moment later, so the tab is wired again after the
    -- reader is shown.
    if self.ui and self.ui.document then
        self:_wireFastFileBrowserTab()
        UIManager:nextTick(function() self:_wireFastFileBrowserTab(true) end)
    end

    -- The Action center: a first tab in KOReader's menu, on Home and in a book
    -- (lumina/ui/menu_tab.lua). Off until it is turned on in Settings.
    pcall(function() require("lumina.ui.menu_tab").install(self.ui, self) end)

    -- The real close of a parked book builds a new file browser, which runs
    -- this init again: park.lua puts the screen back itself, so nothing else
    -- is done here.
    if self.ui and not self.ui.document then
        local Park = package.loaded["lumina.ui.park"]
        if Park and Park.isFinishing() then
            boot_handled = true
            return
        end
    end

    -- Back from a book that was opened from Lumina: closing the book builds a
    -- new file browser, which runs this init again. Reopen the Lumina screen
    -- the book was opened from, on top of it.
    if self.ui and not self.ui.document then
        local back = require("lumina.ui.session").take()
        if back then
            boot_handled = true
            -- The screen parked under the book is lifted above this new file
            -- browser as it is shown, so it appears with no rebuild; its data
            -- (progress, last book) is refreshed just after. Without one, the
            -- tab is built fresh. Both use a full refresh, which clears what
            -- the book page left on the screen.
            local Session = require("lumina.ui.session")
            self:showWithFileManager(function()
                local parked = back.screen
                -- the book is closed: covers get their normal memory budget back
                require("lumina.data.memory").afterReader()
                require("lumina.ui.transition").close()
                require("lumina.ui.reader").opened()
                if parked and Session.raise(parked) then
                    -- KOReader runs waiting tasks before it repaints, so
                    -- the screen is painted first here; only then is its
                    -- data read again (that takes a moment).
                    UIManager:nextTick(function()
                        UIManager:forceRePaint()
                        if parked.onLuminaReturn then parked:onLuminaReturn() end
                    end)
                else
                    self:showTab(back.tab, back.state, "full")
                end
            end)
            return
        end
    end

    -- Boot-time open. Runs only in the file browser (no document open), and
    -- only for the first Lumina init of the session, so returning to the file
    -- browser some other way does not reopen Lumina.
    if self.ui and not self.ui.document and not boot_handled then
        boot_handled = true
        if G_reader_settings:readSetting("start_with") == START_WITH_VALUE then
            self:showWithFileManager(function()
                if not self:showHome() then
                    -- Turn the boot open off so a broken screen can't reopen
                    -- on every start. The user can select Lumina again.
                    G_reader_settings:saveSetting("start_with", "filemanager")
                end
            end)
        end
    end
end

-- Runs `open` (which shows a Lumina screen) right when KOReader puts this
-- file browser on screen, in the same step, so the browser is never painted
-- before Lumina covers it (it used to flash for a moment when a book
-- closed). UIManager:show is wrapped once for that; the wrapper steps aside
-- after use. If the browser is shown some other way, `open` still runs on
-- the next tick.
function Lumina:showWithFileManager(open)
    local fm = self.ui
    local done = false
    local function run()
        if done then return end
        done = true
        open()
    end
    local orig_show = UIManager.show
    local wrapper
    wrapper = function(um, widget, ...)
        local result = orig_show(um, widget, ...)
        if widget == fm and not done then
            -- Unwrap only if nothing wrapped show after us.
            if UIManager.show == wrapper then UIManager.show = orig_show end
            run()
        end
        return result
    end
    UIManager.show = wrapper
    UIManager:scheduleIn(0, function()
        if UIManager.show == wrapper then UIManager.show = orig_show end
        run()
    end)
end

-- "Exit KOReader?" of KOReader's Back key (or gesture) in a book only closes the book: KOReader then
-- quits by itself, having no window left. The Lumina screen that waits under the book would keep it
-- running, so it is closed too. Every other way of closing a book has a file browser or a book again
-- by now, or some window of KOReader on the screen.
local function quitWithTheBook()
    if not require("lumina.ui.session").returning() then return end
    for _i, name in ipairs({ "apps/reader/readerui", "apps/filemanager/filemanager" }) do
        local module = package.loaded[name]
        if module and module.instance then return end
    end
    for _i, entry in ipairs(UIManager._window_stack or {}) do
        local w = entry.widget
        if w and not (w.toast or isLuminaWindow(w)) then return end
    end
    closeAllLuminaWindows()
end

-- In the reader: the book is closing. When it was opened from Lumina (so
-- Lumina comes back), show the "Closing" strip while KOReader closes it.
function Lumina:onCloseDocument()
    -- The page of the end of the book is about this book: it goes with it.
    local End = package.loaded["lumina.ui.end_of_book"]
    if End then End.close() end
    local Session = require("lumina.ui.session")
    -- A parked book that is really closing (see park.lua) shows no strip: the
    -- screen is already on show, or another book is opening.
    local Park = package.loaded["lumina.ui.park"]
    if Park then
        Park.noteRealClose()
        if Park.isFinishing() or Park.isSwitching() then return end
    end
    -- KOReader closes the book only to open it again (reloadDocument: the
    -- seamless reload after a rotation re-render; switchDocument; the events
    -- that show or set up a reader): it marks the ReaderUI as tearing_down
    -- before closing. The book is not closing for good, so no strip. A real
    -- close to the library never sets it. (After the Park block so
    -- Park.noteRealClose() above still runs.)
    if self.ui and self.ui.tearing_down then return end
    if Session.returning() then UIManager:scheduleIn(0.5, quitWithTheBook) end
    local Transition = require("lumina.ui.transition")
    if Transition.region() then return end       -- (another book is opening: the strip says so)
    if Session.returning() then
        Transition.closing(self.ui and self.ui.document and self.ui.document.file)
    end
end

-- The reader is saving the book (on closing it, on suspend, when Lumina parks
-- it): keep how much is left in the current chapter in its sidecar, for Home's
-- "minutes left in chapter" (see lumina/data/chapter_left.lua). The event goes on.
function Lumina:onSaveSettings()
    local ui = self.ui
    if not (ui and ui.document and ui.doc_settings) then return end
    -- stable pages turned on or off in KOReader's menu: the book's choice follows, before it is saved
    pcall(function() require("lumina.data.stable_pages").syncNative(ui) end)
    pcall(function() require("lumina.data.review").moved(ui) end)
    local ok, err = pcall(function()
        local snap = require("lumina.data.chapter_left").snapshot(ui)
        ui.doc_settings:saveSetting("lumina_chapter_left", snap)
        if not snap then require("logger").dbg("Lumina: no chapter data to keep for", ui.document.file) end
    end)
    if not ok then require("logger").warn("Lumina: chapter data failed:", tostring(err)) end
end

-- KOReader's switch "Use reference page numbers" changed (its own menu, or Lumina's apply(), which
-- sync ignores): a moment later, once whatever changed it has finished, the book's choice follows.
function Lumina:onUsePageLabelsUpdated()
    local ui = self.ui
    UIManager:nextTick(function()
        pcall(function() require("lumina.data.stable_pages").syncNative(ui) end)
    end)
end

-- KOReader's "Exit" event (the Exit KOReader action of gestures and profiles):
-- Lumina closes its windows so KOReader can quit. The event goes on to KOReader.
function Lumina:onExit()
    pcall(closeAllLuminaWindows)
end

-- KOReader's own "File browser" action (a gesture or the quick menu send
-- the Home event): in a book opened from Lumina the book is parked under
-- Lumina instead of being closed. Anything else falls through to KOReader.
function Lumina:onHome()
    if not (self.ui and self.ui.document) then return end
    local ok, Park = pcall(require, "lumina.ui.park")
    if not ok then return end
    if Park.isParked() then return true end  -- already parked: nothing to close
    if Park.park(self.ui) then return true end
end

-- Replaces the callback of the reader menu's "File browser" tab with one
-- that parks the book when it can, and runs KOReader's own otherwise.
function Lumina:_wireFastFileBrowserTab(force)
    local menu = self.ui and self.ui.menu
    if not (self.ui and self.ui.document and menu) then return end
    if menu._lumina_fm_wrapper and not force then return end
    local items = menu.menu_items
    local item = items and items.filemanager
    if not (item and item.callback) then return end
    if item.callback == menu._lumina_fm_wrapper then return end
    local plugin = self
    local prev = item.callback
    local wrapper = function(...)
        local ok, Park = pcall(require, "lumina.ui.park")
        if ok and Park.canPark(plugin.ui) then
            if menu.onTapCloseMenu then menu:onTapCloseMenu() end
            if Park.park(plugin.ui) then return end
        end
        return prev(...)
    end
    item.callback = wrapper
    menu._lumina_fm_wrapper = wrapper
end

-- The reader menu has built its items by now (or is about to be shown).
function Lumina:onReaderReady()
    self:_wireFastFileBrowserTab(true)
    -- The book is open: a "Closing" strip left from before (it gets the taps
    -- until it is closed) goes away now, not 15 s later.
    do
        local Transition = package.loaded["lumina.ui.transition"]
        if Transition then pcall(Transition.close) end
    end
    -- A book that was on hold is being read again. On the next tick: the reader is not registered
    -- as open yet.
    do
        local file = self.ui and self.ui.document and self.ui.document.file
        UIManager:nextTick(function()
            pcall(function() require("lumina.data.review").resume(file) end)
        end)
    end
    -- A book whose page count was put in Metadata > More details gets KOReader's
    -- stable page numbers made to match it (see lumina/data/stable_pages.lua).
    -- Unless the book was set to KOReader's numbering (Edit > Book settings >
    -- Stable pages): apply() does nothing then. A moment later, when the book
    -- has finished laying itself out; a failure is only logged.
    do
        local ui = self.ui
        UIManager:scheduleIn(0.8, function()
            if not (ui and ui.document) then return end
            local ok, status, size, _chars, changed = pcall(function()
                return require("lumina.data.stable_pages").apply(ui)
            end)
            if not ok then
                require("logger").warn("Lumina: stable pages failed:", tostring(status))
            elseif changed then
                require("lumina.data.stable_pages").announce(ui, status, size)
            end
        end)
    end
    -- A moment after the book is open (its loading is done): garbage from the
    -- loading is collected and, with memory still short, the Lumina screen
    -- parked under the book is let go (see lumina/data/memory.lua).
    do
        local ui = self.ui
        UIManager:scheduleIn(2.5, function()
            local RU = package.loaded["apps/reader/readerui"]
            if not (ui and ui.document and RU and RU.instance == ui) then return end
            pcall(function() require("lumina.data.memory").trimParked() end)
        end)
    end
    -- "Show in book" from the annotations list of Book Details: the book is
    -- open now, so it can jump to the annotation it was opened for.
    local Reader = package.loaded["lumina.ui.reader"]
    if Reader and Reader.runPendingGoto then Reader.runPendingGoto(self.ui) end
end

function Lumina:onShowReaderMenu()
    UIManager:nextTick(function() self:_wireFastFileBrowserTab(true) end)
end

-- Lumina's entry in KOReader's menu. The two entries are the same everywhere.
--   File browser: Lumina's own tab in the top menu bar, like Bookshelf's: its icon
--   sits next to the others and the two entries are the rows inside it. The tab is
--   placed by _extendMenuOrder (below), right after the file browser's Settings
--   tab, so it is not buried in the Tools tab.
--   In a book: one row, "Lumina", at the top of the Tools tab, that opens a submenu
--   with the two entries (not inside More tools). It has a `sorting_hint`: an entry
--   without one is placed nowhere, and KOReader drops it, marked "NEW:", into the
--   first tab of the menu. The reader menu has no order of ours for the tab.
function Lumina:addToMainMenu(menu_items)
    -- Unicode icons (a glyph from the icon font, as Bookshelf draws its own
    -- status icons), not SVG files: the row text is drawn with the font, so
    -- no image loading is involved.
    local open_item = {
        text = "\xee\xb3\x99  " .. _("Open Lumina Home"),
        -- the divider: a line under this row, between the two entries
        separator = true,
        callback = function()
            self:showHome()
        end,
    }
    local config_item = {
        text = "⚙ " .. _("Configurations"),
        callback = function()
            require("lumina.ui.settings").show()
        end,
    }

    if self.ui and self.ui.document then
        menu_items.lumina = {
            text = _("Lumina"),
            sorting_hint = "tools",
            sub_item_table = { open_item, config_item },
        }
        return
    end

    menu_items.lumina_tab = { icon = "book.opened", text = _("Lumina") }
    menu_items.lumina_open = open_item
    menu_items.lumina_configurations = config_item
end

-- Puts the Lumina tab into the file browser's top menu bar, in the order
-- KOReader uses for its tabs. Idempotent: the tab is added once per session.
function Lumina:_extendMenuOrder()
    local ok, order = pcall(require, "ui/elements/filemanager_menu_order")
    if not ok or type(order) ~= "table"
       or type(order["KOMenu:menu_buttons"]) ~= "table" then
        return
    end
    for _i, id in ipairs(order["KOMenu:menu_buttons"]) do
        if id == "lumina_tab" then return end
    end
    -- Position 2: filemanager_settings stays at [1], as in Bookshelf.
    table.insert(order["KOMenu:menu_buttons"], 2, "lumina_tab")
    order.lumina_tab = { "lumina_open", "lumina_configurations" }
end

-- Opens Lumina. Errors are caught and shown as a message so a broken
-- screen can't crash KOReader (the menu path and the boot path both use this).
function Lumina:showHome()
    return self:showTab("home")
end

-- Opens the Lumina screen for `tab` ("home", "books" or "more"), with an
-- optional saved state to restore and e-ink refresh type (see router.lua).
-- Errors are shown, not raised.
function Lumina:showTab(tab, state, refresh)
    -- Opened over a book: close the book first, the way KOReader's Home
    -- does. The file browser that replaces it opens Lumina (see init), and
    -- Lumina then has the file browser's menus to work with.
    local ReaderUI = package.loaded["apps/reader/readerui"]
    if ReaderUI and ReaderUI.instance and ReaderUI.instance.onHome then
        -- The screen of this tab is waiting under the book: park the book.
        local screen = require("lumina.ui.session").parkedScreen()
        if screen and screen.lumina_tab == tab then
            local ok_park, Park = pcall(require, "lumina.ui.park")
            if ok_park and Park.park(ReaderUI.instance) then return true end
        end
        require("lumina.ui.session").rememberTab(tab, state)
        local closed = pcall(function() ReaderUI.instance:onHome() end)
        if closed then return true end
        require("lumina.ui.session").take()
    end
    local ok, err = pcall(function()
        require("lumina.ui.router").show(tab, nil, state, refresh)
    end)
    if not ok then
        require("lumina.ui.toast").error(_("Lumina failed to open.") .. "\n" .. tostring(err), { timeout = 6 })
    else
        self:_warmUp()
    end
    return ok
end

-- Once per session, after the first Lumina screen is up: loads the other
-- screens' code a little at a time while nobody is touching anything, so the
-- first visit to My Books, Book Details, the menus or Settings does not have
-- to read and compile it then. One module per step, stopping at once when
-- the device is being used.
local warmed = false
local WARM_MODULES = {
    "lumina.ui.option_sheet", "lumina.ui.more_menu", "lumina.ui.book_menu", "lumina.ui.book_details",
    "lumina.ui.mybooks", "lumina.ui.view_sheet", "lumina.ui.settings",
}
function Lumina:_warmUp()
    if warmed then return end
    warmed = true
    local i = 0
    local function step()
        -- Memory is short: the other screens load when they are first opened,
        -- as they would without warming up (see lumina/data/memory.lua).
        local ok_mem, Memory = pcall(require, "lumina.data.memory")
        if ok_mem and not Memory.canPrewarm() then return end
        i = i + 1
        local name = WARM_MODULES[i]
        if not name then return end
        -- Busy (a book is opening, a touch just happened): try this one later.
        local Park = package.loaded["lumina.ui.park"]
        local busy = Park and (Park.isFinishing() or Park.isSwitching())
        if busy then i = i - 1 else pcall(require, name) end
        UIManager:scheduleIn(busy and 2 or 0.6, step)
    end
    UIManager:scheduleIn(2.5, step)
end

return Lumina
