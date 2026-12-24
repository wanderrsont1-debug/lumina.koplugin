-- tests/exit_test.lua — "Exit KOReader" from inside a book opened from Lumina: the screen waiting under the
-- book is closed too, or KOReader would go on running (main.lua, onCloseDocument).
-- Run from the plugin folder: luajit tests/exit_test.lua
package.path = "./?.lua;" .. package.path
-- Whatever KOReader module main.lua asks for that is not faked here answers with a class that does nothing.
local Class = {}
Class.__index = function() return function() end end
Class.extend = function(_, o) return setmetatable(o or {}, Class) end
table.insert(package.loaders, 2, function(name)
    if name:match("^lumina%.") then return nil end
    return function() return setmetatable({ extend = Class.extend, new = Class.extend }, Class) end
end)
local task
local UIManager = { _window_stack = {} }
function UIManager:scheduleIn(_, fn) task = fn end
UIManager.nextTick = function(self, fn) self:scheduleIn(0, fn) end
function UIManager:show(w) table.insert(self._window_stack, { widget = w }) end
function UIManager:close(w)
    for i, entry in ipairs(self._window_stack) do if entry.widget == w then table.remove(self._window_stack, i) return end end
end
package.preload["ui/uimanager"] = function() return UIManager end
package.preload["lumina.i18n"] = function() return function(s) return s end end
package.preload["lumina.ui.transition"] = function() return { region = function() end, closing = function() end, close = function() end } end
local pending
package.preload["lumina.ui.session"] = function()
    return { returning = function() return pending end, take = function() pending = false end }
end
G_reader_settings = { readSetting = function() end }
local Lumina = dofile("main.lua")

local home, menu = { name = "lumina_home", lumina_tab = "home" }, { name = "menu" }
local reader, browser = {}, {}
package.loaded["apps/reader/readerui"], package.loaded["apps/filemanager/filemanager"] = reader, browser
local function closeBook(after)
    UIManager._window_stack, pending, task = {}, true, nil
    reader.instance, browser.instance = nil, nil
    UIManager:show(home)
    UIManager:show({ toast = true })
    Lumina.onCloseDocument({ ui = after.ui or {} })
    if after.run then after.run() end
    if task then task() end
    for _i, entry in ipairs(UIManager._window_stack) do if entry.widget == home then return true end end
    return false
end

assert(not closeBook({}), "nothing but Lumina is left: its screen must be closed, so that KOReader quits")
assert(closeBook({ run = function() browser.instance = {} end }), "the file browser is back: Lumina stays")
assert(closeBook({ run = function() reader.instance = {} end }), "another book is open: Lumina stays")
assert(closeBook({ run = function() UIManager:show(menu) end }), "a window of KOReader is open: Lumina stays")
assert(closeBook({ ui = { tearing_down = true } }), "the book only loads again: Lumina stays")
print("ok")
