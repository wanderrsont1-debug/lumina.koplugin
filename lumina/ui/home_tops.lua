-- lumina/ui/home_tops.lua — Lumina
-- What stands over the folders on the Home tab, one for each choice of Settings > Home tab, and the card of a folder that
-- shows the book to go on with. Which books they are is worked out in data/home_picks.lua and data/home.lua; the page they
-- go on is ui/home_folders.lua.
--
--   continue   the covers of what is being read
--   queue      the first book of the reader's queue, large, with its text beside it; the next ones with their number
--   quick      up to four covers, each with the reason it is there
--   series     a card for each series: the cover to open, the trail of its volumes and what to do
--
--   HomeTops.of(shelf)       what there is to draw, or nil: { title, count, n, cards, label, draw }. n: how many things;
--                            cards: they are cards (series), not covers; label: the height of the words under a cover;
--                            draw(page, slot, g): draws them where g says, and tells `slot` what is where
--   HomeTops.folder(page, slot, shelf, f, x, y, w, h, whole)
--                            the card of a folder (from Folders.split): its cover opens the book, the rest the folder.
--                            whole: all of it opens the folder
--   HomeTops.LEAST_FOLDER, HomeTops.LEAST_SERIES    dp, how low those cards can be
--   HomeTops.shows(shelf, file)                     is this book, the next volume of a finished one, among them?

local Blitbuffer     = require("ffi/blitbuffer")
local Device         = require("device")
local TextWidget     = require("ui/widget/textwidget")
local _              = require("lumina.i18n")
local BookRow        = require("lumina.ui.book_row")
local Canvas         = require("lumina.ui.canvas")
local CaseCard       = require("lumina.ui.case_card")
local CoverBadge     = require("lumina.ui.cover_badge")
local CoverProgress  = require("lumina.ui.cover_progress")
local Folders        = require("lumina.data.folders")
local HomePicks      = require("lumina.data.home_picks")
local LuminaDates    = require("lumina.data.dates")
local LuminaHomeData = require("lumina.data.home")
local LuminaMetrics  = require("lumina.ui.metrics")
local LuminaPerf     = require("lumina.data.perf")
local LuminaPrefs    = require("lumina.data.prefs")
local LuminaWidgets  = require("lumina.ui.widgets")
local Queue          = require("lumina.data.queue")
local ReadingTime    = require("lumina.data.reading_time")
local Rounded        = require("lumina.ui.rounded")
local Synopsis       = require("lumina.data.synopsis")

local Screen = Device.screen
local floor, min = math.floor, math.min
local function U(n) return Screen:scaleBySize(n) end
local TILE, SOFT = Blitbuffer.Color8(0xEE), Blitbuffer.Color8(0x55)
local DOT = "  \u{00B7}  "

local HomeTops = { LEAST_FOLDER = 90, LEAST_SERIES = 84 }

local ROOM = 4            -- how many books or series, at most

local LABELS = { reading = _("Reading"), next = _("Up next"), onhold = _("On hold") }
local PICKS = { next = _("Goes on a series"), shortest = _("The shortest"), waiting = _("Waiting the longest"), random = _("At random") }

local function words(text, size, o)
    o = o or {}
    o.text, o.face = text, o.title and LuminaWidgets.titleFace(size) or LuminaWidgets.face(size)
    o.title = nil
    return TextWidget:new(o)
end

local function lineHeight() return Canvas.lineHeight(LuminaWidgets.face(12), true) end

-- "40%", only when the covers tell how far each book is.
local function percent(e)
    if not (e.percent and e.percent > 0) or LuminaPrefs.progressLook() == "off" then return nil end
    return CoverProgress.text({ pct = min(1, e.percent) })
end

-- What is left of a book: the time it takes when it was not begun, else how far it is.
local function howLong(e)
    if e.status == "unread" then return ReadingTime.text(e.seconds) end
    return percent(e)
end

-- The ones there are, with a dot between them.
local function join(...)
    local out = {}
    for i = 1, select("#", ...) do
        local text = select(i, ...)
        if text then out[#out + 1] = text end
    end
    return table.concat(out, DOT)
end

-- The picks of a shelf are worked out once (Home makes a new shelf when a book changes), and again when the queue does.
local function picked(shelf, what, work)
    local p = shelf.home_picks
    if not p or p.revision ~= Queue.revision() then
        p = { revision = Queue.revision() }
        shelf.home_picks = p
    end
    if not p[what] then
        local t = LuminaPerf.start()
        p.lib = p.lib or (what ~= "continue" and HomePicks.open()) or nil
        p[what] = { work(p.lib) }
        LuminaPerf.log("home " .. what, t)
    end
    return p[what][1], p[what][2]
end

local PICK = {
    queue  = function(lib) return HomePicks.queue(lib, ROOM) end,
    quick  = function(lib) return HomePicks.quick(lib) end,
    series = function(lib) return HomePicks.series(lib, ROOM) end,
}

local function ofFolder(shelf, f)
    return picked(shelf, "folder:" .. f.path, function(lib)
        local book, read = HomePicks.folder(lib, f.files)
        return { book = book, read = read }
    end)
end

-- ── Pieces ──
local function cover(page, file, x, y, w, h, place)
    page:put(Rounded.cover(file, w, h, { fill = true }), x, y)
    if place then
        local number, size = CoverProgress.number(place)
        page:put(CoverBadge.Overlay:new{ w = w, h = h, rect = { x = 0, y = 0, w = w, h = h }, more = number, more_size = size }, x, y)
    end
end

-- A cover with its text beside it. o: place, lines (what goes under the author) or a synopsis after them, state.
local function beside(page, slot, file, x, y, w, h, o)
    local cw = floor(h / 1.5)
    cover(page, file, x, y, cw, h, o.place)
    local m = require("lumina.ui.library_shelf").bookMeta(file)
    local text = o.lines
    if o.synopsis then
        local synopsis = Synopsis.of(file)
        text = synopsis and (text ~= "" and text .. "\n" or "") .. synopsis or text
    end
    page:put(BookRow.text("roomy", {
        w = w - cw - U(14), h = h, title = m.title, file = file, words = text ~= "" and text or " ",
        state = words(o.state, 13, { bold = true, max_width = w - cw - U(14) }),
        author = function(room) return m.authors[1] and words(m.authors[1], 14, { fgcolor = SOFT, max_width = room }) end,
    }), x + cw + U(14), y)
    slot(file, "reading", x, y, w, h)
end

-- ── Continue ──
local function continue(shelf)
    local go = picked(shelf, "continue", function() return LuminaHomeData.toContinue(shelf:recentFiles(), ROOM) end)
    if #go == 0 then return nil end
    local label = lineHeight() + U(3)
    return {
        title = _("Continue"), n = #go, label = label,
        draw = function(page, slot, g)
            for i = 1, g.n do
                local e, x = go[i], (i - 1) * g.step
                cover(page, e.file, x, g.y, g.cw, g.ch)
                local pct = percent(e)
                page:put(words(LABELS[e.status] .. (pct and "  " .. pct or ""), 12, { bold = true, max_width = g.room }), x, g.y + g.ch + U(3))
                slot(e.file, "reading", x, g.y, g.cw, g.ch + label)
            end
        end,
    }
end

-- ── My queue ──
local function reason(e)
    if e.why == "next" then return _("Next in the series") end
    if e.why == "new" then return _("New") end
    if e.why == "later" and e.volume then return string.format(_("Volume %s"), e.volume) end
    return e.why == "unread" and _("Unread") or nil
end

-- "Next in the series", and under it "7 h · about 8 days".
local function reasonLines(e)
    local days = ReadingTime.days(e.seconds)
    local time = join(ReadingTime.text(e.seconds), days and string.format(_("about %d days"), days))
    local lines = {}
    for _i, l in ipairs({ reason(e) or "", time }) do if l ~= "" then lines[#lines + 1] = l end end
    return table.concat(lines, "\n")
end

local function queue(shelf)
    local list, total = picked(shelf, "queue", PICK.queue)
    if #list == 0 then return nil end
    local label = lineHeight() + U(3)
    local function state(e) return e.place and _("Start reading") or _("Suggestion") end
    local function small(page, slot, e, x, y, w, h, room)
        cover(page, e.file, x, y, w, h, e.place)
        local text = e.place and (ReadingTime.text(e.seconds) or reason(e)) or not e.place and _("Suggestion")
        if text then page:put(words(text, 12, { bold = true, max_width = room }), x, y + h + U(3)) end
        slot(e.file, "reading", x, y, w, h + label)
    end
    return {
        title = _("My queue"), count = total > 0 and total or _("hold a book to add it"), n = #list, label = label,
        draw = function(page, slot, g)
            if g.wide then
                for i = 1, g.n do small(page, slot, list[i], (i - 1) * g.step, g.y, g.cw, g.ch, g.room) end
                return
            end
            local h = g.ch + label
            if #list <= 2 then
                local w = floor((g.w - (#list - 1) * U(16)) / #list)
                for i, e in ipairs(list) do
                    beside(page, slot, e.file, (i - 1) * (w + U(16)), g.y, w, h,
                        { place = e.place, lines = reasonLines(e), synopsis = #list == 1, state = state(e) })
                end
                return
            end
            local half = floor(g.w * 0.5)
            beside(page, slot, list[1].file, 0, g.y, half - U(14), h, { place = list[1].place, lines = reasonLines(list[1]), state = state(list[1]) })
            local n, gap = #list - 1, U(14)
            local cw = floor(min(g.ch / 1.5, (g.w - half - (n - 1) * gap) / n))
            local ch = floor(cw * 1.5)
            local step = floor((g.w - half - cw) / (n - 1))
            for i = 1, n do small(page, slot, list[i + 1], half + (i - 1) * step, g.y, cw, ch, step - U(4)) end
        end,
    }
end

-- ── Quick pick ──
local function sinceText(e)
    if not e.since then return nil end
    local old = os.time() - e.since > 330 * 86400
    return string.format(_("since %s"), old and os.date("%Y", e.since) or (LuminaDates.format("%b", e.since):gsub("%.$", ""):lower()))
end

local function quick(shelf)
    local list = picked(shelf, "quick", PICK.quick)
    if #list == 0 then return nil end
    local line = lineHeight()
    local label = 2 * line + U(3)
    local function under(e) return join(ReadingTime.text(e.seconds), sinceText(e)) end
    return {
        title = _("Quick pick"), n = #list, label = label,
        draw = function(page, slot, g)
            if not g.wide and #list <= 2 then
                local w = floor((g.w - (#list - 1) * U(16)) / #list)
                for i, e in ipairs(list) do
                    beside(page, slot, e.file, (i - 1) * (w + U(16)), g.y, w, g.ch + label,
                        { lines = under(e), synopsis = #list == 1, state = PICKS[e.pick] })
                end
                return
            end
            for i = 1, g.n do
                local e, x = list[i], (i - 1) * g.step
                cover(page, e.file, x, g.y, g.cw, g.ch)
                -- (the last one goes up to the edge of the page)
                local room = not g.wide and i == ROOM and g.w - x or g.room
                page:put(LuminaWidgets.fitText(PICKS[e.pick], { 12, 11, 10 }, room, { bold = true }), x, g.y + g.ch + U(3))
                -- (both, or how long it has been waiting when there is no room for more)
                local text = words(under(e), 12, { fgcolor = SOFT })
                if text:getSize().w > room then
                    text:free()
                    text = words(sinceText(e) or under(e), 12, { fgcolor = SOFT, max_width = room })
                end
                page:put(text, x, g.y + g.ch + U(3) + line)
                slot(e.file, "reading", x, g.y, g.cw, g.ch + label)
            end
        end,
    }
end

-- ── Cards ──
-- A cover and beside it a name, a line under it, the trail of the volumes, the title of the book and what to do with it.
-- What there is no height for is left out: the line, then the title. Returns where the text starts.
local function card(page, x, y, w, h, o)
    page:box(x, y, w, h, 0xEE, U(10))
    local pad = U(9)
    local ch = h - 2 * pad
    local cw = floor(ch / 1.5)
    page:put(Rounded.cover(o.file, cw, ch, { fill = true }), x + pad, y + pad)
    local tx = x + pad + cw + U(12)
    local tw = x + w - U(8) - tx
    local name = words(o.name, 15, { title = true, bold = true, max_width = tw, bgcolor = TILE })
    local what = words(o.what, 12, { bold = true, max_width = tw, bgcolor = TILE })
    local line = what:getSize().h
    local left = ch + 2 * U(2) - name:getSize().h - line
    page:put(name, tx, y + pad - U(2))
    local ny = y + pad - U(2) + name:getSize().h
    page:put(what, tx, y + h - pad + U(2) - line)
    if o.members then
        local trail = CaseCard.trail(o.members, tw, 0xEE)
        if trail:getSize().h <= left then page:put(trail, tx, ny + (left - trail:getSize().h) / 2) end
    end
    if o.book and left >= line then
        page:put(words(o.book, 13, { max_width = tw, bgcolor = TILE }), tx, y + h - pad + U(2) - line - Canvas.lineHeight(LuminaWidgets.face(13)))
        left = left - Canvas.lineHeight(LuminaWidgets.face(13))
    end
    if o.under and left >= line then page:put(words(o.under, 12, { fgcolor = SOFT, max_width = tw, bgcolor = TILE }), tx, ny) end
    return tx
end

local function series(shelf)
    local list, total = picked(shelf, "series", PICK.series)
    if #list == 0 then return nil end
    return {
        title = _("Your series"), count = total, n = #list, cards = true,
        draw = function(page, slot, g)
            for i = 1, g.n do
                local s = list[i]
                local x, y = (i - 1) % g.cols * (g.card_w + g.gap), g.y + floor((i - 1) / g.cols) * (g.card_h + g.gap)
                local what = s.status == "onhold" and _("On hold") or string.format(s.status == "reading" and _("Reading volume %s") or _("Read volume %s"), s.volume)
                card(page, x, y, g.card_w, g.card_h, {
                    file = s.file, name = require("lumina.ui.library_shelf").shownName(s.name, "series"), members = s.members,
                    what = join(what, howLong(s)),
                })
                slot(s.file, "reading", x, y, g.card_w, g.card_h)
            end
        end,
    }
end

-- ── The folders ──
function HomeTops.folder(page, slot, shelf, f, x, y, w, h, whole)
    local found = ofFolder(shelf, f)
    local b, count = found.book, nil
    if LuminaPrefs.get("group_show") == false then
        count = #f.files == 1 and _("1 book") or string.format(_("%d books"), #f.files)
    else
        count = string.format(_("%d of %d"), found.read, #f.files)
    end
    local what = b and join(LABELS[b.status == "unread" and "next" or b.status], howLong(b))
    local tx = card(page, x, y, w, h, {
        file = b and b.file or f.files[1], name = f.name, under = f.inner and join(f.inner, count) or count,
        book = b and b.title, what = what or found.read > 0 and _("All read") or " ",
    })
    if b and not whole then
        slot(b.file, "reading", x, y, tx - x, h)
        slot(f, "cards", tx, y, x + w - tx, h)
    else
        slot(f, "cards", x, y, w, h)
    end
end

-- ── Which one ──
local TOPS = { continue = continue, queue = queue, quick = quick, series = series }

function HomeTops.of(shelf)
    local top = TOPS[LuminaPrefs.choice("home_folders")]
    return top and top(shelf) or nil
end

function HomeTops.shows(shelf, file)
    local look = LuminaPrefs.choice("home_folders")
    if look == "folders" then
        -- (as the Home tab has them: the books of each one by volume)
        local meta = require("lumina.ui.library_shelf").bookMeta
        local folders = Folders.split(shelf:rootDir(), shelf.files or {}, function(f) return meta(f).series_index end)
        for _i, f in ipairs(folders) do
            local book = ofFolder(shelf, f).book
            if book and book.file == file then return true end
        end
    elseif PICK[look] then
        -- (held sideways there is room only for the first ones)
        local list = picked(shelf, look, PICK[look])
        for i = 1, min(#list, LuminaMetrics.isLandscape() and 2 or ROOM) do
            if list[i].file == file then return true end
        end
    end
    return false
end

return HomeTops
