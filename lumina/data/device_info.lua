-- lumina/data/device_info.lua — Lumina
-- What the status bar and its box tell of the device: the memory and the storage that are free. Builds no widgets.
--
--   DeviceInfo.memory()      free and total, in bytes; nil when the device does not say
--   DeviceInfo.storage()     the same for the place where the books are. Asking the system takes a moment, so what it said
--                            is good for five minutes
--   DeviceInfo.text(bytes)   "412 MB", "9 GB"
--   DeviceInfo.freeMemory()  lets go of the covers Lumina keeps in memory (they come back as they are shown) and collects
--                            what nobody uses; returns how much is free now

local _ = require("lumina.i18n")

local DeviceInfo = {}

local MIB, KEEP = 1024 * 1024, 300

function DeviceInfo.memory()
    local p = require("lumina.data.memory").profile()
    if not (p.available and p.total) then return nil end
    return p.available, p.total
end

local asked_at, free, total
function DeviceInfo.storage()
    local now = os.time()
    if asked_at and now >= asked_at and now - asked_at < KEEP then return free, total end
    asked_at, free, total = now, nil, nil
    pcall(function()
        local dir = require("lumina.data.library").homeDir() or require("datastorage"):getDataDir()
        local usage = require("util").diskUsage(dir)
        free, total = tonumber(usage.available), tonumber(usage.total)
    end)
    if not (free and total and total > 0) then free, total = nil, nil end
    return free, total
end

function DeviceInfo.text(bytes)
    local mb = bytes / MIB
    if mb < 2048 then return string.format(_("%d MB"), math.floor(mb)) end
    return string.format(_("%d GB"), math.floor(mb / 1024))
end

function DeviceInfo.freeMemory()
    local Memory = require("lumina.data.memory")
    Memory.releaseForReader()
    Memory.afterReader()
    return (DeviceInfo.memory())
end

return DeviceInfo
