-- lumina/data/center_items.lua — Lumina
-- What the Action center (lumina/ui/controls.lua) shows and in what order. Stored in
-- G_reader_settings, so the menu and Settings > Actions > What it shows read the same list.
--
--   CenterItems.list(group, available)   the items of a group, in order: { { id, label, enabled }, ... }
--   CenterItems.enabledIds(group, in_book)   the ids of the ones that are on, in order
--   CenterItems.isEnabled(id)
--   CenterItems.setEnabled(id, on)       false, "max" when there are MAX_TILES buttons on
--   CenterItems.move(id, dir, available) dir = -1 (up) or 1 (down), inside its group
--   CenterItems.count(available)         how many are on, and how many there are (the reader's
--                                        actions are not counted)
--   CenterItems.addTile(id)              puts one of the reader's actions among the buttons at the
--                                        top; false, "max" when there is no room
--   CenterItems.removeTile(id)           back among the other actions
--   CenterItems.isTile(id)
--
-- The groups: "tiles" (the buttons at the top), "light" (the sliders) and "menu" (the Hide /
-- Show button). `available(id)` says whether this device has an item (Controls.available):
-- the others are left out, but keep their place.
--
-- The reader's own actions (data/custom_actions.lua) have a card of theirs, in the order of its
-- "center" list. One that is made a tile is kept here too, only for its place among them:
-- whether it is on, on Home and in books, is always read from and saved in that list.

local _ = require("lumina.i18n")

local CustomActions = require("lumina.data.custom_actions")

local M = {}

-- The most buttons at the top that can be on: more would not leave room for the rest.
local MAX_TILES = 12
M.MAX_TILES = MAX_TILES

local KEY = "lumina_center_items"

-- The items of each group, in the order they start in. All of them start on.
local GROUPS = {
    tiles = { "library", "wifi", "night", "settings", "sleep", "restart" },
    light = { "light", "warmth" },
    menu  = { "hide" },
}
local GROUP_ORDER = { "tiles", "light", "menu" }

local GROUP_OF = {}
for group, ids in pairs(GROUPS) do
    for _i, id in ipairs(ids) do GROUP_OF[id] = group end
end

-- An action of the reader that is not there any more has no group, and is left out.
local function groupOf(id)
    return GROUP_OF[id] or (CustomActions.get(id) and "tiles") or nil
end

local function actionShown(id)
    return CustomActions.isShown("center", id) or CustomActions.isShown("center_docs", id)
end

local function labelOf(id)
    if not GROUP_OF[id] then return CustomActions.get(id).name end
    if id == "library" then return _("Library (inside a book)") end
    if id == "wifi" then return _("Wi-Fi") end
    if id == "night" then return _("Night mode") end
    if id == "settings" then return _("Settings") end
    if id == "sleep" then return _("Sleep") end
    if id == "restart" then return _("Restart KOReader") end
    if id == "light" then return _("Brightness") end
    if id == "warmth" then return _("Warmth") end
    if id == "hide" then return _("Hide KOReader menu button") end
end

-- Every item, group after group: { { id, enabled }, ... }
local function read()
    local ok, saved = pcall(function() return G_reader_settings:readSetting(KEY) end)
    saved = (ok and type(saved) == "table") and saved or {}
    local out, seen = {}, {}
    for _g, group in ipairs(GROUP_ORDER) do
        for _i, e in ipairs(saved) do
            if type(e) == "table" and type(e.id) == "string" and not seen[e.id] and groupOf(e.id) == group then
                seen[e.id] = true
                local on = e.enabled ~= false
                if not GROUP_OF[e.id] then on = actionShown(e.id) end
                out[#out + 1] = { id = e.id, enabled = on }
            end
        end
        -- the ones that are not saved (a new version, or nothing saved yet): at the end, on
        for _i, id in ipairs(GROUPS[group]) do
            if not seen[id] then
                seen[id] = true
                out[#out + 1] = { id = id, enabled = true }
            end
        end
    end
    return out
end

local function write(items)
    pcall(function() G_reader_settings:saveSetting(KEY, items) end)
    -- Open screens are told something changed (Settings checks this when it is painted).
    local ok, Prefs = pcall(require, "lumina.data.prefs")
    if ok and Prefs and Prefs.touch then Prefs.touch() end
end

function M.list(group, available)
    local out = {}
    for _i, e in ipairs(read()) do
        if groupOf(e.id) == group and (not available or available(e.id)) then
            out[#out + 1] = { id = e.id, label = labelOf(e.id), enabled = e.enabled }
        end
    end
    return out
end

function M.enabledIds(group, in_book)
    local out = {}
    for _i, e in ipairs(M.list(group)) do
        local on = e.enabled
        if not GROUP_OF[e.id] then on = CustomActions.isShown(in_book and "center_docs" or "center", e.id) end
        if on then out[#out + 1] = e.id end
    end
    return out
end

-- Whether one more button fits at the top.
local function hasRoom()
    local n = 0
    for _i, e in ipairs(M.list("tiles")) do
        if e.enabled then n = n + 1 end
    end
    return n < MAX_TILES
end

function M.isTile(id)
    if GROUP_OF[id] then return false end
    for _i, e in ipairs(read()) do
        if e.id == id then return true end
    end
    return false
end

function M.addTile(id)
    if M.isTile(id) then return true end
    if not CustomActions.get(id) then return false end
    if actionShown(id) and not hasRoom() then return false, "max" end
    local items = read()
    items[#items + 1] = { id = id, enabled = true }
    write(items)
    return true
end

function M.removeTile(id)
    if not M.isTile(id) then return false end
    local items = {}
    for _i, e in ipairs(read()) do
        if e.id ~= id then items[#items + 1] = e end
    end
    write(items)
    return true
end

function M.isEnabled(id)
    for _i, e in ipairs(read()) do
        if e.id == id then return e.enabled end
    end
    return false
end

function M.setEnabled(id, on)
    local items = read()
    for _i, e in ipairs(items) do
        if e.id == id then
            if on and not e.enabled and groupOf(id) == "tiles" and not hasRoom() then return false, "max" end
            e.enabled = on and true or false
            if not GROUP_OF[id] then
                CustomActions.setShown("center", id, on)
                CustomActions.setShown("center_docs", id, on)
            end
            write(items)
            return true
        end
    end
    return false
end

function M.move(id, dir, available)
    local items = read()
    local from
    for i, e in ipairs(items) do
        if e.id == id then from = i; break end
    end
    if not from then return false end
    -- the next one of its group that this device has (the ones that are not shown are jumped over)
    local to = from + dir
    while items[to] and groupOf(items[to].id) == groupOf(id) and available and not available(items[to].id) do
        to = to + dir
    end
    if not items[to] or groupOf(items[to].id) ~= groupOf(id) then return false end
    table.insert(items, to, table.remove(items, from))
    write(items)
    return true
end

function M.count(available)
    local on, total = 0, 0
    for _i, e in ipairs(read()) do
        if GROUP_OF[e.id] and (not available or available(e.id)) then
            total = total + 1
            if e.enabled then on = on + 1 end
        end
    end
    return on, total
end

return M
