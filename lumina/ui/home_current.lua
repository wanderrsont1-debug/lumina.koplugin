-- lumina/ui/home_current.lua — Lumina
-- The "Current book" card: what the top of Home shows instead of the row of
-- recent books when Settings > Home > Top of Home is set to Current book. It
-- takes the same room as that row and shows one book, with the top of Book
-- Details one line shorter:
--
--   [cover]  Series name · 2       (plain text, the secondary font; only when the book has one)
--            Title (one or two lines)
--            Author                (the primary font)
--            [=====----]  42% · Page 120 of 300   (or Finished, On hold, Unread)
--            [(play) 12 minutes left in chapter] (bookmark) (pencil)
--
-- That is the plain layout, the one of KOReader's menu. On Home the card stands on
-- a grey block (o.on_panel) and is drawn a little differently:
--
--   [cover]  Series name · 2
--            Title in the serif font, as large as fits
--            Author
--            [===============--------------]
--            62% · page 124 of 200        2 h 7 min left
--            [      (play) Read now       ] (bookmark) (pencil)
--
-- There the first pill is black and as wide as the round ones leave it. When the book is
-- finished and its series goes on (o.next_title), it names the next volume instead of
-- "Read now", and home.lua opens that one.
--
-- In the plain layout the first pill is as wide as its text. It says how long is left in the
-- chapter (from what the reader kept in the sidecar, see data/chapter_left.lua)
-- and, with no such figure, "Read now"; it opens the book, like the cover. The
-- bookmark opens the annotations and the pencil the Edit screen (both inside
-- Book Details, see home.lua). When the card is too short for everything, the
-- lines go in this order: the series, the second line of the title, the author.
-- The three pills are grey, or on a colour screen a pale shade of the cover's
-- colour (data/cover_color.lua).
--
-- HomeCurrent.build{ ... } returns the widget and the rects (screen
-- coordinates) of the cover and the three pills, for home.lua's taps. With
-- o.read_only (the first tab of KOReader's menu, see menu_tab.lua) there is
-- only the first pill, and no hits.annot / hits.edit. With o.info_only (inside the
-- book itself) the first pill has no play icon (you are there already): just the time
-- left in the chapter, when it is known. With o.extra = { text }
-- there is one more item at the right end of that row, plain italic text with an icon
-- after it, no pill (the menu's Hide / Show button): hits.extra. With o.details there is a round button with the notepad
-- icon right after the first pill (or its plain line): hits.details.

local Blitbuffer      = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device          = require("device")
local FrameContainer  = require("ui/widget/container/framecontainer")
local Geom            = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan  = require("ui/widget/horizontalspan")
local OverlapGroup    = require("ui/widget/overlapgroup")
local TextBoxWidget   = require("ui/widget/textboxwidget")
local TextWidget      = require("ui/widget/textwidget")
local VerticalGroup   = require("ui/widget/verticalgroup")
local VerticalSpan    = require("ui/widget/verticalspan")
local _               = require("lumina.i18n")
local CoverBadge      = require("lumina.ui.cover_badge")
local LuminaWidgets   = require("lumina.ui.widgets")
local OptionSheet     = require("lumina.ui.option_sheet")
local Rounded         = require("lumina.ui.rounded")
local CoverColor      = require("lumina.data.cover_color")
local LuminaDates     = require("lumina.data.dates")

local Screen = Device.screen
local BLACK = Blitbuffer.COLOR_BLACK
local SOFT = Blitbuffer.COLOR_GRAY_E or Blitbuffer.COLOR_LIGHT_GRAY   -- the grey of Book Details' pills
local LINE = Blitbuffer.COLOR_LIGHT_GRAY                              -- the empty part of the bar
local WHITE = Blitbuffer.COLOR_WHITE
local PILL = Blitbuffer.Color8(0xD6)                                  -- the round pills on the grey block
local TRACK = Blitbuffer.Color8(0xC4)                                 -- the empty part of the bar on it

local HomeCurrent = {}

local function U(n) return Screen:scaleBySize(n) end

-- The same small shapes as Book Details (book_details.lua keeps its own copies).
local function block(w, h)
    return CenterContainer:new{ dimen = Geom:new{ w = w, h = h }, HorizontalSpan:new{ width = 0 } }
end

local function pill(w, h, color, child)
    return FrameContainer:new{
        bordersize = 0, padding = 0, radius = math.floor(h / 2), background = color,
        CenterContainer:new{ dimen = Geom:new{ w = w, h = h }, child or HorizontalSpan:new{ width = 0 } },
    }
end

-- A thin rounded progress bar: a grey track and a black fill.
local function progressBar(w, h, frac, color)
    local track = FrameContainer:new{
        bordersize = 0, padding = 0, radius = math.floor(h / 2), background = color or LINE, block(w, h),
    }
    if frac <= 0 then return track end
    local fill_w = math.max(h, math.floor(w * frac))
    local fill = FrameContainer:new{
        bordersize = 0, padding = 0, radius = math.floor(h / 2), background = BLACK, block(fill_w, h),
    }
    return OverlapGroup:new{ dimen = Geom:new{ w = w, h = h }, track, fill }
end

-- "Page 120 of 300" when the book has been started and its page count is known
-- (`fmt`: the same words in another form).
local function pageText(o, fmt)
    local frac = tonumber(o.pct) or 0
    if o.pages and o.pages > 0 and frac > 0 and not o.done then
        local page = math.max(1, math.min(o.pages, math.floor(frac * o.pages + 0.5)))
        return string.format(fmt or _("Page %d of %d"), page, o.pages)
    end
    return nil
end

-- What stands beside the bar: how far the book is, the page, or its state.
--   42% · Page 120 of 300   Finished   On hold · Page 120 of 300   Unread
local function statusText(o, frac)
    local pct = math.floor(frac * 100 + 0.5)
    local page = pageText(o)
    if o.onhold then
        if page then return _("On hold") .. " · " .. page end
        if pct > 0 then return string.format(_("On hold · %d%%"), pct) end
        return _("On hold")
    end
    if o.done then return _("Finished") end
    if pct > 0 then
        local text = string.format("%d%%", pct)
        return page and (text .. " · " .. page) or text
    end
    return _("Unread")
end

-- The line under the bar on the grey block: the state in bold, the page, and at the
-- right end the time left in the book. When they do not fit the page goes first.
local function statusLine(o, frac, w)
    local pct = math.floor(frac * 100 + 0.5)
    local state = (o.onhold and _("On hold")) or (o.done and _("Finished"))
        or (pct > 0 and string.format("%d%%", pct)) or _("Unread")
    local page = pageText(o, _("page %d of %d"))
    if o.onhold and not page and pct > 0 then page = string.format("%d%%", pct) end
    local left
    if o.seconds_left and not (o.done or o.onhold) then
        left = string.format(_("%s left"), LuminaDates.duration(o.seconds_left))
    end
    local face, grey = LuminaWidgets.face(14), LuminaWidgets.subtitleColor()
    local function text(str, bold)
        return TextWidget:new{ text = str, face = face, bold = bold, fgcolor = bold and BLACK or grey }
    end
    local state_t = text(state, true)
    local page_t = page and text("  ·  " .. page)
    local left_t = left and text(left)
    local function width(t) return t and t:getSize().w or 0 end
    if page_t and width(state_t) + width(page_t) + width(left_t) + (left_t and U(12) or 0) > w then
        page_t:free()
        page_t = nil
    end
    if left_t and width(state_t) + width(left_t) + U(12) > w then
        left_t:free()
        left_t = nil
    end
    local row = HorizontalGroup:new{ align = "center", state_t }
    if page_t then row[#row + 1] = page_t end
    if left_t then
        row[#row + 1] = HorizontalSpan:new{ width = w - width(state_t) - width(page_t) - width(left_t) }
        row[#row + 1] = left_t
    end
    return row
end

-- The text of the first pill: the time left in the chapter, or "Read now".
local function leftText(o)
    local minutes = tonumber(o.minutes_left)
    if o.done then return _("Read now"), false end
    if not minutes then
        -- a time the reader wrote in a form that could not be read as minutes
        if type(o.left_text) == "string" and o.left_text ~= "" then
            return string.format(_("%s left in chapter"), o.left_text), true
        end
        return _("Read now"), false
    end
    local m = math.floor(minutes + 0.5)
    if m < 1 then return _("<1 minute left in chapter"), true end
    if m == 1 then return _("1 minute left in chapter"), true end
    if m < 60 then return string.format(_("%d minutes left in chapter"), m), true end
    return string.format(_("%d h %d min left in chapter"), math.floor(m / 60), m % 60), true
end

-- Options (o):
--   file                the book
--   x, y, w, h          where the card goes on the screen, and its size
--   title, authors (a list), series, series_index
--   pct (0..1), done, onhold, pages, minutes_left (nil when not known), left_text
--   (the time left as the reader wrote it, used when minutes_left is nil)
--   on_panel            the card stands on Home's grey block (see the top of this file)
--   seconds_left        time left in the whole book, or nil (only used on the block)
function HomeCurrent.build(o)
    local file, W, H = o.file, o.w, o.h
    local gap_h = U(18)   -- cover to text

    -- The cover: as tall as the card, but never more than a third of its width.
    local cover_w = math.min(math.floor(H / 1.5), math.floor(W * 0.34))
    local cover_h = math.floor(cover_w * 1.5)
    local csw, csh = LuminaWidgets.coverBox(file, cover_w, cover_h)
    csw, csh = math.min(csw or cover_w, cover_w), math.min(csh or cover_h, cover_h)
    local cover_off = math.max(0, math.floor((H - cover_h) / 2))
    local text_w = W - cover_w - gap_h

    local frac = o.done and 1 or math.max(0, math.min(1, tonumber(o.pct) or 0))

    local series
    if o.series and o.series ~= "" then
        series = o.series
        if o.series_index then
            local n = tonumber(o.series_index)
            if n and n == math.floor(n) then n = math.floor(n) end
            series = series .. " · " .. tostring(n or o.series_index)
        end
    end
    local authors = (type(o.authors) == "table" and #o.authors > 0) and table.concat(o.authors, ", ") or nil
    local title = o.title or ""

    local on_panel = o.on_panel
    local text_bg = on_panel and SOFT or WHITE   -- TextBoxWidget paints its own background
    local title_face = LuminaWidgets.face(20)
    -- on the block, when a text would not fit: everything closer together
    local tight = false
    -- The pager of the Top of Home modes (o.pager_w) sits at the top right
    -- corner, level with the first row of text: that row (the series, or the
    -- title when there is none) stops before it.
    local first_w = text_w - ((o.pager_w and o.pager_w > 0) and (o.pager_w + U(12)) or 0)

    -- The text column for one variant v = { series, title_lines, authors, size }, and
    -- whether the title had to be cut. `size` is the title's, on the grey block.
    local function buildInfo(v)
        if on_panel then title_face = LuminaWidgets.titleFace(v.size) end
        local cut = false
        local col = VerticalGroup:new{ align = "left" }
        if v.series and series then
            -- the series: plain text above the title, in the secondary font
            col[#col + 1] = TextWidget:new{
                text = series, face = LuminaWidgets.secondaryFace(15),
                fgcolor = LuminaWidgets.subtitleColor(), max_width = first_w,
            }
            col[#col + 1] = VerticalSpan:new{ width = U(tight and 1 or 4) }
        end
        -- the title, cut to that many lines with "..." at the end
        local tw = (v.series and series) and text_w or first_w  -- no series: the title is the first row
        local probe = TextBoxWidget:new{
            text = "A" .. ("\nA"):rep(v.title_lines - 1), face = title_face, bold = true, width = tw,
        }
        local max_h = probe:getSize().h
        probe:free()
        local tb = TextBoxWidget:new{ text = title, face = title_face, bold = true, width = tw, bgcolor = text_bg }
        if tb:getSize().h > max_h then
            cut = true
            tb:free()
            tb = TextBoxWidget:new{
                text = title, face = title_face, bold = true, width = tw, bgcolor = text_bg,
                height = max_h, height_overflow_show_ellipsis = true,
            }
        end
        col[#col + 1] = tb
        if authors and v.authors then
            col[#col + 1] = VerticalSpan:new{ width = U(tight and 1 or 4) }
            col[#col + 1] = TextWidget:new{
                text = authors, face = LuminaWidgets.face(16),
                fgcolor = LuminaWidgets.subtitleColor(), max_width = text_w,
            }
        end
        if on_panel then
            col[#col + 1] = VerticalSpan:new{ width = U(tight and 5 or 9) }
            col[#col + 1] = progressBar(text_w, U(7), frac, TRACK)
            col[#col + 1] = VerticalSpan:new{ width = U(tight and 3 or 5) }
            col[#col + 1] = statusLine(o, frac, text_w)
            return col, cut
        end
        -- the bar with its percentage (or Finished, On hold...) beside it
        local label = TextWidget:new{
            text = statusText(o, frac), face = LuminaWidgets.face(14), bold = true,
            max_width = math.floor(text_w * 0.62),
        }
        local bar_gap = U(12)
        local bar_w = math.max(U(40), text_w - label:getSize().w - bar_gap)
        col[#col + 1] = VerticalSpan:new{ width = U(9) }
        col[#col + 1] = HorizontalGroup:new{
            align = "center",
            progressBar(bar_w, U(8), frac),
            HorizontalSpan:new{ width = bar_gap },
            label,
        }
        return col, cut
    end

    -- The pills: the time left in the chapter, annotations and edit.
    local button_h = U(on_panel and 42 or 40)
    local button_gap = U(on_panel and 9 or 8)
    local info_btn_gap = U(10)
    -- the row under the text: the first pill (or, inside the book, its plain line) and the extra pill
    local has_row = (not o.info_only) or (o.extra ~= nil) or (o.details ~= nil)
    local avail = H - (has_row and (button_h + info_btn_gap) or 0)
    local VARIANTS = {
        { series = true,  title_lines = 2, authors = true },
        { series = false, title_lines = 2, authors = true },
        { series = false, title_lines = 1, authors = true },
        { series = false, title_lines = 1, authors = false },
    }
    if on_panel then
        -- The largest title that fits whole, with the series and the author; closer
        -- together if need be; then without the series. Only when no size does, the title
        -- is cut with "...", and the author goes last.
        VARIANTS = {
            { series = true,  title_lines = 2, authors = true, size = 28, whole = true },
            { series = true,  title_lines = 2, authors = true, size = 24, whole = true },
            { series = true,  title_lines = 2, authors = true, size = 21, whole = true },
            { series = true,  title_lines = 2, authors = true, size = 18, whole = true },
            { series = true,  title_lines = 2, authors = true, size = 19, whole = true, tight = true },
            { series = true,  title_lines = 2, authors = true, size = 17, whole = true, tight = true },
            { series = false, title_lines = 2, authors = true, size = 21, whole = true, tight = true },
            { series = false, title_lines = 2, authors = true, size = 18, whole = true, tight = true },
            { series = false, title_lines = 2, authors = true, size = 17, tight = true },
            { series = false, title_lines = 1, authors = true, size = 17, tight = true },
            { series = false, title_lines = 1, authors = false, size = 17, tight = true },
        }
    end
    local info_col, cut
    for _i, v in ipairs(VARIANTS) do
        if info_col and info_col.free then pcall(function() info_col:free() end) end
        if v.tight and not tight then
            tight = true
            button_h, info_btn_gap = U(36), U(7)
            avail = H - (button_h + info_btn_gap)
        end
        info_col, cut = buildInfo(v)
        if info_col:getSize().h <= avail and not (v.whole and cut) then break end
    end
    local info_h = info_col:getSize().h

    local round_w = button_h
    -- The first pill is the same colour as the round ones, so the row does not weigh as
    -- much as the chips above it. It is only as wide as its text (icon + label +
    -- padding), never wider than what is left once the extra pill (and, if there, the two
    -- round buttons) have theirs.
    local icon_sz = U(18)
    local read_pad = U(on_panel and 10 or 14)
    -- On a colour screen the pills take a pale shade of the cover's colour.
    local pill_color = CoverColor.pill(file) or (on_panel and PILL or SOFT)

    -- the item at the right end of the row: italic text and a small icon, no pill
    local extra_button, extra_w
    if o.extra then
        local ok, italic = pcall(function() return require("ui/font"):getFace("NotoSans-Italic.ttf", 15) end)
        local extra_label = TextWidget:new{
            text = o.extra.text, face = (ok and italic) or LuminaWidgets.face(14), fgcolor = BLACK,
            max_width = math.floor(text_w * 0.4),
        }
        extra_button = HorizontalGroup:new{ align = "center", extra_label }
        if o.extra.icon then
            extra_button[#extra_button + 1] = HorizontalSpan:new{ width = U(8) }
            extra_button[#extra_button + 1] = OptionSheet.iconWidget(o.extra.icon, U(18), BLACK)
        end
        extra_w = extra_button:getSize().w
    end
    local details_w = o.details and (round_w + button_gap) or 0
    local reserve = (extra_w and (extra_w + button_gap) or 0) + details_w
    local max_read_w = (o.read_only and text_w or (text_w - 2 * (round_w + button_gap))) - reserve

    local read_button, read_w
    if not o.info_only then
        local label_w = math.max(U(40), max_read_w - 2 * read_pad - icon_sz - U(8))
        local function readLabel(size, max_width, text)
            return TextWidget:new{
                text = text or leftText(o), face = LuminaWidgets.face(size), bold = on_panel or nil,
                fgcolor = on_panel and WHITE or BLACK, max_width = max_width,
            }
        end
        local read_label
        if on_panel then
            -- a long time left in the chapter gets smaller before it is cut
            -- (the next volume first says it is of the series, if there is room)
            local texts = { (leftText(o)) }
            if o.next_title then
                texts = { string.format(_("Next in the series: %s"), o.next_title),
                    string.format(_("Next: %s"), o.next_title) }
            end
            for i, text in ipairs(texts) do
                for size = 16, (i < #texts) and 14 or 12, -1 do
                    read_label = readLabel(size, nil, text)
                    if read_label:getSize().w <= label_w then break end
                    read_label:free()
                    read_label = nil
                end
                if read_label then break end
            end
            read_label = read_label or readLabel(12, label_w, texts[#texts])
        else
            read_label = readLabel(17, label_w)
        end
        read_w = math.min(max_read_w, read_label:getSize().w + icon_sz + U(8) + 2 * read_pad)
        if on_panel then read_w = max_read_w end
        read_button = pill(read_w, button_h, on_panel and BLACK or pill_color, HorizontalGroup:new{
            align = "center",
            on_panel and LuminaWidgets.inverted(OptionSheet.iconWidget("play", icon_sz, BLACK))
                or OptionSheet.iconWidget("play", icon_sz, BLACK),
            HorizontalSpan:new{ width = U(8) },
            read_label,
        })
    else
        -- inside the book: the time left, when it is known, in the same pill but with no
        -- play icon (it does nothing here; the pill only keeps the row looking as it does on Home)
        local left_line, has_time = leftText(o)
        if has_time then
            local left_label = TextWidget:new{
                text = left_line, face = LuminaWidgets.face(17), fgcolor = BLACK,
                max_width = math.max(U(40), max_read_w - 2 * read_pad),
            }
            read_w = math.min(max_read_w, left_label:getSize().w + 2 * read_pad)
            read_button = pill(read_w, button_h, pill_color, left_label)
        end
    end
    local annot_button, edit_button
    if not o.read_only then
        annot_button = pill(round_w, button_h, pill_color, OptionSheet.iconWidget("bookmark", icon_sz, BLACK))
        edit_button = pill(round_w, button_h, pill_color, OptionSheet.iconWidget("pencil", icon_sz, BLACK))
    end

    -- the round button that opens the book's details
    local details_button
    if o.details then
        details_button = pill(round_w, button_h, pill_color, OptionSheet.iconWidget("notepad-text", icon_sz, BLACK))
    end

    -- the row: what goes on the left, then the details button, then the extra pill at the right end
    local row, left_w, details_x
    if has_row then
        row = HorizontalGroup:new{ align = "center" }
        if read_button then
            if o.read_only then
                row[#row + 1] = read_button
                left_w = read_w
            else
                row[#row + 1] = read_button
                row[#row + 1] = HorizontalSpan:new{ width = button_gap }
                row[#row + 1] = annot_button
                row[#row + 1] = HorizontalSpan:new{ width = button_gap }
                row[#row + 1] = edit_button
                left_w = read_w + 2 * (button_gap + round_w)
            end
        end
        if details_button then
            if left_w and left_w > 0 then
                row[#row + 1] = HorizontalSpan:new{ width = button_gap }
                left_w = left_w + button_gap
            end
            details_x = left_w or 0
            row[#row + 1] = details_button
            left_w = (left_w or 0) + round_w
        end
        if extra_button then
            row[#row + 1] = HorizontalSpan:new{ width = math.max(0, text_w - (left_w or 0) - extra_w) }
            row[#row + 1] = extra_button
        end
    end

    -- The text and the pills are one block, centred on the card.
    local block_h = info_h + (has_row and (info_btn_gap + button_h) or 0)
    local top_off = math.max(0, math.floor((H - block_h) / 2))
    local right_x = o.x + cover_w + gap_h
    local buttons_y = o.y + top_off + info_h + info_btn_gap
    local hits = {
        cover = Geom:new{ x = o.x, y = o.y + cover_off, w = csw, h = csh },
        read  = read_button and Geom:new{ x = right_x, y = buttons_y, w = read_w, h = button_h } or nil,
        annot = (not o.read_only) and Geom:new{ x = right_x + read_w + button_gap, y = buttons_y, w = round_w, h = button_h } or nil,
        edit  = (not o.read_only) and Geom:new{ x = right_x + read_w + 2 * button_gap + round_w, y = buttons_y, w = round_w, h = button_h } or nil,
        extra = extra_button and Geom:new{ x = right_x + text_w - extra_w - U(8), y = buttons_y, w = extra_w + U(8), h = button_h } or nil,
        details = details_button and Geom:new{ x = right_x + (details_x or 0), y = buttons_y, w = round_w, h = button_h } or nil,
    }

    local right = VerticalGroup:new{
        align = "left",
        VerticalSpan:new{ width = top_off },
        info_col,
    }
    if row then
        right[#right + 1] = VerticalSpan:new{ width = info_btn_gap }
        right[#right + 1] = row
    end
    -- The cover, with the "Opening" pill over it while the book opens.
    local cover = OverlapGroup:new{
        dimen = Geom:new{ w = cover_w, h = cover_h },
        Rounded.cover(file, cover_w, cover_h),
        CoverBadge.Overlay:new{
            w = cover_w, h = cover_h, rect = { x = 0, y = 0, w = csw, h = csh }, path = file,
        },
    }
    local card = LuminaWidgets.fixed(W, H, HorizontalGroup:new{
        align = "top",
        VerticalGroup:new{ align = "left", VerticalSpan:new{ width = cover_off }, cover },
        HorizontalSpan:new{ width = gap_h },
        right,
    })
    return card, hits
end

return HomeCurrent
