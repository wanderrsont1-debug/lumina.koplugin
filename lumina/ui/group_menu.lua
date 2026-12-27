-- lumina/ui/group_menu.lua — Lumina
-- The menu of an author, a series, a genre or the case of a series (hold it), on Home and in the Library, and the rows
-- that a collection and a folder have too (their menus are in mybooks_collections.lua and mybooks_files.lua):
--
--   Continue / Read the next one / Pick a book at random   one of the three, or none, see GroupMenu.reading
--   Pin / Unpin                                            at the start of its tab (data/pins.lua)
--   Collections                                            puts all its books in collections at once
--   Icon, Back to the automatic icon                       genres only (data/genre_icons.lua)
--
--   GroupMenu.show(host, group)
--       group: { kind = "authors" | "series" | "genres", name, title (as it is shown; the name when nil),
--                files (its books: a series by volume), all (the ones that its card counts, when a filter leaves
--                some out of files), unknown (the books with no author), plain (its card says only how many books
--                it has), open = function, anchor, near (where it is on the screen, see book_menu.lua) }
--   GroupMenu.reading(host, files, in_order, plain)   -> a row for book_menu.lua, or nil when everything was read;
--                                                        and "3 of 12 read" (or, with plain, "12 books"), for the header
--   GroupMenu.pin(host, kind, name)            -> a row for book_menu.lua
--
-- host is the screen it opens over, or what stands in for it (LibraryShelf:libraryHost). It gives
--   host:addSelectedToCollections(files)
--   host:groupsChanged(to_start)     the pins or the icons are others: draw the lists again, on their first page if to_start
--   host:scheduleReload()            a book changed
--   host.home_screen                 the screen, when host only stands in for it

local _           = require("lumina.i18n")
local GenreIcons  = require("lumina.data.genre_icons")
local MyBooksData = require("lumina.data.mybooks")
local Pins        = require("lumina.data.pins")
local ActionIcon  = require("lumina.ui.action_icon")
local GroupCard   = require("lumina.ui.group_card")
local GroupProgress = require("lumina.ui.group_progress")

local GroupMenu = {}

local function titleOf(file) return require("lumina.ui.library_shelf").bookMeta(file).title end

-- What there is to read in it: { reading = the book that is being read (the last one that was opened), next = with
-- in_order, the first one to read after the last that was read, unread = the ones that were not read }, all of them files.
function GroupMenu.toRead(files, in_order)
    local entries = {}
    for i, file in ipairs(files) do entries[i] = { file = file } end
    MyBooksData.resolve(entries)
    local times, out = MyBooksData.openedTimes(), { unread = {} }
    local latest, last_read = -1, 0
    for i, e in ipairs(entries) do
        if e.status == "finished" then
            last_read = i
        elseif e.status == "reading" then
            local when = times[e.file] or 0
            if when > latest then latest, out.reading, out.percent = when, e.file, e.percent end
        elseif e.status == "unread" then
            out.unread[#out.unread + 1] = e.file
            if in_order and i > last_read and (not out.next or out.at < last_read) then out.next, out.at = e.file, i end
        end
    end
    -- (the last volume was read, but not one of those before it)
    if in_order and out.next and out.at < last_read then out.next = nil end
    if in_order then out.next = out.next or out.unread[1] end
    return out
end

local function rowFor(host, what)
    local screen = host.home_screen or host
    local function open(file) require("lumina.ui.reader").open(screen, file) end
    if what.reading then
        local note = titleOf(what.reading)
        local pct = tonumber(what.percent)
        if pct and pct > 0 then note = string.format("%s, %d%%", note, math.floor(pct * 100 + 0.5)) end
        return { text = _("Continue"), icon = "book-open", note = note, action = function() open(what.reading) end }
    elseif what.next then
        return { text = _("Read the next one"), icon = "book-open", note = titleOf(what.next), action = function() open(what.next) end }
    elseif #what.unread > 0 then
        -- The page of the book, and not the book: it is there to be looked at first.
        return { text = _("Pick a book at random"), icon = "dices", note = string.format(_("%d to read"), #what.unread),
            action = function()
                require("lumina.ui.book_details").show(what.unread[math.random(#what.unread)], screen,
                    function() host:scheduleReload() end)
            end }
    end
end

-- What the header of the menu says: the same as the card or the row of the group.
local function summary(files, plain) return GroupProgress.words(not plain and GroupProgress.of(files) or nil, #files) end

function GroupMenu.reading(host, files, in_order, plain)
    return rowFor(host, GroupMenu.toRead(files, in_order)), summary(files, plain)
end

function GroupMenu.pin(host, kind, name)
    local on = Pins.has(kind, name)
    return { text = on and _("Unpin") or _("Pin"), icon = "pin", tile = true, action = function()
        Pins.set(kind, name, not on)
        host:groupsChanged(not on)
    end }
end

-- The icon of a genre: the picker opens on the page of the genres, or on the one of the icon that was chosen before.
local function iconRows(host, name, title)
    local chosen = GenreIcons.chosen(name)
    -- (a picture that was erased counts as none)
    local current = ActionIcon.path(chosen) and chosen or "lumina:" .. GenreIcons.of(name)
    local rows = { { text = _("Icon"), icon = GroupCard.mark("genres", name), tile = true, action = function()
        require("lumina.ui.icon_picker").show{
            title = title, action_label = _("Use icon"),
            current = current,
            subject = not chosen and _("Book genres") or nil,
            on_finish = function(spec)
                if not spec or spec == current then return end
                GenreIcons.choose(name, spec)
                host:groupsChanged()
            end,
        }
    end } }
    if chosen then
        rows[2] = { text = _("Back to the automatic icon"), icon = "undo", action = function()
            GenreIcons.choose(name, nil)
            host:groupsChanged()
        end }
    end
    return rows
end

function GroupMenu.show(host, group)
    local kind, files, title = group.kind, group.files, group.title or group.name
    local what = GroupMenu.toRead(files, kind == "series")
    local items = { rowFor(host, what) }
    if not group.unknown then items[#items + 1] = GroupMenu.pin(host, kind, group.name) end
    if #files > 0 then
        items[#items + 1] = { text = _("Collections"), icon = "book-marked", tile = true,
            action = function() host:addSelectedToCollections(files) end }
    end
    if kind == "genres" then
        for _i, item in ipairs(iconRows(host, group.name, title)) do items[#items + 1] = item end
    end
    require("lumina.ui.book_menu").show{
        items = items, screen = host, anchor = group.anchor, near = group.near,
        header = { title = title, subtitle = summary(group.all or files, group.plain or group.unknown), action = group.open },
    }
end

return GroupMenu
