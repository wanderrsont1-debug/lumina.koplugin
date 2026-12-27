-- lumina/ui/book_online.lua — Lumina
-- What the internet says about a book (Open Library, Apple Books, Google Books: see data/online_meta.lua): for all its data at
-- once ("Complete from the internet", in Edit) or for the field that is being written ("Search online", over the keyboard).
-- The sources are asked once and the answer is kept, so going from one to the other shows its list with no new request.
-- What is here are methods of the window of the book (book_details.lua): self is the window.
--
--   self:openOnline(back)        asks, and opens the page of what was found; `back` is the page it returns to
--   self:buildOnline()           that page: what is missing in the book, ready to be used, and what it says otherwise, that
--                                is only used when it is ticked. Nothing changes until "Use" is tapped
--   self:searchOnline(st, f)     for the field f, in the editor st: a list to pick from
--   self:stopOnline()            a tap while it asks: true when it was that

local UIManager     = require("ui/uimanager")
local logger        = require("logger")
local _             = require("lumina.i18n")
local BookFacts     = require("lumina.data.book_facts")
local BookKit       = require("lumina.ui.book_kit")
local EditorText    = require("lumina.ui.editor_text")
local Fields        = require("lumina.ui.book_fields")
local ListPicker    = require("lumina.ui.list_picker")
local LuminaWidgets = require("lumina.ui.widgets")
local Metadata      = require("lumina.data.metadata")
local Names         = require("lumina.data.names")
local OnlineMeta    = require("lumina.data.online_meta")
local Toast         = require("lumina.ui.toast")

local U, floor, max, min = BookKit.U, math.floor, math.max, math.min
local trim, ulen = EditorText.trim, EditorText.ulen
local DOT = "  \u{00B7}  "
local SEVERAL = { authors = true, keywords = true }      -- more than one of what was found can be taken
local KEYS = { "title", "authors", "series", "keywords", "description", "language", "publisher", "year", "isbn", "pages" }

local Online = {}

-- Seconds, with decimals when the socket library has them.
local function clock()
    local ok, socket = pcall(require, "socket")
    return ok and socket and socket.gettime and socket.gettime() or os.time()
end

-- ── Asking ──

-- The book as the sources are asked about it: what its data say now.
function Online:onlineBook()
    local isbn = self:metaValue("isbn") or require("lumina.data.cover_online").isbnFrom(self.meta.props.identifiers)
    isbn = isbn and isbn:gsub("[%s%-]", "") or ""
    local author = self:metaValue("authors")
    return {
        file = self.file, title = self:metaValue("title"), author = author and author:match("([^\n]+)"),
        isbn = isbn ~= "" and isbn or nil, language = self:metaValue("language"),
    }
end

-- done(book, data) runs when there is an answer; wanted() tells whether anybody still waits for it. It goes in steps, one
-- request each, so that the screen keeps answering between them and a tap stops it.
function Online:askOnline(wanted, done)
    if self.online_busy then return end
    local book = self:onlineBook()
    if not book.title and not book.isbn then
        Toast.error(_("The book needs a title to search online."))
        return
    end
    local kept = OnlineMeta.cached(book)
    if kept then return done(book, kept) end

    local function run()
        if self.closed or self.online_busy or not wanted() then return end
        self.online_busy, self.online_cancel, self.online_started = true, false, clock()
        local working
        local function progress(name)
            Toast.dismiss(working)
            working = Toast.working(string.format(_("Asking %s…"), name) .. "\n" .. _("Tap to cancel"), { timeout = 120 })
        end
        local co = coroutine.create(function() return OnlineMeta.collect(book, progress) end)
        -- (taps made while it worked are still on their way: for a moment after the end they do not count)
        local function stop()
            Toast.dismiss(working)
            self.online_busy, self.online_settle = false, true
            UIManager:scheduleIn(0.7, function() self.online_settle = false end)
        end
        local function finish(data, err)
            stop()
            if self.closed or not wanted() then return end
            local message = _("The search failed. Check the connection and try again.")
            if err or not data then
                logger.warn("Lumina: the online search failed:", tostring(err))
                return Toast.error(message)
            end
            if (data.answered or 0) == 0 then      -- (nobody answered: it is not kept, the next tap asks again)
                local failed = OnlineMeta.failedLine(data)
                if failed ~= "" then message = message .. "\n" .. string.format(_("Failed: %s"), failed) end
                return Toast.show(message, { timeout = 7 })
            end
            OnlineMeta.store(book, data)
            done(book, data)
        end
        local function tick()
            if self.closed or not wanted() then
                Toast.dismiss(working)
                self.online_busy = false
                return
            end
            if self.online_cancel then return stop() end
            local ok, a = coroutine.resume(co)
            if not ok then return finish(nil, a) end
            if coroutine.status(co) == "dead" then return finish(a) end
            UIManager:scheduleIn(0.05, tick)
        end
        tick()
    end

    local ok, NetworkMgr = pcall(require, "ui/network/manager")
    -- (runWhenOnline drops `run`, and says nothing, when there is Wi-Fi but no internet)
    if ok and NetworkMgr and NetworkMgr.runWhenConnected then NetworkMgr:runWhenConnected(run) else run() end
end

-- The tap that started it, or its double, does not stop it.
function Online:stopOnline()
    if self.online_busy then
        if clock() - (self.online_started or 0) >= 1 then self.online_cancel = true end
        return true
    end
    return self.online_settle == true
end

local function saidFailed(data)
    local failed = OnlineMeta.failedLine(data)
    if failed == "" or data.failed_shown then return end
    data.failed_shown = true
    Toast.show(string.format(_("Some sources failed: %s"), failed), { timeout = 6 })
end

local function oneLine(key, value)
    if key == "language" then return Metadata.languageName(value) end
    if key == "authors" or key == "keywords" then value = value:gsub("%s*\n%s*", ", ") end
    return (value:gsub("%s+", " "))
end

-- A list of what was found for a field. on_pick gets the ones that were ticked.
local function pickFrom(o)
    local several, want = SEVERAL[o.key], {}
    for _i, value in ipairs(o.picked or {}) do want[value] = true end
    local function count()
        local n = 0
        for _k, on in pairs(want) do if on then n = n + 1 end end
        return n
    end
    ListPicker.show{
        title = o.label, action_label = several and o.add or _("Use"), subtitle = _("Found online") .. (o.title and DOT .. o.title or ""),
        rows = function()
            local rows = {}
            for _i, item in ipairs(o.items) do
                local sub = OnlineMeta.sourcesLine(item)
                if o.key == "description" then sub = sub .. DOT .. string.format(_("%d characters"), ulen(item.value)) end
                local short, cut = EditorText.cut(oneLine(o.key, item.value), 90)
                rows[#rows + 1] = {
                    id = item.value, icon = "book-open-text", text = cut and short .. "…" or short, sub = sub,
                    marker = "tick", selected = want[item.value] == true,
                }
            end
            if o.again then rows[#rows + 1] = { id = "__again", icon = "refresh-cw", text = _("Search again"), marker = "chevron" } end
            return rows
        end,
        count = several and count or nil,
        can_finish = function() return count() > 0 end,
        on_tap = function(row, picker)
            if row.id == "__again" then
                picker:dismiss()
                return o.again()
            end
            if several then want[row.id] = not want[row.id] else want = { [row.id] = true } end
            picker:reload()
        end,
        on_finish = function()
            local picked = {}
            for _i, item in ipairs(o.items) do if want[item.value] then picked[#picked + 1] = item.value end end
            if #picked > 0 then o.on_pick(picked) end
        end,
    }
end

-- ── For the field that is being written ──

function Online:searchOnline(st, f)
    self:askOnline(function() return self.editor == st end, function(book, data)
        local items = OnlineMeta.values(data, f.key)
        if #items == 0 then
            local message, failed = string.format(_("Nothing found online for %s."), f.label), OnlineMeta.failedLine(data)
            if failed ~= "" then message = message .. "\n" .. string.format(_("Failed: %s"), failed) end
            return Toast.show(message, { timeout = 6 })
        end
        pickFrom{
            key = f.key, label = f.label, title = book.title, items = items, add = _("Add"),
            again = function()
                OnlineMeta.forget(book)
                UIManager:nextTick(function() self:searchOnline(st, f) end)
            end,
            on_pick = function(picked)
                if self.closed or self.editor ~= st then return end
                self:applyOnline(st, f, picked)
                self:refresh(self:editorRegion())
            end,
        }
        saidFailed(data)
    end)
end

-- What the editor does with the values that were picked.
function Online:applyOnline(st, f, picked)
    if f.key == "authors" then      -- after the ones already written, none twice
        local have, value = {}, (st.value:gsub("%s+$", ""))
        for line in (st.value .. "\n"):gmatch("(.-)\n") do have[Names.lower(trim(line))] = true end
        for _i, name in ipairs(picked) do
            local joined = value .. (value == "" and "" or "\n") .. name
            if not have[Names.lower(name)] and ulen(joined) <= st.max then
                value, have[Names.lower(name)] = joined, true
            end
        end
        st.value, st.pos = value, #value
    elseif st.chips then            -- what was being typed becomes a pill, then every pick
        EditorText.commitChip(st)
        for _i, word in ipairs(picked) do
            st.value = word
            EditorText.commitChip(st)
        end
    else
        st.value = EditorText.cut(f.key == "language" and Metadata.languageName(picked[1]) or picked[1], st.max)
        st.pos = #st.value
    end
end

-- ── For all of them ──

function Online:openOnline(back)
    if not self.meta then self:loadMeta() end
    local view = self.view
    self:askOnline(function() return self.view == view end, function(book, data)
        local current = {}
        for _i, key in ipairs(KEYS) do current[key] = self:metaValue(key) end
        current.description = BookFacts.plain(current.description)
        local missing, different = OnlineMeta.compare(data, current, KEYS)
        -- The pages that were never written down are the ones KOReader counted: they are not missing.
        for i = #missing, 1, -1 do
            local e = missing[i]
            local counted = e.key == "pages" and self:getFacts().pages
            if counted then
                table.remove(missing, i)
                e.on, e.now = false, tostring(counted)
                different[#different + 1] = e
            end
        end
        if #missing + #different == 0 then
            Toast.show(_("Nothing new was found: the book has it all already."), { timeout = 5 })
            return saidFailed(data)
        end
        self.found = { book = book, missing = missing, different = different, data = data }
        self.found_page, self.found_back = 1, back or view
        self.view = "online"
        self:refresh()
        saidFailed(data)
    end)
end

function Online:closeOnline()
    self.view, self.found = self.found_back or "edit", nil
    self:refresh()
end

local function countOn(found)
    local n = 0
    for _i, list in ipairs({ found.missing, found.different }) do for _j, e in ipairs(list) do if e.on then n = n + 1 end end end
    return n
end

local function valueOf(e)
    local out = {}
    for i, value in ipairs(e.picked) do out[i] = oneLine(e.key, value) end
    return table.concat(out, ", ")
end

function Online:useOnline()
    local values, n = {}, 0
    for _i, list in ipairs({ self.found.missing, self.found.different }) do
        for _j, e in ipairs(list) do
            if e.on then
                local value = table.concat(e.picked, e.key == "authors" and "\n" or ", ")
                for _k, f in ipairs(Fields.LIST) do if f.key == e.key then value = EditorText.cut(value, f.max) end end
                values[e.key], n = value, n + 1
            end
        end
    end
    if n == 0 then return end
    if not Metadata.setMany(self.file, values, self.meta.props) then
        Toast.error(_("The metadata could not be saved."))
        return
    end
    self:metaSaved()
    self:closeOnline()
    Toast.show(n == 1 and _("1 field filled in.") or string.format(_("%d fields filled in."), n))
end

local ROW = 62

-- The rows of each page, with the names of the two groups among them: { heading } or { entry }.
local function pagesOf(found, room)
    local pages, page, left = {}, {}, room
    local function add(item, h)
        if h > left and #page > 0 then
            pages[#pages + 1] = page
            page, left = {}, room
        end
        page[#page + 1] = item
        left = left - h
    end
    for _i, group in ipairs({ { _("Missing in this book"), found.missing }, { _("Not what the book says"), found.different } }) do
        for i, e in ipairs(group[2]) do
            if i == 1 then
                if left < U(ROW + 42) and #page > 0 then left = 0 end      -- (its name is never alone at the foot of a page)
                add({ heading = group[1] }, U(42))
            end
            add({ entry = e }, U(ROW))
        end
    end
    pages[#pages + 1] = page
    return pages
end

function Online:buildOnline()
    local p, found = BookKit.page(), self.found
    local y, h, n = U(p.wide and 14 or 22), U(46), countOn(found)
    local cancel = p:lead(BookKit.text(_("Cancel"), 17), p.x, y, h)
    p:spot("back", 0, 0, p.x + cancel + U(20), y + h, function() self:closeOnline() end)
    local text = n > 0 and string.format(_("Use %d"), n) or _("Use")
    local label = BookKit.text(text, 16, { bold = true })
    local w = label:getSize().w + U(38)
    label:free()
    p:button{ name = "use", x = p.right - w, y = y + U(3), w = w, h = h - U(6), text = text, dark = true, off = n == 0, action = function() self:useOnline() end }
    p:zone("use", p.right - w, y, w, h, n)
    p:middle(LuminaWidgets.fitText(_("Found data"), { 21, 19, 17, 16 }, p.w - 2 * (max(w, cancel) + U(12)), { title = true, bold = true }), p.x, y, p.w, h)
    y = y + h
    local names, seen = {}, {}
    for _i, list in ipairs({ found.missing, found.different }) do
        for _j, e in ipairs(list) do
            for _k, item in ipairs(e.items) do
                for _l, source in ipairs(item.sources) do
                    if not seen[source] then
                        seen[source], names[#names + 1] = true, source
                    end
                end
            end
        end
    end
    p:middle(BookKit.quiet(table.concat(names, DOT), 14, p.w), p.x, y, p.w, U(20))
    y = y + U(p.wide and 26 or 34)

    local foot = p.H - U(p.wide and 44 or 58)
    local pages = pagesOf(found, foot - y)
    if #pages > 1 then pages = pagesOf(found, foot - U(48) - y) end
    self.found_pages = #pages
    self.found_page = max(1, min(#pages, self.found_page or 1))
    local list = pages[self.found_page]
    for n_page, item in ipairs(list) do
        if item.heading then
            if n_page > 1 then y = y + U(16) end
            y = p:heading(item.heading, y)
        else
            local e = item.entry
            if n_page == 1 or list[n_page - 1].heading then      -- (one block for all the ones that follow)
                local last = n_page
                while list[last + 1] and list[last + 1].entry do last = last + 1 end
                p:box(p.x, y, p.w, (last - n_page + 1) * U(ROW))
            else
                p:line(p.x + U(16), y, p.w - U(32))
            end
            local right = p.right - U(16)
            local tick = p:tail(BookKit.icon(e.on and "square-check" or "square", 24), right, y, U(ROW))
            local tick_x = right - tick
            right = tick_x - U(16)
            p:spot("tick:" .. e.key, p.x, y, p.w, U(ROW), function()
                e.on = not e.on
                self:refresh()
            end)
            if #e.items > 1 then
                local more = BookKit.text(string.format(_("%d options"), #e.items), 13)
                local mw = more:getSize().w + U(24)
                p:box(right - mw, y + U(ROW) / 2 - U(15), mw, U(30), 0xFF, U(15))
                p:middle(more, right - mw, y, mw, U(ROW))
                p:spot("options:" .. e.key, right - mw - U(8), y, mw + U(16), U(ROW), function() self:pickFound(e) end)
                right = right - mw - U(12)
            end
            local name = Fields.fieldLabel(e.key)
            if e.now then name = name .. DOT .. string.format(_("now: %s"), oneLine(e.key, e.now)) end
            p:put(BookKit.quiet(name, 13, right - p.x - U(16)), p.x + U(16), y + U(9))
            p:put(BookKit.text(valueOf(e), 17, { max_w = right - p.x - U(16) }), p.x + U(16), y + U(27))
            p:zone("row:" .. e.key, p.x, y, p.w, U(ROW), tostring(e.on) .. valueOf(e))
            y = y + U(ROW)
        end
    end
    if #pages > 1 then
        require("lumina.ui.book_page").pager(p, self.found_page, #pages, function(step) self:stepFound(step) end, foot - U(44))
    end
    p:put(LuminaWidgets.fitText(_("What is right already is not here. Nothing changes until you tap Use."), { 14, 13, 12 }, p.w, { fgcolor = BookKit.QUIET }), p.x, foot + U(8))
    p:zone("page", 0, 0, 1, 1, self.found_page)
    return p:done(), p
end

function Online:stepFound(step)
    local page = max(1, min(self.found_pages or 1, (self.found_page or 1) + step))
    if page == self.found_page then return end
    self.found_page = page
    self:refresh(self.dimen)
end

-- Another one of what was found for a field (or several, for the authors and the genres).
function Online:pickFound(e)
    pickFrom{
        key = e.key, label = Fields.fieldLabel(e.key), title = self.found.book.title, items = e.items, picked = e.picked, add = _("Use"),
        on_pick = function(picked)
            if self.closed or self.view ~= "online" then return end
            e.picked, e.on = picked, true
            self:refresh()
        end,
    }
end

return Online
