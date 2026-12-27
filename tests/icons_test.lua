-- Run from the plugin folder: luajit tests/icons_test.lua
-- Every icon is in the same style, Lucide's: 24 x 24, black, stroke 2, round ends. And every icon the
-- code asks for is in icons/.
local HEAD = '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="%s" '
    .. 'stroke="black" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
local OUTLINE, FILLED = HEAD:format("none"), HEAD:format("black")
local SHAPES = { path = true, circle = true, rect = true, line = true, polyline = true, polygon = true, ellipse = true }
-- The marks of the two projects are not icons of the set.
local LOGOS = { lumina = true, koreader = true }
-- The same drawing with its inside in black: what is chosen, or the main button.
local FILL = { ["home-filled"] = "home", ["like-filled"] = "like", ["img-folder-fav-filled"] = "img-folder-fav", play = "play" }
-- Lines have no inside: the open Library is drawn with a thicker line.
local THICK = { ["my-books-filled"] = "3.2" }

local function read(path)
    local f = assert(io.open(path, "rb"), path)
    local s = f:read("*a")
    f:close()
    return s
end
local function lines(command)
    local p, out = io.popen(command), {}
    for line in p:lines() do out[#out + 1] = line end
    p:close()
    return out
end

local have, count = {}, 0
for _i, path in ipairs(lines("ls icons/*.svg")) do
    local name, svg = path:match("([^/]+)%.svg$"), read(path)
    have[name], count = true, count + 1
    if not LOGOS[name] then
        local head = FILL[name] and FILLED or OUTLINE
        if THICK[name] then head = head:gsub('stroke%-width="2"', 'stroke-width="' .. THICK[name] .. '"') end
        assert(svg:sub(1, #head) == head, name .. ": not in the style of the others (use tools/icon.sh)")
        local inside = svg:sub(#head + 1):match("^(.*)</svg>\n$")
        assert(inside and inside ~= "", name .. ": how it ends")
        assert(not inside:find("stroke%-") and not inside:find("style") and not inside:find("transform"), name .. ": a style of its own")
        for tag in inside:gmatch("<(%a+)") do assert(SHAPES[tag], name .. ": <" .. tag .. ">") end
        for paint in inside:gmatch('%f[%a]fill="([^"]*)"') do assert(paint == "black", name .. ": " .. paint) end
        assert(not inside:find('%f[%a]stroke="'), name .. ": a colour of its own")
    end
end
assert(count > 90, "the icons were read")

-- The icon picker shows them by subject: each one in a single place.
package.loaded["lumina.i18n"] = function(s) return s end
local seen = {}
for _i, theme in ipairs(dofile("lumina/data/icon_themes.lua").list()) do
    for _j, name in ipairs(theme.names) do
        assert(have[name], theme.title .. ": there is no " .. name)
        assert(not seen[name], name .. " is twice in lumina/data/icon_themes.lua")
        seen[name] = true
    end
end
for name in pairs(have) do assert(seen[name], name .. " has no subject in lumina/data/icon_themes.lua") end
for name, plain in pairs(FILL) do assert(have[name] and have[plain], name .. " and " .. plain) end

-- An action that was given an icon of an older version still finds its picture.
local renamed = assert(read("lumina/ui/action_icon.lua"):match("local RENAMED = (%b{})"))
for old, new in renamed:gmatch('%["([%w-]+)"%] = "([%w-]+)"') do
    assert(have[new] and not have[old], old .. " -> " .. new)
end

-- What the code asks for. In a list, the first that exists is used, so all of them have to be there.
local missing = {}
local function need(name, where)
    name = name:gsub("%.svg$", "")
    if not have[name] then missing[#missing + 1] = where .. ": " .. name end
end
for _i, path in ipairs(lines("find lumina main.lua -name '*.lua'")) do
    local code = read(path):gsub("%-%-[^\n]*", "")
    for name in code:gmatch('[iI]conWidget%(%s*"([%w-]+)"') do need(name, path) end
    for name in code:gmatch('customIcon%(%s*"([%w-]+)"') do need(name, path) end
    for name in code:gmatch('"(%w[%w-]*)%.svg"') do need(name, path) end
    for name in code:gmatch('%f[%w_]icon%s*=%s*"([%w-]+)"') do need(name, path) end
    for list in code:gmatch('%f[%w_]icon%s*=%s*(%b{})') do
        for name in list:gmatch('"([%w.-]+)"') do need(name, path) end
    end
    -- a list of icons by what they are for
    for list in code:gmatch('ICONS%s*=%s*(%b{})') do
        for name in list:gmatch('[%w_%]]%s*=%s*"([%w.-]+)"') do need(name, path) end      -- { goal = "target" }
        for name in list:gmatch('{%s*"[%w_]+",%s*"([%w.-]+)"%s*}') do need(name, path) end   -- { { "general", "settings-2" } }
    end
end
assert(#missing == 0, "not in icons/:\n" .. table.concat(missing, "\n"))
print("icons: " .. count .. " ok")
