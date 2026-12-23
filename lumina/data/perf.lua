-- lumina/data/perf.lua — Lumina
-- Timing lines in KOReader's log ("[lumina perf] ..."), to see where loading
-- time goes on a real device. Builds no widgets.

local logger          = require("logger")

local LuminaPerf = {}

local ok_time, time = pcall(require, "ui/time")
if not (ok_time and time and time.now and time.since and time.to_ms) then time = nil end

-- A start mark for LuminaPerf.log.
function LuminaPerf.start()
    if time then return time.now() end
    return os.clock()
end

-- Logs `label` with the milliseconds since `mark`, plus an optional
-- string.format detail, e.g. LuminaPerf.log("scan", t, "books=%d", n).
function LuminaPerf.log(label, mark, fmt, ...)
    local ms
    if time then
        ms = time.to_ms(time.since(mark))
    else
        ms = (os.clock() - mark) * 1000
    end
    local detail = fmt and (" " .. string.format(fmt, ...)) or ""
    logger.info(string.format("[lumina perf] %s: %.0fms%s", label, ms, detail))
end

return LuminaPerf
