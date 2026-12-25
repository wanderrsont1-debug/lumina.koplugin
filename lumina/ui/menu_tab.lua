-- lumina/ui/menu_tab.lua — Lumina
-- The Action center: the FIRST TAB of KOReader's menu (the one that comes down
-- from the top edge, on Home and inside a book). The other tabs of the menu
-- stay next to it, so everything else in KOReader is one tap away.
--
-- It is one page (lumina/ui/controls.lua): tiles (Library, inside a book only, which goes back to
-- Home; Wi-Fi; night mode; Settings, which opens the plugin's Settings; Sleep; Restart, which
-- restarts KOReader), brightness and warmth
-- sliders, and a last row with the custom actions as round buttons (icons only; they scroll when
-- they do not fit) and, at the right end, Hide / Show KOReader menu.
--
-- What it shows and in what order is chosen in Settings > Actions > What it shows
-- (data/center_items.lua, and data/custom_actions.lua for the actions). A round button is black
-- with a white icon when what the action toggles is on (night mode, the frontlight, Wi-Fi, the
-- accelerometer), and grey otherwise, like the tiles of Home. A toggle changes and the menu stays
-- open, so the new state is seen; any other action closes the menu and runs. "Hide KOReader menu"
-- takes every other tab out of the menu (as Zenos' zen mode does) and the button becomes "Show
-- KOReader menu"; turning the Action center off brings them back.
--
-- It is off until it is turned on in Settings. KOReader's TouchMenu only knows
-- lists of rows, so this patches it (once, install()) to draw a tab that holds a
-- panel instead: the tab is { id, icon, lumina_panel = function(touch_menu) ... }.
--
--   MenuTab.install(ui)        patches TouchMenu and, by where it is called from (the file
--                              manager or a book), the file manager's menu or the reader's
--   MenuTab.enabled()          whether the tab is on
--   MenuTab.hidden()           whether KOReader's own tabs are hidden

local Blitbuffer     = require("ffi/blitbuffer")
local Device         = require("device")
local Event          = require("ui/event")
local FocusManager   = require("ui/widget/focusmanager")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom           = require("ui/geometry")
local GestureRange   = require("ui/gesturerange")
local UIManager      = require("ui/uimanager")
local VerticalGroup  = require("ui/widget/verticalgroup")
local VerticalSpan   = require("ui/widget/verticalspan")
local Widget         = require("ui/widget/widget")
local CenterItems    = require("lumina.data.center_items")
local CustomActions  = require("lumina.data.custom_actions")
local LuminaPrefs    = require("lumina.data.prefs")

local Screen = Device.screen
local BLACK, WHITE = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE
local C_TAG       = Blitbuffer.Color8(0xDD)   -- the grey of an action with no on / off state

local PREF = "action_center"   -- the setting that turns the tab on
local HIDE_PREF = "action_center_hide_menu"   -- the other tabs of the menu are hidden
-- which actions it shows (custom_actions.lua): one list on Home, another inside a book
local function surfaceFor(ui)
    return (ui and ui.document) and "center_docs" or "center"
end
local TAB_ID = "lumina_center"


local function U(n) return Screen:scaleBySize(n) end

local MenuTab = {}
local installed, fm_installed, reader_installed = false, false, false

function MenuTab.enabled()
    return LuminaPrefs.get(PREF) == true
end

-- KOReader's own tabs are hidden (only this one is left): only while the tab is on, so
-- turning it off always brings the menu back.
function MenuTab.hidden()
    return MenuTab.enabled() and LuminaPrefs.get(HIDE_PREF) == true
end

-- ── What the tab shows ─────────────────────────────────────────────────────
-- The actions to show as round buttons (not the ones that are tiles), each with its state: { { c = action, on = true | false | nil }, ... }
local function entries(ui)
    local out = {}
    for _i, e in ipairs(CustomActions.surfaceList(surfaceFor(ui))) do
        if e.enabled and not CenterItems.isTile(e.action.id) then
            out[#out + 1] = { c = e.action, on = CustomActions.state(e.action) }
        end
    end
    return out
end

-- A string that changes when the state of any button changes.
local function stateSig(ui)
    local parts = {}
    for _i, e in ipairs(entries(ui)) do
        parts[#parts + 1] = e.c.id .. ":" .. (e.on == nil and "-" or (e.on and "1" or "0"))
    end
    -- and the tiles (Wi-Fi, night mode, ...)
    local ok, tiles = pcall(function() return require("lumina.ui.controls").stateSig(ui) end)
    if ok and tiles then parts[#parts + 1] = "|" .. tiles end
    return table.concat(parts, ",")
end

-- ── The row of round buttons ───────────────────────────────────────────────
-- Icons only, in one row (next to the Library button inside a book, at the start on
-- Home). When they do not all fit, a chevron says so and the row scrolls: tap the
-- chevron or swipe it, as the chips of Home do.
local Strip = Widget:extend{ entries = nil, width = 0, page = 1 }

function Strip:init()
    local ActionIcon = require("lumina.ui.action_icon")
    local OptionSheet = require("lumina.ui.option_sheet")
    self.widgets = {}
    self.d = U(38)      -- diameter of a round button (it sets the height of the row)
    self.gap = U(10)
    self.chev = U(26)   -- the room of a chevron
    self.cells = {}
    for i, e in ipairs(self.entries) do
        local icon = ActionIcon.widget(e.c.icon, U(20))
        self.widgets[#self.widgets + 1] = icon
        self.cells[i] = { c = e.c, on = e.on, icon = icon }
    end
    self.chev_left = OptionSheet.iconWidget("chevron-left", U(18), BLACK)
    self.chev_right = OptionSheet.iconWidget("chevron-right", U(18), BLACK)
    self.widgets[#self.widgets + 1] = self.chev_left
    self.widgets[#self.widgets + 1] = self.chev_right
    self.dimen = Geom:new{ x = 0, y = 0, w = self.width, h = self.d }
    self:layout()
end

-- The pages, worked out once: where each starts and how many buttons it holds. The
-- first has no chevron on the left, the others do, so they hold a little less; going
-- back is therefore to the start of the page before, whatever it holds.
function Strip:layout()
    local n = #self.cells
    local step = self.d + self.gap
    local function fits(avail) return math.max(0, math.floor((avail + self.gap) / step)) end
    if not self.pages then
        local pages = {}
        local first = 1
        repeat
            local left = (#pages > 0) and self.chev or 0
            local rest = n - first + 1
            local avail = self.width - left
            local page
            if fits(avail) >= rest then
                page = { first = first, count = rest, more = false, left = left }
            else
                page = { first = first, count = math.max(1, fits(avail - self.chev)), more = true, left = left }
            end
            pages[#pages + 1] = page
            first = first + page.count
        until first > n
        self.pages = pages
    end
    if self.page > #self.pages then self.page = #self.pages end
    if self.page < 1 then self.page = 1 end
    local cur = self.pages[self.page]
    self.first, self.count, self.more, self.left_reserved = cur.first, cur.count, cur.more, cur.left
end

function Strip:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    local r = math.floor(self.d / 2)
    local step = self.d + self.gap
    for i = 0, self.count - 1 do
        local cell = self.cells[self.first + i]
        if cell then
            local left = x + self.left_reserved + i * step
            -- on: black; off, and the actions that have no state: grey (as on Home)
            bb:paintRoundedRect(left, y, self.d, self.d, cell.on == true and BLACK or C_TAG, r)
            local isz = cell.icon:getSize()
            local ix = left + math.floor((self.d - isz.w) / 2)
            local iy = y + math.floor((self.d - isz.h) / 2)
            if cell.on == true then
                -- white icon on black: drawn black on white, then inverted
                bb:paintRect(ix, iy, isz.w, isz.h, WHITE)
                cell.icon:paintTo(bb, ix, iy)
                bb:invertRect(ix, iy, isz.w, isz.h)
            else
                cell.icon:paintTo(bb, ix, iy)
            end
        end
    end
    local function chevron(widget, cx)
        local sz = widget:getSize()
        widget:paintTo(bb, cx - math.floor(sz.w / 2), y + math.floor((self.d - sz.h) / 2))
    end
    if self.first > 1 then chevron(self.chev_left, x + math.floor(self.chev / 2)) end
    if self.more then chevron(self.chev_right, x + self.width - math.floor(self.chev / 2)) end
end

-- What is under a point: "prev", "next", a button, or nil.
function Strip:hit(pos)
    local x, y = self.dimen.x, self.dimen.y
    if pos.y < y or pos.y >= y + self.d or pos.x < x or pos.x >= x + self.width then return nil end
    if self.first > 1 and pos.x < x + self.chev then return "prev" end
    if self.more and pos.x >= x + self.width - self.chev then return "next" end
    local step = self.d + self.gap
    for i = 0, self.count - 1 do
        local left = x + self.left_reserved + i * step
        if pos.x >= left - math.floor(self.gap / 2) and pos.x < left + self.d + math.floor(self.gap / 2) then
            return self.cells[self.first + i]
        end
    end
end

-- Goes to the next page (dir 1) or the one before (dir -1) and draws the row again.
-- `remember(page)` keeps where it is, for when the panel is made again.
function Strip:scroll(dir, remember)
    local target = self.page + dir
    if target < 1 or target > #self.pages then return end
    self.page = target
    self:layout()
    if remember then remember(self.page) end
    UIManager:setDirty("all", function() return "ui", self.dimen end)
end

function Strip:free()
    for _i, w in ipairs(self.widgets or {}) do
        if w.free then w:free() end
    end
    self.widgets = {}
end

-- ── The panel ──────────────────────────────────────────────────────────────
-- Builds the panel for `touch_menu` (width: its item_width). `ui` is the reader
-- inside a book, the file manager elsewhere: the actions run there.
function MenuTab.buildPanel(touch_menu, ui)
    -- the panel that was here goes
    local old = touch_menu._lumina_refs
    if old then
        if old.strip then old.strip:free() end
        if old.body and old.body.free then pcall(function() old.body:free() end) end
        touch_menu._lumina_refs = nil
    end
    local _ = require("lumina.i18n")
    local W = touch_menu.item_width or (Screen:getWidth() - 2 * U(16))
    local pad = U(18)
    local list = entries(ui)
    -- The Hide button can be turned off, but never while the menu is hidden: Show is the way back.
    local hidden = MenuTab.hidden()
    local hide_text
    if hidden then
        hide_text = _("Show")
    elseif CenterItems.isEnabled("hide") then
        hide_text = _("Hide")
    end
    local body, controls = require("lumina.ui.controls").build(touch_menu, ui, W - 2 * pad, {
        make_strip = function(width)
            if #list == 0 then return nil end
            return Strip:new{ entries = list, width = width, page = touch_menu._lumina_strip_page or 1 }
        end,
        hide_text = hide_text,
    })
    touch_menu._lumina_refs = { ui = ui, body = body, controls = controls, strip = controls.strip }
    return FrameContainer:new{
        bordersize = 0, padding = 0, padding_left = pad, padding_right = pad, width = W,
        VerticalGroup:new{
            align = "left",
            VerticalSpan:new{ width = U(11) },
            body,
            VerticalSpan:new{ width = U(8) },
        },
    }
end

-- The panel looks again a few times after a toggle (Wi-Fi takes seconds to come
-- on) and is drawn again only if something changed.
local function followState(touch_menu, before, ui)
    local function look()
        if not (touch_menu.item_table and touch_menu.item_table.lumina_panel) then return end
        if not touch_menu.show_parent or not UIManager:isWidgetShown(touch_menu.show_parent) then return end
        local now = stateSig(ui)
        if now ~= before then
            before = now
            touch_menu:updateItems(1)
        end
    end
    UIManager:scheduleIn(0.3, look)
    UIManager:scheduleIn(1.5, look)
    UIManager:scheduleIn(4, look)
    UIManager:scheduleIn(9, look)
    UIManager:scheduleIn(16, look)
end

-- Library (inside a book): the same as the menu's File browser tab, which Lumina
-- makes instant (main.lua): the book is parked under Home when it can be, else the
-- usual exit to the file browser.
local function goLibrary(touch_menu, ui)
    local menu = ui and ui.menu
    local item = menu and menu.menu_items and menu.menu_items.filemanager
    if item and type(item.callback) == "function" then
        item.callback()
        return
    end
    touch_menu:closeMenu()
    if ui then pcall(function() ui:handleEvent(Event:new("Home")) end) end
end

-- The Settings button: Lumina's own Settings, over whatever is below (Home or the book).
local function openSettings(touch_menu)
    touch_menu:closeMenu()
    UIManager:nextTick(function()
        local ok, err = pcall(function() require("lumina.ui.settings").show() end)
        if not ok then
            pcall(function() require("lumina.ui.toast").error(tostring(err), { timeout = 6 }) end)
        end
    end)
end

-- Hide / Show KOReader menu: the other tabs of the menu go (this one stays alone)
-- or come back. The menu in front has the tabs it was made with, so it is closed
-- and opened again on this tab; opening a menu syncs its tabs (syncTabs).
local function toggleHide(touch_menu, refs)
    LuminaPrefs.set(HIDE_PREF, LuminaPrefs.get(HIDE_PREF) ~= true)
    local ui = refs and refs.ui
    touch_menu:closeMenu()
    UIManager:nextTick(function()
        local menu = ui and ui.menu
        if menu and menu.onShowMenu then pcall(menu.onShowMenu, menu, 1) end
    end)
end

local function activate(touch_menu, refs, cell)
    local c = cell.c
    if cell.on ~= nil then
        -- it switches something: it changes, the menu stays open and shows the new state
        local before = stateSig(refs.ui)
        CustomActions.run(c.id, refs.ui)
        followState(touch_menu, before, refs.ui)
    else
        touch_menu:closeMenu()
        UIManager:nextTick(function() CustomActions.run(c.id, refs.ui) end)
    end
end

-- Which page of the row of round buttons is shown, kept for the next time the panel is made.
local function rememberPage(touch_menu)
    return function(page) touch_menu._lumina_strip_page = page end
end

-- A tap inside the menu while the panel is shown. True: it was taken here.
local function handleTap(touch_menu, ges)
    local refs = touch_menu._lumina_refs
    if not refs then return true end
    local pos = ges.pos
    if refs.controls then
        local hit = require("lumina.ui.controls").hit(refs.controls, pos)
        if hit then
            if hit.kind == "hide" then
                toggleHide(touch_menu, refs)
            elseif hit.kind == "settings" then
                openSettings(touch_menu)
            elseif hit.kind == "library" then
                goLibrary(touch_menu, refs.ui)
            elseif hit.kind == "custom" then
                activate(touch_menu, refs, { c = hit.tile.c, on = CustomActions.state(hit.tile.c) })
            elseif hit.kind == "run" then
                touch_menu:closeMenu()
                UIManager:nextTick(function() require("lumina.ui.actions").run(hit.tile.run, refs.ui) end)
            elseif hit.kind == "tile" then
                -- it switches something: the menu stays open and shows the new state
                local before = stateSig(refs.ui)
                require("lumina.ui.controls").tap(touch_menu, refs.controls, hit, pos)
                followState(touch_menu, before, refs.ui)
            else
                require("lumina.ui.controls").tap(touch_menu, refs.controls, hit, pos)
            end
            return true
        end
    end
    if refs.strip then
        local hit = refs.strip:hit(pos)
        if hit == "prev" then
            refs.strip:scroll(-1, rememberPage(touch_menu))
            return true
        elseif hit == "next" then
            refs.strip:scroll(1, rememberPage(touch_menu))
            return true
        elseif hit then
            activate(touch_menu, refs, hit)
            return true
        end
    end
    return true   -- the rest of the panel does nothing, and does not close the menu
end

local function inPanelMode(touch_menu)
    return touch_menu and touch_menu.item_table and touch_menu.item_table.lumina_panel ~= nil
end

-- ── The tab in the menus ───────────────────────────────────────────────────
-- The icon of the tab is the plugin's adjust.svg. KOReader's menu only knows icons by
-- name, so the tab carries one of its own ("home", which always draws) and, once the menu
-- is built, the button's picture is swapped for ours (swapTabIcon).
local here = debug.getinfo(1, "S").source:match("^@?(.*[/\\])") or "./"
local ICON_DIRS = {
    here .. "../icons/",
    here .. "icons/",
    here .. "../../icons/",
    here .. "../assets/icons/",
}

local function findSettings2Svg()
    for _i, dir in ipairs(ICON_DIRS) do
        local p = dir .. "adjust.svg"
        local f = io.open(p, "r")
        if f then
            f:close()
            return p
        end
    end
    return nil
end

local function loadSettings2Icon(w, h)
    local path = findSettings2Svg()
    if path then
        local ImageWidget = require("ui/widget/imagewidget")
        local ok, img = pcall(function()
            return ImageWidget:new{
                file = path,
                width = w,
                height = h,
                alpha = true,
                fgcolor = BLACK,
                original_in_nightmode = false,
                file_do_cache = false,
            }
        end)
        if ok and img then
            img._lumina_settings2 = true
            return img
        end
    end
    local ok, w_opt = pcall(function()
        return require("lumina.ui.option_sheet").iconWidget("adjust", math.min(w, h), BLACK)
    end)
    if ok and w_opt then
        w_opt._lumina_settings2 = true
        return w_opt
    end
    return nil
end

local function replaceChild(node, target, replacement, seen)
    if type(node) ~= "table" or seen[node] then return false end
    seen[node] = true
    for k, v in pairs(node) do
        if v == target then
            node[k] = replacement
            return true
        elseif type(v) == "table" and k ~= "parent" and k ~= "show_parent" and k ~= "_lumina_orig_footer" then
            if replaceChild(v, target, replacement, seen) then
                return true
            end
        end
    end
    return false
end

local function swapTabIcon(touch_menu)
    local bar = touch_menu.bar
    local button = bar and bar.icon_widgets and bar.icon_widgets[1]
    local old = button and button.image
    if not old or old._lumina_settings2 then return end
    local sz = old:getSize()
    local icon = loadSettings2Icon(sz.w, sz.h)
    if not icon then return end
    if replaceChild(button, old, icon, {}) then
        button.image = icon
        if old.free then pcall(function() old:free() end) end
    end
end

local function makeTab(ui)
    return {
        id = TAB_ID,
        icon = "home",
        remember = false,
        ui = ui,
        lumina_panel = function(touch_menu) return MenuTab.buildPanel(touch_menu, ui) end,
    }
end

-- Puts the tabs of `menu` (a FileManagerMenu or a ReaderMenu) as they should be now:
-- this tab first when it is on, and gone when it is off; KOReader's own tabs away
-- (kept in menu._lumina_hidden, in order) while "Hide KOReader menu" is on, and back
-- otherwise. It changes the table the menu already has, in place, and runs every time
-- the menu opens (as Zenos' zen mode does), so a change in Settings or the button needs
-- no restart and no menu made again.
local function syncTabs(menu)
    local tabs = menu and menu.tab_item_table
    if type(tabs) ~= "table" then return end
    local function indexOf(tab)
        for i, t in ipairs(tabs) do
            if t == tab then return i end
        end
    end

    -- KOReader's tabs back first, when they should be shown
    local hidden = menu._lumina_hidden
    if type(hidden) == "table" and not MenuTab.hidden() then
        for _i, tab in ipairs(hidden) do
            if not indexOf(tab) then tabs[#tabs + 1] = tab end
        end
        menu._lumina_hidden = nil
    end

    -- this tab: first when on, gone when off
    local ours_i
    for i, t in ipairs(tabs) do
        if t.id == TAB_ID then ours_i = i; break end
    end
    if MenuTab.enabled() then
        if not ours_i then
            table.insert(tabs, 1, makeTab(menu.ui))
        elseif ours_i ~= 1 then
            table.insert(tabs, 1, table.remove(tabs, ours_i))
        end
    elseif ours_i then
        table.remove(tabs, ours_i)
    end

    -- Hide KOReader menu: this tab alone
    if MenuTab.hidden() then
        local removed = {}
        for i = #tabs, 1, -1 do
            if tabs[i].id ~= TAB_ID then
                table.insert(removed, 1, tabs[i])
                table.remove(tabs, i)
            end
        end
        if #removed > 0 then menu._lumina_hidden = removed end
    end
end

-- The two menu classes (the file manager's, the reader's): the tabs are synced when
-- they are made and every time the menu opens.
local function patchMenuClass(Class)
    local orig_set = Class.setUpdateItemTable
    if orig_set then
        function Class:setUpdateItemTable()
            orig_set(self)
            self._lumina_hidden = nil   -- the tabs are new ones
            syncTabs(self)
        end
    end
    local orig_show = Class.onShowMenu
    if orig_show then
        function Class:onShowMenu(tab_index, ...)
            if self.tab_item_table == nil and self.setUpdateItemTable then self:setUpdateItemTable() end
            syncTabs(self)
            return orig_show(self, tab_index, ...)
        end
    end
end

-- The file manager's menu (the one Home opens).
local function installFileManager()
    if fm_installed then return end
    local ok, FileManagerMenu = pcall(require, "apps/filemanager/filemanagermenu")
    if not (ok and FileManagerMenu) then return end
    fm_installed = true
    patchMenuClass(FileManagerMenu)
end

-- The reader's menu. Only called when a book is open: its modules are loaded by then.
local function installReader()
    if reader_installed then return end
    local ok, ReaderMenu = pcall(require, "apps/reader/modules/readermenu")
    if not (ok and ReaderMenu) then return end
    reader_installed = true
    patchMenuClass(ReaderMenu)
end

-- `ui`: the file manager or the reader the plugin is loaded in.
function MenuTab.install(ui)
    -- which menu this process can patch now (the classes of the other one may not be loaded)
    if ui and ui.document then installReader() else installFileManager() end
    if not installed then
        installed = true
        MenuTab.patchTouchMenu()
    end
end

-- The drag of a slider: pan and pan_release have to reach this menu wherever the finger is.
-- KOReader's own Pan slot (if the menu has one) is pointed at our handler, so that its own
-- handler cannot take the gesture first (a slot that someone else already pointed elsewhere is
-- left alone, and ours is added next to it).
local function ensurePanGestures(touch_menu)
    if touch_menu._lumina_pan_ready then return end
    touch_menu._lumina_pan_ready = true
    touch_menu.ges_events = touch_menu.ges_events or {}
    local full = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    local pan = touch_menu.ges_events.Pan
    if type(pan) == "table" and pan[1] and pan.event == nil then
        pan.event = "LuminaPan"
    else
        touch_menu.ges_events.LuminaPan = { GestureRange:new{ ges = "pan", range = full } }
    end
    touch_menu.ges_events.LuminaPanRelease = { GestureRange:new{ ges = "pan_release", range = full } }
end

function MenuTab.patchTouchMenu()
    local TouchMenu = require("ui/widget/touchmenu")

    -- The menu opens on the first tab, this one.
    local orig_init = TouchMenu.init
    function TouchMenu:init()
        local first = self.tab_item_table and self.tab_item_table[1]
        if first and first.id == TAB_ID then
            self.last_index = 1
            -- In a book KOReader opens its bottom bar (typography, margins...) together
            -- with the menu. It is another menu: it does not belong with this tab. It is
            -- closed in the same tick it was asked for, so it is never drawn.
            local ui = first.ui
            if ui and ui.document then
                pcall(function() ui:handleEvent(Event:new("CloseConfigMenu")) end)
            end
        end
        local result = orig_init(self)
        if first and first.id == TAB_ID then
            pcall(swapTabIcon, self)
            pcall(ensurePanGestures, self)
        end
        return result
    end

    -- A tab with a panel instead of rows.
    local orig_updateItems = TouchMenu.updateItems
    function TouchMenu:updateItems(target_page, target_item_id)
        if not inPanelMode(self) then
            self._lumina_refs = nil
            local res = orig_updateItems(self, target_page, target_item_id)
            if self.footer and self.footer.resetLayout then
                self.footer:resetLayout()
            end
            return res
        end
        -- The page buttons of the footer have nothing to do here (they are hidden, but still take taps).
        for _i, btn in ipairs({ self.page_info_left_chev, self.page_info_right_chev, self.page_info_text }) do
            if not btn._lumina_patched then
                btn._lumina_patched = true
                local orig_tap = btn.onTapSelectButton
                btn.onTapSelectButton = function(b, ...)
                    if inPanelMode(self) then return true end
                    return orig_tap(b, ...)
                end
            end
        end
        local old_dimen = self.dimen and self.dimen:copy()
        local real_table = self.item_table
        self.item_table = { { text = "" } }
        pcall(orig_updateItems, self, 1, nil)
        self.item_table = real_table
        if type(self.updateTimeInfo) == "function" then pcall(self.updateTimeInfo, self) end
        if type(self.updateFooter) == "function" then pcall(self.updateFooter, self) end
        for _i, w in ipairs(self.item_group) do
            if w ~= self.bar and w ~= self.footer_top_margin and w ~= self.footer and w.free then
                pcall(function() w:free() end)
            end
        end
        self.item_group:clear()
        self.layout = {}
        table.insert(self.item_group, self.bar)
        table.insert(self.layout, self.bar.icon_widgets)
        table.insert(self.item_group, self.item_table.lumina_panel(self))
        table.insert(self.item_group, self.footer_top_margin)
        table.insert(self.item_group, self.footer)
        self.page, self.page_num = 1, 1
        self.page_info_text:setText("")
        self.page_info_left_chev:showHide(false)
        self.page_info_right_chev:showHide(false)
        if self.footer and self.footer.resetLayout then
            self.footer:resetLayout()
        end
        self.dimen.w = self.width
        self.dimen.h = self.item_group:getSize().h + self.bordersize * 2 + self.padding
        self:moveFocusTo(self.cur_tab, 1, FocusManager.NOT_FOCUS)
        pcall(swapTabIcon, self)
        -- "all": the tab before may have been taller, and what it left below this one
        -- is repainted too.
        UIManager:setDirty("all", function()
            local refresh_dimen = old_dimen and old_dimen:combine(self.dimen) or self.dimen
            return "ui", refresh_dimen
        end)
    end

    -- A swipe to the side: on a slider it moves it (to where the swipe ended); on the row of
    -- round buttons it scrolls it; elsewhere it does nothing.
    local orig_onSwipe = TouchMenu.onSwipe
    if orig_onSwipe then
        function TouchMenu:onSwipe(arg, ges_ev)
            local d = ges_ev and ges_ev.direction
            if inPanelMode(self) and (d == "west" or d == "east") then
                local refs = self._lumina_refs
                local pos = ges_ev and ges_ev.pos
                -- the swipe that can follow a drag of a slider is not for anything else
                if self._lumina_drag_end and require("lumina.ui.widgets").now() - self._lumina_drag_end < 0.4 then
                    return true
                end
                if refs and pos then
                    local ctl = refs.controls
                    local Controls = ctl and require("lumina.ui.controls")
                    local slider = Controls and Controls.sliderAt(ctl, pos)
                    if ctl and ctl.drag then
                        ctl.drag:commit()
                        ctl.drag = nil
                    elseif slider then
                        -- a fast drag arrives as a swipe: its start is `pos`, its end is worked out
                        local end_x = pos.x + ((d == "east") and 1 or -1) * (tonumber(ges_ev.distance) or 0)
                        slider:setFromX(end_x, "ui")
                        slider:commit()
                    elseif refs.strip and refs.strip.dimen and pos:intersectWith(refs.strip.dimen) then
                        refs.strip:scroll(d == "west" and 1 or -1, rememberPage(self))
                    end
                end
                return true
            end
            return orig_onSwipe(self, arg, ges_ev)
        end
    end

    -- Dragging a slider: the pan starts on its track (not a vertical one), follows the finger
    -- and ends with the release. Elsewhere the menu's own handler, if it has one, is used.
    local orig_onPan = TouchMenu.onPan
    function TouchMenu:onLuminaPan(arg, ges_ev)
        local refs = inPanelMode(self) and self._lumina_refs or nil
        local ctl = refs and refs.controls
        local pos = ges_ev and ges_ev.pos
        if not (ctl and pos) then
            if orig_onPan then return orig_onPan(self, arg, ges_ev) end
            return
        end
        if ctl.drag then
            ctl.drag:setFromX(pos.x, "fast")
            return true
        end
        local dir = ges_ev.direction
        if dir ~= "north" and dir ~= "south" then
            local slider = require("lumina.ui.controls").sliderAt(ctl, pos)
            if slider then
                ctl.drag = slider
                slider:setFromX(pos.x, "fast")
                return true
            end
        end
        if orig_onPan then return orig_onPan(self, arg, ges_ev) end
    end

    function TouchMenu:onLuminaPanRelease(arg, ges_ev)
        local refs = inPanelMode(self) and self._lumina_refs or nil
        local ctl = refs and refs.controls
        if not (ctl and ctl.drag) then return end
        local slider = ctl.drag
        ctl.drag = nil
        if ges_ev and ges_ev.pos then slider:setFromX(ges_ev.pos.x, "ui") end
        slider:commit()
        self._lumina_drag_end = require("lumina.ui.widgets").now()
        return true
    end

    -- Wi-Fi and Bluetooth change a while after they are asked to: the panel is drawn again when
    -- the system says so (and not in the middle of a drag).
    for _i, name in ipairs({ "onNetworkConnected", "onNetworkDisconnected", "onNetworkStateChanged", "onBluetoothStateChanged" }) do
        local orig = TouchMenu[name]
        TouchMenu[name] = function(self, ...)
            local result
            if orig then result = orig(self, ...) end
            if inPanelMode(self) and not self._lumina_refresh_pending then
                self._lumina_refresh_pending = true
                UIManager:scheduleIn(0.4, function()
                    self._lumina_refresh_pending = false
                    local refs = self._lumina_refs
                    if not inPanelMode(self) or not refs then return end
                    if refs.controls and refs.controls.drag then return end
                    if not self.show_parent or not UIManager:isWidgetShown(self.show_parent) then return end
                    self:updateItems(1)
                end)
            end
            return result
        end
    end

    -- Taps on the panel.
    local orig_onTapCloseAllMenus = TouchMenu.onTapCloseAllMenus
    function TouchMenu:onTapCloseAllMenus(arg, ges_ev)
        if inPanelMode(self) and ges_ev and ges_ev.pos and self.dimen and ges_ev.pos:intersectWith(self.dimen) then
            return handleTap(self, ges_ev)
        end
        return orig_onTapCloseAllMenus(self, arg, ges_ev)
    end
end

return MenuTab
