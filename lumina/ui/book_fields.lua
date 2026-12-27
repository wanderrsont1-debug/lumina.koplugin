-- lumina/ui/book_fields.lua — Lumina
-- The data of a book that can be corrected: its fields, what each one says now, and saving them. What is here are methods of
-- the window of the book (book_details.lua): self is the window.
--
--   self:loadMeta()            reads them (self.meta); self:metaValue(key): what the book says now, as text, or nil
--   self:editField(key)        one of them in the editor (book_editor.lua). The series goes with its volume
--   self:metaSaved(restored)   after a change: KOReader reads the book again, and so does the window
--   self:corrected()           -> whether something is corrected, and whether it can be written into the book
--   self:writeMetaToBook(), self:restoreAllMeta()      both ask first
--   Fields.LIST, Fields.fieldLabel(key)
--
-- The corrections are kept in the sidecar of the book, where KOReader's own Book information keeps them (see
-- data/metadata.lua): the file of the book is only touched by "Write to book", which puts them into the EPUB as Calibre does.

local logger        = require("logger")
local _             = require("lumina.i18n")
local BookFacts     = require("lumina.data.book_facts")
local EditorText    = require("lumina.ui.editor_text")
local Metadata      = require("lumina.data.metadata")
local Names         = require("lumina.data.names")
local Toast         = require("lumina.ui.toast")

local trim = EditorText.trim

-- `more`: they are not in what KOReader knows of a book: they come from the EPUB itself (extraOriginals).
local LIST = {
    { key = "title",        label = _("Title"),     max = 300 },
    { key = "authors",      label = _("Author"),    max = 600, multiline = true, placeholder = _("One author per line") },
    { key = "series",       label = _("Book series"), max = 200, placeholder = _("Name of the series") },
    { key = "series_index", label = _("Volume"),    max = 10 },
    { key = "language",     label = _("Language"),  max = 20 },
    { key = "keywords",     label = _("Genres"),    max = 500, chips = true, placeholder = _("Type a genre") },
    { key = "description",  label = _("Synopsis"),  max = 4000, multiline = true },
    { key = "publisher",    label = _("Publisher"), max = 200, more = true },
    { key = "year",         label = _("Year"),      max = 4,   more = true, placeholder = _("Four digits, like 2019") },
    { key = "isbn",         label = _("ISBN"),      max = 20,  more = true, placeholder = _("10 or 13 digits") },
    -- the EPUB has no place for the pages of the edition (no_write): they stay in Lumina
    { key = "pages",        label = _("Pages"),     max = 5,   more = true, no_write = true, placeholder = _("Pages of the edition, like 496") },
}
local BY_KEY = {}
for _i, f in ipairs(LIST) do BY_KEY[f.key] = f end

local Fields = { LIST = LIST }

function Fields.fieldLabel(key) return BY_KEY[key] and BY_KEY[key].label or _("Cover") end

-- What is read from the book (and the corrections over it), kept while the window is open.
function Fields:loadMeta()
    self.meta = {
        props = (BookFacts.props(self.file)),
        custom = Metadata.custom(self.file),
        originals = Metadata.originals(self.file),
        cover_custom = Metadata.customCover(self.file) ~= nil,
    }
    self.meta_restored = self.meta_restored or {}
end

-- What the book itself says about its publisher, year and ISBN: read from the
-- EPUB (see Metadata.extraOriginals); for the ISBN the identifiers KOReader
-- reads count too, which also covers books that are not EPUBs.
function Fields:extraOriginals()
    if not self.meta then return {} end
    if not self.meta.extra then
        local info = Metadata.extraOriginals(self.file)
        local out = { publisher = info.publisher, year = info.year, isbn = info.isbn }
        if not out.isbn then
            local ok, isbn = pcall(function()
                return require("lumina.data.cover_online").isbnFrom(self.meta.props.identifiers)
            end)
            if ok then out.isbn = isbn end
        end
        self.meta.extra = out
    end
    return self.meta.extra
end

-- A field's value as text, or nil when the book has none. The corrected value
-- wins; a field restored a moment ago shows the book's own value even if the
-- cover browser has not read the book again yet.
function Fields:metaValue(key)
    local m = self.meta
    local v = m.custom[key]
    if v == nil then v = self.meta_restored[key] end
    if v == nil and BY_KEY[key].more then
        v = self:extraOriginals()[key]
    elseif v == nil then
        v = m.props[key]
    end
    if v == nil then return nil end
    if type(v) == "number" then v = string.format("%g", v) end
    v = tostring(v)
    return v ~= "" and v or nil
end

-- All of them in one text, to know whether anything is not the same.
function Fields:allValues()
    local out = {}
    for i, f in ipairs(LIST) do out[i] = self:metaValue(f.key) or "" end
    return table.concat(out, "\n")
end

-- A change was saved: KOReader's cover browser reads the book again, the
-- screen below shows it when this page closes, and this one is drawn again.
function Fields:metaSaved(restored)
    local publisher_before = self.meta and self.meta.custom and self.meta.custom.publisher
    local pages_before = self.meta and self.meta.custom and self.meta.custom.pages
    if restored and self.meta then
        if type(restored) == "string" then restored = { restored } end
        for _i, key in ipairs(restored) do
            self.meta_restored[key] = self.meta.originals[key]
        end
    end
    Metadata.invalidate(self.file)
    self.meta_changed = true
    self.changed = true
    self:loadMeta()
    self:forgetFacts()
    if self.meta.custom.publisher ~= publisher_before then
        pcall(function() require("lumina.data.publishers").update(self.file) end)
    end
    if self.meta.custom.pages ~= pages_before then
        local ok, err = pcall(function() self:applyStablePages() end)
        if not ok then logger.warn("Lumina: stable pages after Pages changed failed:", tostring(err)) end
    end
end

function Fields:corrected()
    local any, writable = self.meta.cover_custom, self.meta.cover_custom
    for _i, f in ipairs(LIST) do
        if self.meta.custom[f.key] ~= nil then
            any = true
            if not f.no_write then writable = true end
        end
    end
    return any, writable and Metadata.isEpub(self.file)
end

-- ── One field in the editor ──

-- What the library has already for a field, to pick from: { { name, text, count } }, and what the list is called.
local function known(key)
    if key == "series" then return Metadata.knownSeries(), _("Series in your library") end
    if key == "language" then      -- (written and picked by their names; what is kept is the code: see checked)
        local list = Metadata.knownLanguages()
        for _i, e in ipairs(list) do e.name = e.text end
        return list, _("Languages")
    end
    if key == "keywords" then return Metadata.knownKeywords(), _("In your library") end
    if key == "authors" then return Metadata.knownAuthors(), _("Authors in your library") end
    if key == "publisher" then
        -- the cover browser does not keep publishers: they come from the EPUBs
        -- themselves, read in the background (see lumina/data/publishers.lua)
        local Publishers = require("lumina.data.publishers")
        Publishers.ensureScan()
        return Publishers.known(), _("Publishers in your library")
    end
end

-- The ones of `list` that are not among `written`.
local function without(list, written)
    local have, out = {}, {}
    for _i, name in ipairs(written) do have[Names.lower(trim(name))] = true end
    for _i, e in ipairs(list) do if not have[Names.lower(e.name)] then out[#out + 1] = e end end
    return out
end

local function linesOf(text)
    local out = {}
    for line in (text .. "\n"):gmatch("(.-)\n") do out[#out + 1] = line end
    return out
end

-- What to pick from while writing: untouched text shows everything, typing narrows the list, and what is written already
-- is not offered again.
local function suggester(key, list, current)
    local untouched = trim(current or "")
    if key == "authors" then
        return function(_query, st)
            local query = EditorText.lineAtCaret(st)
            if trim(st.value) == untouched then query = "" end
            return without(Metadata.matchList(list, query), linesOf(st.value))
        end
    end
    if key == "keywords" then
        return function(query, st) return without(Metadata.matchList(list, query), st.chips) end
    end
    return function(query)
        if trim(query) == untouched then query = "" end
        -- (the publishers are still being read while the editor is open)
        if key == "publisher" then list = require("lumina.data.publishers").known() end
        return Metadata.matchList(list, query)
    end
end

-- An author goes on a line of its own: the one being typed becomes the one that was picked, and with the others untouched it
-- is added after them.
local function pickAuthor(st, name)
    local line, from, to = EditorText.lineAtCaret(st)
    local typed = Names.lower(trim(line))
    if typed == "" or Names.lower(name):find(typed, 1, true) then
        st.value = st.value:sub(1, from - 1) .. name .. st.value:sub(to + 1)
        st.pos = from - 1 + #name
    else
        st.value = st.value .. ((st.value == "") and "" or "\n") .. name
        st.pos = #st.value
    end
end

-- How many books the series that is written has (counted once for each name).
local function seriesHint(file, had_none)
    local counted = {}
    return function(st)
        local name = trim(st.value)
        if name == "" then return had_none and _("This book is not in a series yet.") or nil end
        if counted[name] == nil then counted[name] = Metadata.seriesBooks(name, file) end
        local n = counted[name]
        return n == 1 and string.format(_("%s has 1 book in your library."), name) or string.format(_("%s has %d books in your library."), name, n)
    end
end

-- What is written, as it is kept; nil and why when it cannot be.
local function checked(key, text)
    if key == "authors" then return EditorText.cleanLines(text) end
    if key == "language" then return Metadata.languageCode(text) end
    if text == "" then return text end
    if key == "year" and not text:match("^%d%d%d%d$") then return nil, _("The year must have four digits.") end
    if key == "isbn" then
        local clean = text:gsub("[%s%-]", ""):upper()
        if not (clean:match("^97[89]%d%d%d%d%d%d%d%d%d%d$") or clean:match("^%d%d%d%d%d%d%d%d%d[%dX]$")) then
            return nil, _("The ISBN must have 10 or 13 digits.")
        end
        return clean
    end
    if key == "pages" then
        local n = tonumber((text:gsub("[%s%.,]", "")))
        if not (n and n >= 1 and n <= 99999 and n == math.floor(n)) then
            return nil, _("The pages must be a whole number between 1 and 99999.")
        end
        return tostring(math.floor(n))
    end
    return text
end

local function notSaved()
    Toast.error(_("The metadata could not be saved."))
    return false
end

local BLANK = { keywords = true, description = true, publisher = true, year = true, isbn = true, pages = true }

function Fields:saveField(key, text)
    local why
    text, why = checked(key, text)
    if not text then
        Toast.error(why)
        return false
    end
    if text == "" and BLANK[key] then return self:saveBlankField(key) end
    if text == "" then
        -- empty puts the book's own value back (what KOReader does too)
        if self.meta.custom[key] == nil then return true end
        return self:restoreField(key)
    end
    if not Metadata.set(self.file, key, text, self.meta.props) then return notSaved() end
    self:metaSaved()
    return true
end

function Fields:restoreField(key)
    local ok
    if key == "series" then
        ok = Metadata.setMany(self.file, { series = "", series_index = "" })
    else
        ok = Metadata.restore(self.file, key)
    end
    if not ok then return notSaved() end
    self:metaSaved(key == "series" and { "series", "series_index" } or { key })
    return true
end

function Fields:editField(key)
    local f, series = BY_KEY[key], key == "series"
    local current = self:metaValue(key)
    if current and key == "description" then current = BookFacts.plain(current) end
    if current and key == "language" then current = Metadata.languageName(current) end
    local list, list_title = known(key)
    local custom = self.meta.custom
    self:openEditor{
        heading = f.label, placeholder = f.placeholder or f.label, value = current or "",
        max = f.max, multiline = f.multiline,
        chips = f.chips and BookFacts.words(current) or nil,
        online = function(st) self:searchOnline(st, f) end,
        suggest = list and suggester(key, list, current) or nil, suggest_title = list_title,
        pick = key == "authors" and pickAuthor or nil,
        hint = series and seriesHint(self.file, current == nil) or nil,
        -- the volume: nothing is filled in, a book can be any of them
        main_label = series and _("Name") or nil,
        number = series and { value = self:metaValue("series_index") or "", max = 10, label = _("Volume"), placeholder = _("Number") } or nil,
        save = function(text, number)
            if series then return self:saveSeries(text, number or "") end
            return self:saveField(key, text)
        end,
        restore = (custom[key] ~= nil or series and custom.series_index ~= nil) and function() return self:restoreField(key) end or nil,
    }
end

-- Keywords and description saved with no text: they stay EMPTY (the book's own
-- value is not shown again), the same as a series with no name. "Restore
-- original" in the editor brings the book's own value back.
function Fields:saveBlankField(key)
    local file = self.file
    local custom = self.meta.custom
    local own
    if BY_KEY[key].more then
        own = self:extraOriginals()[key]
    else
        own = (custom[key] ~= nil) and self.meta.originals[key] or self.meta.props[key]
    end
    if type(own) == "table" then own = table.concat(own, ",") end
    own = tostring(own or "")
    local ok
    if own:match("%S") then
        ok = Metadata.setMany(file, { [key] = Metadata.BLANK }, self.meta.props)
    elseif custom[key] == nil then
        return true   -- the book has none and nothing was corrected: nothing to change
    else
        -- the book has none: there is nothing to hide, the correction just goes
        ok = Metadata.restore(file, key)
    end
    if not ok then
        Toast.error(_("The metadata could not be saved."))
        return false
    end
    self:metaSaved()
    return true
end

-- The series and its number, saved together. An empty name leaves the book
-- WITHOUT a series (even when the book itself says it is in one); an empty
-- number puts the book's own number back. "Restore original" in the editor
-- brings the book's own series back.
function Fields:saveSeries(name, number)
    local file = self.file
    local custom = self.meta.custom
    number = (number:gsub(",", "."))   -- a comma is a point
    if name ~= "" and number ~= "" and not tonumber(number) then
        Toast.error(_("The series number must be a number."))
        return false
    end
    local ok
    if name == "" then
        -- the number belongs to the series: with no series it is ignored
        local own = (custom.series ~= nil) and self.meta.originals.series or self.meta.props.series
        if own and own ~= "" then
            ok = Metadata.setMany(file, { series = Metadata.BLANK, series_index = Metadata.BLANK }, self.meta.props)
        else
            -- the book has no series: there is nothing to hide, a correction just goes
            ok = Metadata.setMany(file, { series = "", series_index = "" }, self.meta.props)
        end
    else
        ok = Metadata.setMany(file, { series = name, series_index = number }, self.meta.props)
    end
    if not ok then
        Toast.error(_("The metadata could not be saved."))
        return false
    end
    local restored = {}
    if name ~= "" and number == "" and custom.series_index ~= nil then restored[#restored + 1] = "series_index" end
    self:metaSaved(#restored > 0 and restored or nil)
    return true
end

-- ── Into the book itself, and back to what it said ──

-- Is the book open in the reader (or parked there)? Its file must not change then.
local function bookIsOpen(file)
    local ReaderUI = package.loaded["apps/reader/readerui"]
    local rui = ReaderUI and ReaderUI.instance
    return rui ~= nil and rui.document ~= nil and rui.document.file == file
end

-- The "Write to book" pill: asks first (Lumina's confirmation sheet), saying
-- what will be written and everything that changes with it.
function Fields:writeMetaToBook()
    local file = self.file
    if not Metadata.isEpub(file) then
        Toast.show(_("Only EPUB books can be written to."))
        return
    end
    local changes, keys = Metadata.bookChanges(file)
    if not changes then
        Toast.show(_("Nothing is corrected yet: there is nothing to write."))
        return
    end
    if bookIsOpen(file) then
        Toast.error(_("The book is open in the reader. Close it first."))
        return
    end
    local labels = {}
    for _i, key in ipairs(keys) do
        if key == "cover" then
            labels[#labels + 1] = _("Cover")
        else
            for _j, f in ipairs(LIST) do
                if f.key == key then labels[#labels + 1] = f.label end
            end
        end
    end
    local backup_name = require("lumina.data.epub_writer").backupPath(file):match("([^/]+)$")
    local lines = {
        string.format(_("Goes into the EPUB: %s."), table.concat(labels, ", ")),
        "",
        _("The book file itself is rewritten, so Calibre and other apps will see the changes. Its checksum changes: KOReader may treat it as a new book for statistics and sync."),
        "",
        _("What you corrected here is cleared from Lumina, since the book holds it now. Only a backup copy lets you undo this."),
    }
    if self.meta.cover_custom then
        lines[#lines + 1] = ""
        lines[#lines + 1] = _("The custom cover replaces the picture of the book's own cover, and is not kept apart any more.")
    end
    require("lumina.ui.confirm_sheet").show{
        title = _("Write to book"),
        message = table.concat(lines, "\n"),
        toggle = { label = _("Keep a backup copy"), detail = backup_name, value = true },
        confirm_text = _("Write"),
        on_confirm = function(keep_backup)
            if self.closed or self.view ~= "edit" then return end
            self:doWriteMeta(keep_backup ~= false)
        end,
    }
end

-- Writes the corrections into the book (see Metadata.writeToBook) and shows it.
function Fields:doWriteMeta(keep_backup)
    local file = self.file
    local custom = Metadata.custom(file)   -- what is about to become the book's own
    local working = Toast.working(_("Writing to the book…"), { timeout = 180 })
    local ok, result = Metadata.writeToBook(file, { backup = keep_backup ~= false })
    Toast.dismiss(working)
    if not ok then
        logger.warn("Lumina: could not write the metadata into", file, result)
        Toast.error(_("The book could not be written: ") .. tostring(result), { timeout = 6 })
        return
    end
    -- The book says it itself now. Until the cover browser reads it again, the
    -- screen shows these values (as it does for a field restored a moment ago);
    -- "" is one of them: a field that was emptied on purpose.
    for _i, f in ipairs(LIST) do
        local v = custom[f.key]
        if v ~= nil then self.meta_restored[f.key] = v end
    end
    Metadata.invalidate(file)
    -- the cover browser reads the book again (its cover too)
    pcall(function() require("lumina.data.covers").refreshBook(file) end)
    self.meta_changed = true
    self.changed = true
    self:loadMeta()
    self:forgetFacts()
    self:refresh()
    Toast.show(_("Metadata written to the book."))
end

function Fields:restoreAllMeta()
    local file = self.file
    require("lumina.ui.confirm_sheet").show{
        title = _("Restore original"),
        message = self.meta.cover_custom
            and _("All the data of this page, and the cover, go back to what the book itself says.")
            or _("All the data of this page go back to what the book itself says."),
        confirm_text = _("Restore"),
        on_confirm = function()
            if self.closed or self.view ~= "edit" then return end
            if not Metadata.restoreAll(file) then
                Toast.error(_("The metadata could not be saved."))
                return
            end
            if self.meta.cover_custom then
                -- the custom cover goes too: the book's own comes back
                if not require("lumina.data.cover_online").revert(file) then
                    Toast.error(_("The cover could not be changed."))
                end
                pcall(function() require("lumina.data.covers").refreshBook(file) end)
            end
            for _i, f in ipairs(LIST) do
                if self.meta.custom[f.key] ~= nil then
                    self.meta_restored[f.key] = self.meta.originals[f.key]
                end
            end
            Metadata.invalidate(file)
            self.meta_changed = true
            self.changed = true
            self:loadMeta()
            self:forgetFacts()
            pcall(function() require("lumina.data.publishers").update(file) end)
            self:refresh()
        end,
    }
end

return Fields
