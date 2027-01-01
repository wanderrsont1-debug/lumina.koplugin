-- Run from the plugin folder: luajit tests/group_foot_test.lua
-- The picture of a group with its name in a foot (ui/group_foot.lua), in each of its styles: whatever the size of the card, the name and the count
-- stay inside the foot and never one over the other; a name gets smaller before it goes on two lines; nothing is drawn twice for the same foot; its ground is
-- black or white, and is seen the same at night.
package.path = "./?.lua;" .. package.path
local scale, corners, line_w, night = 2, true, 2, false
local edges, sheets, ground, inverted = {}, nil, "black", {}
local texts, bars, icons, covers, drawn, kept, rects, frames, show = {}, {}, {}, {}, 0, {}, {}, 0, true
local function class(base)
    function base:extend(o) o.__index = o return class(setmetatable(o, { __index = self })) end
    function base:new(o) o = setmetatable(o or {}, { __index = self }) if o.init then o:init() end return o end
    return base
end
local function wide(text, size) return math.ceil(#text * size * 0.56) end      -- (as wide as the bold letters of the titles, more or less)
local function buffer(w, h) return { w = w, h = h,
    paintRect = function(_, x, y, rw, rh, color) assert(x >= 0 and y >= 0 and x + rw <= w and y + rh <= h, "a rectangle outside the foot") if color == 255 or y < 14 and x > 0 then rects[#rects + 1] = { x = x, y = y, w = rw, h = rh, color = color } end end,
    getWidth = function() return w end, getHeight = function() return h end,
    invertRect = function(_, _x, _y, rw, rh) if rw == w and rh == h then inverted[#inverted + 1] = h end end, blitFrom = function() end,
    paintBorder = function(_, x, y, bw, bh) assert(x > 0 and y > 0 and x + bw < w and y + bh < h, "the thin line is inside") frames = frames + 1 end } end
for name, value in pairs({
    ["ffi/blitbuffer"] = { Color8 = function(v) return v end, COLOR_BLACK = 0, COLOR_WHITE = 255 },
    device = { screen = setmetatable({ scaleBySize = function(_s, n) return math.ceil(n * scale) end }, { __index = function(_, k) if k == "night_mode" then return night end end }) },
    ["ui/geometry"] = { new = function(_g, o) return o end }, ["ui/widget/widget"] = class({}),
    ["ui/widget/textwidget"] = class({
        getSize = function(self) return { w = math.min(wide(self.text, self.face.size), self.max_width or 1e9), h = math.ceil(self.face.size * 1.4) } end,
        isTruncated = function(self) return wide(self.text, self.face.size) > (self.max_width or 1e9) end, free = function() end,
        paintTo = function(self, _bb, x, y) local s = self:getSize() texts[#texts + 1] = { text = self.text, x = x, y = y, w = s.w, h = s.h, cut = self:isTruncated() } end,
    }),
    ["ui/widget/textboxwidget"] = class({
        init = function(self)
            local n, now = 1, 0      -- its lines, and in each one the words that fit
            for word in self.text:gmatch("%S+") do
                local w = wide(word, self.face.size)
                if now > 0 and now + self.face.size * 0.5 + w > self.width then n, now = n + 1, w else now = now + w + (now > 0 and self.face.size * 0.5 or 0) end
            end
            self.lh = math.ceil(self.face.size * 1.02)
            self.n = self.height and math.min(n, math.max(1, math.floor(self.height / self.lh))) or n
            self.cut = self.n < n
            self.vertical_string_list = { { width = math.min(self.width, wide(self.text, self.face.size)) } }
        end,
        getLineHeight = function(self) return self.lh end, getTextHeight = function(self) return self.n * self.lh end,
        getSize = function(self) return { w = self.width, h = self.n * self.lh + 9 } end, free = function() end,
        paintTo = function(self, _bb, x, y) texts[#texts + 1] = { name = true, text = self.text, x = x, y = y, w = self.width, h = self.n * self.lh, lines = self.n, size = self.face.size, cut = self.cut } end,
    }),
    ["lumina.data.prefs"] = { get = function(k) assert(k == "group_show", k) return show end, choice = function(k) assert(k == "group_foot" or k == "group_paper", k) return k == "group_paper" and ground or "black" end },
    ["lumina.ui.group_progress"] = {
        words = function(p, total, short)
            if type(total) == "string" then return total end
            if not p or short and total == 1 then return total == 1 and "1 book" or total .. " books" end
            if total == 1 then return "1 book, being read" end
            return p.read .. " of " .. total .. (short and "" or " read")
        end,
        bar = function(_p, w, h, dark) assert((dark and true or false) == (ground == "black"), "the bar for the grey it is on") return { paintTo = function(_, _bb, x, y) bars[#bars + 1] = { x = x, y = y, w = w, h = h } end } end,
    },
    ["lumina.ui.widgets"] = { titleFace = function(n) return { size = math.ceil(n * scale) } end, face = function(n) return { size = math.ceil(n * scale) } end,
        outlineWidth = function() return line_w end, outlineColor = function() return 0x22 end },
    ["lumina.ui.case_art"] = { tone = function(file) edges[#edges + 1] = file return 0x80 end },
    ["lumina.ui.folder_card"] = { paintSheets = function(_bb, x, y, w) sheets = { x = x, y = y, w = w } end },
    ["lumina.ui.mosaic_cover"] = { paint = function(_bb, look, files, x, y, w, h) covers[#covers + 1] = { look = look, n = #files, x = x, y = y, w = w, h = h } end },
    ["lumina.ui.option_sheet"] = { iconWidget = function(name, side) return { free = function() end, paintTo = function(_, _bb, x, y) icons[#icons + 1] = { name = name, x = x, y = y, side = side } end } end },
    ["lumina.ui.pictures"] = { canvas = buffer, get = function(key, files, draw)
        assert(files == nil, "the foot does not depend on the covers")
        if not kept[key] then kept[key], drawn = draw(), drawn + 1 end
        return kept[key]
    end },
    ["lumina.ui.rounded"] = { enabled = function() return corners end, radiusFor = function() return 10 end, shade = function() end, snapCorners = function() return {} end, finish = function() end },
}) do package.loaded[name] = value end
local GroupFoot = require("lumina.ui.group_foot")

local foot
local seal
local function paint(o)
    texts, bars, icons, covers, kept, foot, rects, frames, seal = {}, {}, {}, {}, {}, nil, {}, 0, nil
    o.files = o.files or { "a", "b", "c" }
    local card = GroupFoot.build(o)
    assert(card:getSize().w == o.w and card:getSize().h == o.h, "exactly the size it was asked for")
    card:paintTo({ paintRect = function(_, _x, _y, _w, h) assert(o.foot == "framed" and (h == 1 or h == o.h - card.foot_h), "the foot could not be drawn") end,
        paintRoundedRect = function(_, x, y, w, h, color) if color == 255 then seal = { x = x - 100, y = y - 200, w = w, h = h } end end, paintBorder = function() end,
        blitFrom = function(_, bb, x, y, _sx, _sy, w, h)
            if foot then assert(o.foot == "seal" and x >= 100 and x + w <= 100 + o.w and h <= seal.h and w < seal.w, "the count is in the seal") return end
            foot = { x = x, y = y, w = w, h = h } assert(bb.w == w and bb.h == h) end }, 100, 200)
    local name, count
    for _i, t in ipairs(texts) do if t.name then name = t else count = t end end
    return name, count, card
end

local names = { "Duna", "Frank Herbert", "Gabriel García Márquez", "A Crônica do Matador do Rei", "O Guia do Mochileiro das Galáxias e Outros Contos Reunidos", "Supercalifragilisticexpialidocious", "", "村上春樹" }
local groups = {
    { count = 5 }, { count = 1 }, { count = "Empty", files = {} }, { count = 3, progress = { read = 1, parts = { 1, 0.5, 0 } } },
    { count = 1, progress = { read = 0, parts = { 0.4 } } }, { count = 128, progress = { read = 100, parts = { 1 } } },
}
-- Every size of card, from the smallest one that can be chosen (30 dp wide) to one of a large screen, on three screens.
local FEET = { "black", "seam", "seal", "centered", "lined", "framed", "graphite" }
local styled = {}
for _f, style in ipairs(FEET) do
    for _s, sc in ipairs({ 1, 2.12, 3 }) do
        scale = sc
        for w = 30, 219, 9 do
            for _r, ratio in ipairs({ 1.3, 1.5, 1.8 }) do
                for _n, text in ipairs(names) do
                    for _g, g in ipairs(groups) do
                        for _m, mark in ipairs({ false, "wand" }) do
                            local W = math.floor(w * sc)
                            local H = math.floor(W * ratio)
                            local what = style .. ": " .. text .. " " .. w .. "x" .. ratio .. " at " .. sc
                            local name, count, card = paint({ name = text, w = W, h = H, look = "mosaic", mark = mark or nil, icon = "folder",
                                count = g.count, progress = g.progress, files = g.files, foot = style })
                            local inset = style == "framed" and math.ceil(5 * sc) or 0
                            assert(foot.x == 100 and foot.w == W and foot.y + foot.h == 200 + H, "at the foot of the card: " .. what)
                            assert(foot.h <= H * 0.5 and foot.h <= math.ceil(80 * sc), "the covers have their part: " .. what)
                            if wide(text, math.ceil(10 * sc)) <= name.w - math.ceil(2 * sc) then assert(name.lines == 1, "one line, when it fits: " .. what) end
                            if g.files then assert(#covers == 0 and icons[1].name == "folder", "no book: the icon of what it is")
                            else
                                local c = covers[1]
                                assert(c.h == H - foot.h - inset and c.w == W - 2 * inset and c.x == 100 + inset and c.y == 200 + inset, "the covers take the rest: " .. what)
                            end
                            assert(name.x >= 0 and name.x + name.w <= W and name.y >= 0 and name.lines <= 2, "the name is inside: " .. what)
                            assert(name.y + name.h <= foot.h, "and not taller than the foot: " .. what)
                            local i = icons[#icons]
                            local longest = 0      -- (its longest word, in the smallest letters)
                            for word in text:gmatch("%S+") do longest = math.max(longest, wide(word, math.ceil(10 * sc))) end
                            local wand = i and i.name == "wand"
                            if mark and w >= 72 and not wand then
                                assert(longest > W - math.ceil(9 * sc) * 2 - math.ceil(14 * sc) - math.ceil(6 * sc) - math.ceil(2 * sc), "a card with room for it has the icon: " .. what)
                            end
                            if wand and longest > name.w - math.ceil(2 * sc) then
                                assert(longest > name.w + math.ceil(14 * sc) + math.ceil(6 * sc) - math.ceil(2 * sc), "no word is cut in two for the icon: " .. what)
                            end
                            if i and i.name == "wand" then
                                assert(i.name == "wand" and i.x >= 0 and i.y >= 0 and i.x + i.side <= name.x + name.w, "its icon: " .. what)
                            end
                            if seal then
                                styled.seal = true
                                assert(count and count.x == 0 and seal.x >= 0 and seal.x + seal.w <= W and seal.y >= 0, "the seal is inside: " .. what)
                                assert(seal.y + seal.h <= H - foot.h + name.y and seal.y < H - foot.h, "over the covers, and not over the name: " .. what)
                            elseif count then
                                assert(count.y >= name.y + name.h, "the count is under the name: " .. what)
                                assert(count.x + count.w <= W and count.y + count.h <= foot.h, "and inside: " .. what)
                                if w >= 100 then assert(not count.cut, "whole: " .. count.text .. " " .. what) end
                            else
                                assert(H < 130 * sc, "a card with room for it tells how many: " .. what)
                            end
                            if style == "seal" and w >= 85 and ratio == 1.5 then assert(seal, "the seal is there: " .. what) end
                            if style == "lined" and w >= 85 and ratio == 1.5 then
                                assert(count.x == name.x - (wand and math.ceil(14 * sc) + math.ceil(6 * sc) or 0) and frames == 1, "on the left, in its thin line: " .. what)
                            end
                            if style == "centered" and w >= 85 and ratio == 1.5 then
                                assert(math.abs(count.x + count.w / 2 - W / 2) <= 1, "in the middle: " .. what)
                                if not mark and g.count == 5 then assert(not (text == "Frank Herbert" and name.cut), "a name of two words is whole: " .. what) end
                            end
                            for _i, b in ipairs(bars) do
                                assert(b.x >= 0 and b.x + b.w <= W and b.y + b.h <= foot.h and b.y >= name.y + name.h, "the bar is inside and under the name: " .. what)
                                assert(not count or seal or b.x >= count.x + count.w and b.y >= count.y or b.y >= count.y + count.h * 0.8, "beside the count or under it: " .. what)
                                assert(g.count ~= 1, "one book has no bar")
                            end
                            assert(style ~= "seam" and style ~= "seal" or #bars == 0, "its bar is the line, and the seal has none")
                            assert((card.pin_inset or 0) == (style == "framed" and W >= math.ceil(60 * sc) and 9 or 0), "the pin is on the covers")
                        end
                    end
                end
            end
        end
    end
end
assert(styled.seal)

-- The line between covers and foot, as a bar: a piece for each book, whole when read.
scale = 2.12
local function seam(o)
    o.name, o.w, o.h, o.look, o.foot = "Duna", 254, 382, "mosaic", "seam"
    paint(o)
    local out = {}
    for _i, r in ipairs(rects) do if r.y < 14 then out[#out + 1] = r.color .. ":" .. r.x .. "+" .. r.w end end
    return table.concat(out, " ")
end
local got = seam({ count = 3, progress = { read = 1, parts = { 1, 0.5, 0 } } })
assert(got == "255:0+81 176:86+81 104:172+82", got)
got = seam({ count = 2 })
assert(got == "104:129+125", "nothing read: all of them grey (the first one starts at 0 and is not white): " .. got)
got = seam({ count = 1, progress = { read = 0, parts = { 0.5 } } })
assert(got == "255:0+127", "one book: as far as it goes: " .. got)
got = seam({ count = 128, progress = groups[6].progress })
assert(got == "255:0+254", "too many for pieces: only one bar: " .. got)
show = false
assert(seam({ count = 2 }) == "255:0+254", "the progress is turned off: only a line")
show = true
assert(seam({ count = "Empty", files = {} }) == "255:0+254", "no book: only a line")

-- On the e-reader of reference: a short name is large, a long one goes on two lines and is not cut, and the text stays at the same place.
scale = 2.12
local short = paint({ name = "Duna", w = 254, h = 382, count = 5, look = "mosaic" })
local long, under = paint({ name = "A Crônica do Matador do Rei", w = 254, h = 382, count = 3, progress = groups[4].progress, look = "mosaic" })
assert(short.lines == 1 and short.size == math.ceil(14 * scale), "large: " .. short.size)
assert(long.lines == 2 and not long.cut and long.size < short.size, "smaller, and whole")
assert(under.text == "1 of 3" and #bars == 1, "in few words, to leave room for the bar: " .. under.text)
local _name, wider = paint({ name = "Duna", w = 340, h = 510, count = 3, progress = groups[4].progress, look = "mosaic" })
assert(wider.text == "1 of 3 read" and #bars == 1, "all the words where there is room: " .. wider.text)
paint({ name = "Fantasy", w = 254, h = 382, count = 5, mark = "wand", look = "mosaic" })
assert(icons[1].name == "wand" and texts[1].x > icons[1].x + icons[1].side, "the icon of a genre is before its name")

-- The foot is kept: another repaint only puts it there again; what it says is part of its key. A card that was let go paints nothing.
local o = { name = "Duna", w = 254, h = 382, count = 3, look = "mosaic", files = { "a" } }
kept, drawn = {}, 0
local bb = { paintRect = function() end, paintBorder = function() end, blitFrom = function() end }
local function again(more) local c = {} for k, v in pairs(o) do c[k] = v end for k, v in pairs(more or {}) do c[k] = v end GroupFoot.build(c):paintTo(bb, 0, 0) return drawn end
assert(again() == 1 and again() == 1 and again({ files = { "b", "c" } }) == 1, "drawn once")
assert(again({ foot = "seam" }) == 2 and again({ foot = "seam" }) == 2, "each style has its own")
kept, drawn = {}, 1
again()
drawn = 1
assert(again({ name = "Dune" }) == 2 and again({ count = 4 }) == 3 and again({ mark = "wand" }) == 4 and again({ progress = groups[4].progress }) == 5
    and again({ progress = { read = 1, parts = { 1, 0.9, 0 } } }) == 6 and again({ h = 450 }) == 6 and again({ ground = "white" }) == 7 and again() == 7, "and again when it says something else")
local card = GroupFoot.build(o)
card:free()
covers = {}
card:paintTo(bb, 0, 0)
assert(#covers == 0, "let go: nothing is painted")

-- What is behind the card does not change its foot: as tall, at the same height, with the same things. The books of the pile take a
-- little of the width and of the top; the sheets, nothing.
do
    local function card_of(more)
        local c, at = { name = "Duna", w = 254, h = 382, count = 5, progress = groups[4].progress, files = { "a" }, look = "band", foot = "seal" }, {}
        for k, v in pairs(more) do c[k] = v end
        texts, covers, edges, sheets, kept = {}, {}, {}, nil, {}
        local made = GroupFoot.build(c)
        assert(made:getSize().w == c.w and made:getSize().h == c.h)
        made:paintTo({ paintRect = function(_, x, y, w, h) assert(x >= 0 and y >= 0 and x + w <= c.w and y + h <= c.h, "out of its place") end, paintBorder = function() end,
            paintRoundedRect = function() end, blitFrom = function(_, bb, x, y) at[#at + 1] = { x = x, y = y, w = bb.w, h = bb.h } end }, 0, 0)
        return at[1], made
    end
    local usual = card_of{}
    for n = 1, 6 do
        local behind = {}
        for i = 1, n do behind[i] = "b" .. i end
        local pile = card_of{ behind = behind }
        local seen = math.min(n, 2)
        assert(#edges == seen and edges[seen] == "b1", "the last one first: " .. table.concat(edges, " "))
        assert(pile.x == 0 and pile.y == usual.y and pile.h == usual.h and pile.w == 254 - 9 * seen, "the same foot, " .. n)
        assert(covers[1].y == 9 * seen and covers[1].y + covers[1].h == usual.y, "the cover under the edges")
    end
    card_of{ w = 150, h = 225, behind = { "b1", "b2", "b3" } }
    assert(#edges == 1, "a narrow card keeps its width for the name: " .. #edges)
    card_of{ w = 400, h = 600, behind = { "b1", "b2", "b3", "b4" } }
    assert(#edges == 3, "and a wide one shows three: " .. #edges)
    local paper = card_of{ sheets = true }
    assert(sheets.x == 0 and sheets.y == 0 and sheets.w == 254 and paper.y == usual.y and paper.h == usual.h and paper.w == 254, "the sheets are out of it")
end

-- How tall it is: low, as tall for every name that fits on one line (with or without an icon, whatever the count says), and a little more only for the
-- card of a name that does not.
do
    local function tall(more)
        local c = { name = "Duna", w = 256, h = 384, count = 3, look = "mosaic", foot = "black" }
        for k, v in pairs(more) do c[k] = v end
        paint(c)
        return foot.h / c.h
    end
    local usual = { black = 0.29, seam = 0.32, seal = 0.22, centered = 0.33, lined = 0.32, framed = 0.28, graphite = 0.28 }
    for style, most in pairs(usual) do
        local low = tall{ foot = style }
        assert(low <= most, style .. " is low: " .. low)
        for _i, g in ipairs(groups) do for _j, mark in ipairs({ false, "wand" }) do
            assert(tall{ foot = style, count = g.count, progress = g.progress, files = g.files, mark = mark or nil } == low, style .. ": as tall as the others")
        end end
        assert(tall{ foot = style, name = "Frank Herbert" } == low, style .. ": a name that gets smaller")
        local more = tall{ foot = style, name = "A Crônica do Matador do Rei" }
        assert(more > low and more < low + 0.08, style .. ": a little more for two lines: " .. more)
    end
    assert(tall{ w = 400, h = 600 } < 0.2, "and a large card has no more than it needs")
    -- (on a very small card, a name of two words is whole, and it is the count that goes)
    local name, count = paint({ name = "Bram Stoker", w = 130, h = 195, count = 1, look = "plain", foot = "black" })
    assert(name.lines == 2 and not name.cut and not count, "the name is whole")
    name, count = paint({ name = "Duna", w = 130, h = 195, count = 1, look = "plain", foot = "black" })
    assert(name.lines == 1 and count, "and a short one leaves room for the count")
    -- (the thin line is the only one of its foot: none between it and the covers, whatever the size of the card)
    local function over(style, w)
        paint({ name = "Duna", w = w, h = w * 1.5, count = 1, look = "plain", foot = style, ground = "black" })
        for _i, r in ipairs(rects) do if r.y == 0 and r.w == w then return true end end
        return false
    end
    for _i, w in ipairs({ 100, 130, 256 }) do assert(over("black", w) and not over("lined", w), "the line over it: " .. w) end
end

-- Its ground: white has black letters, and a black one white letters, by day and at night (when the foot is inverted whole, as the screen will
-- be). Graphite is always the same.
do
    local function colors(more)
        local c = { name = "Duna", w = 254, h = 382, count = 5, look = "mosaic", foot = "black", progress = groups[4].progress }
        for k, v in pairs(more) do c[k] = v end
        inverted = {}
        local _n, _c, card = paint(c)
        return card.v.paper, card.v.ink, #inverted
    end
    for _i, style in ipairs(FEET) do
        for _j, g in ipairs({ "black", "white" }) do
            ground = style == "graphite" and "black" or g
            local paper, ink, n = colors{ foot = style, ground = g }
            local dark = g == "black" or style == "graphite"
            assert(ink == (dark and 255 or 0) and paper == (style == "graphite" and 0x3C or dark and 0 or 255) and n == 0, style .. " on " .. g)
            night = true
            local paper_n, ink_n, n2 = colors{ foot = style, ground = g }
            assert(paper_n == paper and ink_n == ink and n2 >= 1, style .. " on " .. g .. " is the same at night")
            night = false
        end
    end
    -- (without an outline, a foot of the grey of the page still says where the card ends)
    line_w = 0
    for _i, c in ipairs({ { "white", false, true }, { "black", false, false }, { "black", true, true }, { "white", true, false } }) do
        ground, night = c[1], c[2]
        local n = 0
        GroupFoot.build({ name = "Duna", w = 254, h = 382, count = 5, files = { "a" }, look = "plain", foot = "black" })
            :paintTo({ paintRect = function() end, blitFrom = function() end, paintBorder = function() n = n + 1 end }, 0, 0)
        assert((n == 1) == c[3], c[1] .. (c[2] and " at night" or " by day"))
    end
    line_w, ground, night = 2, "black", false
end
print("ok")
