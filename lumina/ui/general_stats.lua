-- lumina/ui/general_stats.lua — Lumina
-- The reading statistics of every book together, on a full screen, opened from the clock of the status bar, from the
-- More menu and from the cards at the top of Home. Five tabs: Week, Month, Year, All time and Goals.
--
-- This file is the screen: the title, the tabs, reading the numbers and the taps. What a tab shows is drawn by
-- stats_cards.lua, which also says where each thing can be tapped (self.marks, self.prev_rect...) and which parts the
-- page has (self.zones).
--
-- Drawing: on e-ink every draw is a visible change, so a page is drawn ONCE, when all it shows (numbers, books, covers)
-- has been read. The first time a tab is opened its pill turns black at once, what was on the screen stays while the
-- data is read in small steps (so a tap is still handled between them), and then the part under the tabs changes. After
-- that a tap (a day, a month) sends to the panel only the parts that are not the same any more: see redraw.
-- What was read is kept after the screen is closed, until there is new reading or the library changes (see signature).
-- Every query is timed in KOReader's log ("[lumina perf] stats ...").
--
--   require("lumina.ui.general_stats").show{ goals = true }      opens it on Goals
--   require("lumina.ui.general_stats").show{ range = "year" }    or on "week" (when nothing is said), "month", "year", "all"

local Blitbuffer      = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device          = require("device")
local FrameContainer  = require("ui/widget/container/framecontainer")
local Geom            = require("ui/geometry")
local GestureRange    = require("ui/gesturerange")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local InputContainer  = require("ui/widget/container/inputcontainer")
local TextBoxWidget   = require("ui/widget/textboxwidget")
local UIManager       = require("ui/uimanager")
local logger          = require("logger")
local _               = require("lumina.i18n")
local Canvas          = require("lumina.ui.canvas")
local Kit             = require("lumina.ui.home_kit")
local LuminaPerf      = require("lumina.data.perf")
local LuminaPrefs     = require("lumina.data.prefs")
local LuminaStats     = require("lumina.data.stats")
local LuminaWidgets   = require("lumina.ui.widgets")
local StatsCards      = require("lumina.ui.stats_cards")

local Screen = Device.screen
local U = Kit.U
local BLACK, WHITE = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE
local SOFT = Blitbuffer.COLOR_GRAY_E or Blitbuffer.COLOR_LIGHT_GRAY
local MAX_W, MAX_W_WIDE, MAX_H = 640, 860, 720   -- dp: on a big screen the page stays this size (the second one: held sideways)

local TABS = { "week", "month", "year", "all", "goals" }

local Module = {}

local GeneralStats = InputContainer:extend{
    name = "lumina_general_stats",
    covers_fullscreen = true,
    dithered = true,
}

-- Runs fn once the screen has been painted (the tick after the next one).
local function later(fn)
    if UIManager.tickAfterNext then
        UIManager:tickAfterNext(fn)
    else
        UIManager:scheduleIn(0.1, fn)
    end
end

-- The cover of a book for a cw x ch slot, and the size it takes. book: { file, title, authors }; one that is not in the
-- library any more (no file) gets a cover with its title.
function GeneralStats:cover(book, cw, ch)
    if not book.file then
        return LuminaWidgets.titleCover(nil, cw, ch, { title = book.title or "", author = book.authors }), cw, ch
    end
    local cover = LuminaWidgets.makeCover(book.file, cw, ch)
    local ok, bw, bh = pcall(LuminaWidgets.coverBox, book.file, cw, ch)
    if not ok or not bw or not bh then bw, bh = cw, ch end
    return cover, bw, bh
end

-- ── Data ──
-- Everything is read once and kept in self.cache; false: it was asked for and there is none.

function GeneralStats:keep(key, read)
    if self.cache[key] == nil then self.cache[key] = read() or false end
    return self.cache[key] or nil
end

-- How many months or years ago is what a tab shows.
function GeneralStats:back(range)
    return range == "year" and self.year_back or range == "month" and self.month_back or 0
end

-- The finished books, ever: see LuminaStats.finished (it goes over the library, so it is asked for once).
function GeneralStats:finished()
    return self:keep("finished", LuminaStats.finished)
end

-- The numbers of a range (see LuminaStats.general), with its pages, its books and how many were finished in it.
function GeneralStats:rangeData(range, back)
    return self:keep("general:" .. range .. ":" .. back, function()
        local d = LuminaStats.general(range, true, back) or LuminaStats.general(range, nil, back)
        if not d then return nil end
        if range == "year" then
            local totals = LuminaStats.yearTotals(back)
            if totals then d.pages, d.books = totals.pages, totals.books end
        else
            d.finished = LuminaStats.finishedIn(self:finished(), d.from, d.to)
        end
        return d
    end)
end

-- For Goals: the last 7 days and this year. (Not the ones above: the pages are not needed.)
function GeneralStats:goalData()
    return self:keep("goals", function()
        local week, year = LuminaStats.general("week", nil, 0), LuminaStats.general("year", nil, 0)
        return week and year and { week = week, year = year }
    end)
end

-- Everything ever read: { seconds, pages, days, books, first }; the best of it (LuminaStats.records); the authors read the most.
function GeneralStats:life() return self:keep("life", LuminaStats.lifetime) end
function GeneralStats:records() return self:keep("records", function() return LuminaStats.records(self:finished()) end) end
function GeneralStats:authors() return self:keep("authors", function() return LuminaStats.authors(3) end) end

-- How many books are finished, being read, on hold and not started; false when the
-- library cannot be read (or is empty).
local function countLibrary()
    local ok, res = pcall(function()
        local ok_lib, Library = pcall(require, "lumina.data.library")
        local Data = require("lumina.data.mybooks")
        local books = Data.getBooks()
        if (not books or #books == 0) and ok_lib and Library and Library.scan then
            pcall(Library.scan)
            books = Data.getBooks()
        end
        if not books or #books == 0 then return false end
        if Data.resolve then pcall(Data.resolve, books) end
        local c = { total = #books, finished = 0, reading = 0, onhold = 0, unread = 0 }
        for _i, b in ipairs(books) do
            local s = b.status or "unread"
            c[s] = (c[s] or 0) + 1
        end
        return c
    end)
    return (ok and res and res.total > 0) and res or false
end

-- The library by status, or nil. Counting it reads every book's file of progress.
function GeneralStats:library()
    return self:keep("library", function()
        local t = LuminaPerf.start()
        local count = countLibrary()
        LuminaPerf.log("stats library", t)
        return count
    end)
end

-- The file of each book of `list` ({ title, md5, seconds }), in the same order (nil for a book that
-- is not in the library any more). The library is searched by title, which costs nothing; the
-- md5 of the book's own file (as KOReader keeps it in its sidecar) tells apart two books with
-- the same title and finds the one whose title was edited since it was read.
local function bookFiles(list)
    local files = {}
    pcall(function()
        local Data = require("lumina.data.mybooks")
        local Library = require("lumina.data.library")
        local books = Data.getBooks()
        local by_title = {}
        for _i, b in ipairs(books) do
            local key = tostring(b.title or ""):lower()
            if key ~= "" then
                by_title[key] = by_title[key] or {}
                table.insert(by_title[key], b.file)
            end
        end
        local function md5Of(file)
            local ok, info = pcall(Library.getDocInfoCached, file)
            return ok and info and info.md5 or nil
        end
        local unmatched = {}
        for i, it in ipairs(list) do
            local cands = by_title[tostring(it.title or ""):lower()]
            if cands and #cands == 1 then
                files[i] = cands[1]
            elseif cands then
                for _j, f in ipairs(cands) do
                    if not files[i] and it.md5 and md5Of(f) == it.md5 then files[i] = f end
                end
                files[i] = files[i] or cands[1]
            else
                unmatched[#unmatched + 1] = i
            end
        end
        if #unmatched > 0 then
            local by_md5 = {}
            for _i, b in ipairs(books) do
                local m = md5Of(b.file)
                if m then by_md5[m] = b.file end
            end
            for _j, i in ipairs(unmatched) do
                local m = list[i].md5
                if m then files[i] = by_md5[m] end
            end
        end
    end)
    return files
end

-- Finds the file of every book of these lists, all in one go (a book is in several of them).
local function findFiles(lists)
    local all, seen = {}, {}
    local function keyOf(it) return tostring(it.title or "") .. "\0" .. tostring(it.md5 or "") end
    for _i, list in ipairs(lists) do
        for _j, it in ipairs(list) do
            local key = keyOf(it)
            if not seen[key] then
                all[#all + 1] = it
                seen[key] = #all
            end
        end
    end
    local files = #all > 0 and bookFiles(all) or {}
    for _i, list in ipairs(lists) do
        for _j, it in ipairs(list) do it.file = files[seen[keyOf(it)]] end
    end
end

-- The lists of `by` ({ [day or month] = { { title, seconds } } }) as one, each book with all its time, the longest first.
local function together(by)
    local entries, list = {}, {}
    for _key, items in pairs(by) do
        for _i, it in ipairs(items) do
            local key = tostring(it.title or "") .. "\0" .. tostring(it.md5 or "")
            local entry = entries[key]
            if not entry then
                entry = { title = it.title, authors = it.authors, md5 = it.md5, seconds = 0 }
                entries[key] = entry
                list[#list + 1] = entry
            end
            entry.seconds = entry.seconds + (it.seconds or 0)
        end
    end
    table.sort(list, function(a, b) return a.seconds > b.seconds end)
    return list
end

-- The books read the most in a range, with their files: { list = { { title, md5, seconds, file } }, by = the same for
-- each day of the week ("2026-12-07") or month of the year ("2026-12") }.
function GeneralStats:books(range, back)
    return self:keep("books:" .. range .. ":" .. back, function()
        local t = LuminaPerf.start()
        local list, by, pages
        if range == "week" then
            by = LuminaStats.weekBooksByDay(10)
            pages = LuminaStats.weekBookPages()
        elseif range == "year" then
            by = LuminaStats.yearBooksByMonth(10, back)
        else
            list = LuminaStats.topBooks(range, range == "all" and 6 or 10, back)
        end
        list = list or by and together(by)
        if not list then return nil end
        local lists = { list }
        for _key, items in pairs(by or {}) do lists[#lists + 1] = items end
        findFiles(lists)
        if pages then
            for _i, it in ipairs(list) do it.pages = pages.week[tostring(it.title or "")] end
            for day, items in pairs(by) do
                for _i, it in ipairs(items) do it.pages = pages.days[day] and pages.days[day][tostring(it.title or "")] end
            end
        end
        LuminaPerf.log("stats books " .. range, t)
        return { list = list, by = by }
    end)
end

-- What was read is kept for the next time the screen opens: { sig, at, cache, warm }.
local KEEP_S = 30 * 60   -- at most (a status changed outside Lumina leaves no trace in the signature)
local kept

-- Changes when what the cards show may have changed: another day, new reading, a book opened,
-- the library or the status of a book.
local function signature()
    local parts = { os.date("%Y-%m-%d"), tostring(LuminaStats.fingerprint()) }
    pcall(function() parts[3] = tostring(require("lumina.data.library").revision()) end)
    pcall(function()
        local last = require("readhistory").hist[1]
        parts[4] = last and (tostring(last.file) .. ":" .. tostring(last.time)) or "-"
    end)
    return table.concat(parts, "|")
end

-- self.cache: the numbers read; self.warm: the tabs that have all of theirs.
function GeneralStats:useKept(fresh)
    local sig = signature()
    if fresh or not kept or kept.sig ~= sig or os.time() - kept.at > KEEP_S then
        kept = { sig = sig, at = os.time(), cache = {}, warm = {} }
    end
    self.cache, self.warm = kept.cache, kept.warm
end

function GeneralStats:init()
    self.dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    self.tab = self.tab or "week"
    self.month_back, self.year_back = 0, 0
    self:useKept()
    -- available: nil until it is known whether there is any reading (it is known when the first page is read), false
    -- when there is no statistics file at all
    if not LuminaStats.exists() then self.available = false end
    -- the first time, the frame is painted at once and the page comes when it is read
    if self.available ~= false and self.warm[self.tab] then self.available = true end
    self.lazy = (self.available == nil)
    self:build()
    if Device:hasKeys() then
        self.key_events = { Close = { { Device.input.group.Back } } }
    end
    if Device:isTouchDevice() then
        self.ges_events = {
            TapStats = { GestureRange:new{ ges = "tap", range = self.dimen } },
            SwipeStats = { GestureRange:new{ ges = "swipe", range = self.dimen } },
        }
    end
end

-- ── The screen ──

local LABELS = {
    week = function() return _("Week") end, month = function() return _("Month") end, year = function() return _("Year") end,
    all = function() return _("All time") end, goals = function() return _("Goals") end,
}

-- The tab whose pill is black: the one that is being read when one was just tapped (self.going).
function GeneralStats:target() return self.going or self.tab end

-- The tabs: a soft pill with the chosen one in black. -> the pill, and the width and the height of a tab and the air round them
function GeneralStats:tabs(w)
    local h, inset = U(38), U(3)
    local tab_w, tab_h = math.floor((w - 2 * inset) / #TABS), h - 2 * inset
    local row = HorizontalGroup:new{ align = "center" }
    for i, id in ipairs(TABS) do
        local on = id == self:target()
        row[i] = FrameContainer:new{
            bordersize = 0, padding = 0, radius = math.floor(tab_h / 2), background = on and BLACK or SOFT,
            CenterContainer:new{
                dimen = Geom:new{ w = tab_w, h = tab_h },
                Kit.fit(LABELS[id](), { 16, 15, 14, 13 }, tab_w - U(8), { bold = on, color = on and WHITE or BLACK }),
            },
        }
    end
    return FrameContainer:new{ bordersize = 0, padding = inset, radius = math.floor(h / 2), background = SOFT, row }, tab_w, tab_h, inset
end

function GeneralStats:message(str, w)
    return TextBoxWidget:new{
        text = str, face = LuminaWidgets.secondaryFace(15), fgcolor = LuminaWidgets.subtitleColor(), width = w, alignment = "center",
    }
end

function GeneralStats:build()
    local old, t = self[1], LuminaPerf.start()
    local W, H = Screen:getWidth(), Screen:getHeight()
    self.dimen.w, self.dimen.h = W, H
    local w = math.min(W - 2 * U(30), U(W > H and MAX_W_WIDE or MAX_W))
    self.content_w = w
    local x, y = math.floor((W - w) / 2), U(32)
    local page = Canvas.of(W, H)

    -- the title, the refresh button and the close button
    local head_h, close, again, between = U(48), U(26), U(24), U(26)
    local title = Kit.titleLine(_("Statistics"), { 26, 24, 22 }, w - close - again - between - U(30))
    page:put(title, x, y + (head_h - title:getSize().h) / 2)
    page:put(LuminaWidgets.icon("close", close), x + w - close, y + (head_h - close) / 2)
    page:put(Kit.icon("refresh-cw", again), x + w - close - between - again, y + (head_h - again) / 2)
    self.close_rect = Geom:new{ x = x + w - close - U(24), y = y, w = close + U(24) + x, h = head_h }
    local again_x = x + w - close - between - again - U(12)
    self.refresh_rect = Geom:new{ x = again_x, y = y, w = self.close_rect.x - again_x, h = head_h }
    y = y + head_h

    self.tab_rects, self.tabs_at = {}, nil
    StatsCards.forget(self)
    if self.available ~= false then
        y = y + U(6)
        local pill, tab_w, tab_h, inset = self:tabs(w)
        page:put(pill, x, y)
        tab_h = tab_h + 2 * inset
        self.tabs_at = { page = page, index = #page, rect = Geom:new{ x = x, y = y, w = w, h = tab_h } }
        for i, id in ipairs(TABS) do
            self.tab_rects[id] = Geom:new{ x = x + inset + (i - 1) * tab_w, y = y, w = tab_w, h = tab_h }
        end
        y = y + tab_h
    end
    self.body_y = y + U(4)     -- what changes with the tab is under this line (see redraw)
    y = y + U(16)
    local h = math.min(H - U(18) - y, U(MAX_H))
    if self.available == false then
        local msg = self:message(_("There are no reading statistics yet. Read a little with KOReader's Reading statistics turned on and they will show here."), w - U(40))
        page:put(msg, x + U(20), y + h / 3)
    elseif not self.lazy then
        local ok, body = pcall(StatsCards.build, self, w, h, x, y)
        if not ok then
            logger.warn("Lumina: the statistics of", self.tab, "failed:", tostring(body))
            StatsCards.forget(self)
            body = self:message(_("Nothing to show yet."), w)
        end
        page:put(body, x, y)
    end

    self[1] = FrameContainer:new{ width = W, height = H, bordersize = 0, padding = 0, background = WHITE, page }
    if old then pcall(function() old:free() end) end
    LuminaPerf.log("stats screen " .. self.tab .. (self.lazy and " (frame)" or ""), t)
end

-- Sends the tabs to the panel when the chosen one is not the one that was there.
function GeneralStats:refreshTabs()
    local before = self.shown
    self.shown = self:target()
    if before ~= self.shown and self.tabs_at then UIManager:setDirty(self, "ui", self.tabs_at.rect) end
end

-- Draws the page again and sends to the panel only what changed: when it is the same tab as before, the parts (zones)
-- whose key or place is another; with another tab, all that is under the tabs; the whole screen when its shape changed.
function GeneralStats:redraw()
    local w, h, had_tabs, tab = self.dimen.w, self.dimen.h, self.tabs_at ~= nil, self.shown
    local before = self.zones
    self:build()
    if w ~= self.dimen.w or h ~= self.dimen.h or had_tabs ~= (self.tabs_at ~= nil) then
        self.shown = self:target()
        UIManager:setDirty(self, "ui")
        return
    end
    self:refreshTabs()
    local changed = tab == self.shown and StatsCards.changed(before, self.zones) or nil
    for _i, rect in ipairs(changed or { Geom:new{ x = 0, y = self.body_y, w = w, h = h - self.body_y } }) do
        UIManager:setDirty(self, "ui", rect)
    end
end

-- Draws only the tabs again, over the page that is there.
function GeneralStats:redrawTabs()
    local at = self.tabs_at
    if at then
        local old = at.page[at.index]
        local pill = self:tabs(self.content_w)
        pill.overlap_offset = old.overlap_offset
        at.page[at.index] = pill
        pcall(function() old:free() end)
    end
    self:refreshTabs()
end

-- What has to be read before a tab can be drawn, one slow thing in each step.
function GeneralStats:loadSteps(tab)
    if tab == "goals" then
        return { function() self:goalData() end, function() self:finished() end, function() self:rangeData("month", 0) end }
    elseif tab == "all" then
        return {
            function() self:life() end, function() self:library() end, function() self:records() end,
            function() self:books("all", 0) end, function() self:authors() end,
        }
    end
    local back = self:back(tab)
    return { function() self:finished() end, function() self:rangeData(tab, back) end, function() self:books(tab, back) end }
end

-- Reads what a tab needs, once what was just drawn is on the screen, and then draws it. Asking for another tab (or
-- closing the screen) drops the steps that were left.
function GeneralStats:load(tab, before)
    self.load_token = (self.load_token or 0) + 1
    local token = self.load_token
    local steps = self:loadSteps(tab)
    table.insert(steps, 1, function()
        if before then before() end
        if self.available == nil then self.available = LuminaStats.hasData() end
    end)
    local t, i = LuminaPerf.start(), 0
    local function step()
        if self.closed or token ~= self.load_token then return end
        i = i + 1
        if steps[i] and self.available ~= false then
            local ok, err = pcall(steps[i])
            if not ok then logger.warn("Lumina: reading the statistics of", tab, "failed:", tostring(err)) end
            return later(step)
        end
        LuminaPerf.log("stats read " .. tab, t)
        if self.available ~= false then self.warm[tab] = true end
        self:open(tab)
    end
    later(step)
end

-- Draws a tab that has all it needs.
function GeneralStats:open(tab)
    self.load_token = (self.load_token or 0) + 1
    self.lazy, self.going, self.refreshing, self.tab = false, nil, nil, tab
    self.sel, self.shelf_page = nil, 1
    self:redraw()
end

-- Goes to a tab: at once when its numbers are known. When they are not, its pill is marked and what is on the screen
-- stays until the new page can be drawn.
function GeneralStats:setTab(tab)
    if tab == self:target() or self.refreshing then return end
    if tab == self.tab and not self.lazy then
        -- back to the tab whose page is still there: only the pills change
        self.load_token = (self.load_token or 0) + 1
        self.going = nil
        return self:redrawTabs()
    end
    if self.warm[tab] or self.available == false then return self:open(tab) end
    self.going = tab ~= self.tab and tab or nil
    self:redrawTabs()
    self:load(tab)
end

-- The refresh button: only when the person asks. Writes what the statistics plugin has not saved yet (the book being
-- read), forgets every number kept (here, in LuminaStats and in the library count) and reads it all again. The page
-- goes away meanwhile, so it shows that the tap was taken.
function GeneralStats:refresh()
    if self.refreshing then return end
    self.tab, self.going = self:target(), nil
    self.refreshing, self.lazy = true, true
    self:redraw()
    self:load(self.tab, function()
        LuminaStats.refresh()
        pcall(function() require("lumina.data.library").invalidate() end)
        self:useKept(true)
        self.available = nil
        if not LuminaStats.exists() then self.available = false end
    end)
end

-- Asks for a number (the goal typed by hand) in the plugin's own text prompt, with its keyboard, and calls
-- on_set with it when it is between min and max (Save stays grey until it is).
function GeneralStats:askGoal(title, current, min, max, on_set)
    require("lumina.ui.rename_prompt").show{
        title = title,
        text = tostring(current),
        validate = function(str)
            local n = str:match("^%d+$") and tonumber(str)
            if not n or n < min or n > max then
                return string.format(_("Enter a number from %d to %d."), min, max)
            end
        end,
        on_save = function(str)
            local n = tonumber(str)
            if n then on_set(math.floor(n)) end
        end,
    }
end

-- The sheet that changes a goal: kind is "day" (minutes a day) or "books" (books in the year). A few
-- usual values and "Other...", which asks for the number; a value typed before is listed too.
function GeneralStats:pickGoal(kind)
    local key, values, title, default, fmt, min, max, ask_title
    if kind == "day" then
        key, values, title, default = "goal_daily_min", { 5, 10, 15, 20, 30, 45, 60, 90 }, _("Daily goal"), 30
        min, max, ask_title = 1, 720, _("Daily goal (minutes)")
        fmt = function(n) return string.format(_("%d min"), n) end
    else
        key, values, title, default = "goal_year_books", { 1, 3, 6, 12, 18, 24, 36, 52 }, _("Yearly goal"), 12
        min, max, ask_title = 1, 365, _("Yearly goal (books)")
        fmt = function(n) return n == 1 and _("1 book") or string.format(_("%d books"), n) end
    end
    local current = tonumber(LuminaPrefs.get(key)) or default
    local known = false
    for _i, n in ipairs(values) do if n == current then known = true end end
    if not known then
        values[#values + 1] = current
        table.sort(values)
    end
    local options = {}
    for _i, n in ipairs(values) do options[#options + 1] = { id = n, label = fmt(n) } end
    options[#options + 1] = { id = "custom", label = _("Other…") }
    pcall(function()
        require("lumina.ui.option_sheet").show{
            title = title,
            rows = { {
                options = options, selected = current, close = true,
                on_pick = function(id)
                    if id == "custom" then
                        -- after the sheet has closed
                        UIManager:nextTick(function()
                            self:askGoal(ask_title, current, min, max, function(n)
                                LuminaPrefs.set(key, n)
                                self:redraw()
                            end)
                        end)
                    elseif id then
                        LuminaPrefs.set(key, id)
                        self:redraw()
                    end
                end,
            } },
        }
    end)
end

-- ── Taps ──

local function inside(r, pos)
    return r and pos.x >= r.x and pos.x < r.x + r.w and pos.y >= r.y and pos.y < r.y + r.h
end

function GeneralStats:onTapStats(_ev, ges)
    local pos = ges.pos
    if inside(self.close_rect, pos) then return self:dismiss() end
    if inside(self.refresh_rect, pos) then
        self:refresh()
        return true
    end
    for id, rect in pairs(self.tab_rects) do
        if inside(rect, pos) then
            self:setTab(id)
            return true
        end
    end
    if inside(self.goal_day_rect, pos) then
        self:pickGoal("day")
    elseif inside(self.goal_books_rect, pos) then
        self:pickGoal("books")
    elseif inside(self.review_rect, pos) then
        require("lumina.ui.year_review").show(self.year_back)
    elseif inside(self.prev_rect, pos) then
        self:move(1)
    elseif inside(self.next_rect, pos) then
        self:move(-1)
    else
        for i, rect in pairs(self.marks) do
            if inside(rect, pos) then
                self.sel = self.sel ~= i and i or nil
                self:redraw()
                break
            end
        end
    end
    return true
end

-- The month or the year before (1) or after (-1).
function GeneralStats:move(by)
    local key = self.tab .. "_back"
    self[key], self.sel = math.max(0, self[key] + by), nil
    self:redraw()
end

-- A sideways swipe turns the page of the finished books of Goals, when they do not all fit.
function GeneralStats:onSwipeStats(_ev, ges)
    local by = ges.direction == "west" and 1 or ges.direction == "east" and -1
    local s = self.shelf
    if by and s and inside(s.rect, ges.pos) and s.page + by >= 1 and s.page + by <= s.pages then
        self.shelf_page = s.page + by
        self:redraw()
    end
    return true
end

function GeneralStats:onSetDimensions() self:redraw() end
function GeneralStats:onScreenResize() self:redraw() end
function GeneralStats:onClose() return self:dismiss() end

function GeneralStats:dismiss()
    self.closed = true
    UIManager:close(self, "ui")
    return true
end

function Module.show(opts)
    local screen = GeneralStats:new{ tab = opts and (opts.goals and "goals" or opts.range) or nil }
    screen.shown = screen:target()
    UIManager:show(screen, "ui")
    if screen.lazy then screen:load(screen.tab) end
    return screen
end

return Module
