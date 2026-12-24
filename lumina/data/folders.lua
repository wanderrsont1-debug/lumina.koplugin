-- lumina/data/folders.lua — Lumina
-- How the books are kept in folders, worked out from their paths alone (nothing is read from the disk here), for the
-- two ways of showing the folders that are not one inside the other: "Continue and folders" on Home
-- (ui/home_folders.lua) and the index of the Library (ui/folder_index.lua).
--
-- In both, a folder that holds nothing but another folder (Author / Series / books) is gone through: opening the
-- author shows the books, and Back returns to where the author was.
--
--   Folders.split(root, files, volume)  -> folders, loose. The folders right under `root`, by name, each one
--                                          { name, path, inner, open, files }: open is the folder its books are in
--                                          and inner its name, when there were folders to go through; files, all its
--                                          books, by volume (volume(file): a number or nil). loose: the books that
--                                          are in no folder, as they came
--   Folders.through(path, files)        -> open, inner
--   Folders.up(root, path, files)       -> the folder Back goes to from `path`: never above root, and not one that
--                                          was gone through
--   Folders.trail(root, path)           -> "Author  ›  Series"

local Alphabet = require("lumina.data.alphabet")

local Folders = {}

-- A home folder that was saved with a "/" at its end gives paths with "//".
local function clean(path)
    if path:find("//", 1, true) then path = path:gsub("//+", "/") end
    return path
end

-- What comes after the folder `path` in `file`, or nil when it is not in it.
local function inside(path, file)
    file = clean(file)
    local prefix = path .. "/"
    return file:sub(1, #prefix) == prefix and file:sub(#prefix + 1) or nil
end

function Folders.through(path, files)
    local inner
    while true do
        local only
        for _i, file in ipairs(files) do
            local rest = inside(path, file)
            if rest then
                local name = rest:match("^([^/]+)/")
                if not name or (only and name ~= only) then return path, inner end
                only = name
            end
        end
        if not only then return path, inner end
        path, inner = path .. "/" .. only, only
    end
end

-- By the folder they are in, then by volume, then by name.
local function inOrder(path, files, volume)
    local key = {}
    for _i, file in ipairs(files) do
        local rest = inside(path, file) or file
        key[file] = { dir = Alphabet.key(rest:match("^(.*)/") or ""), n = tonumber(volume and volume(file)) or math.huge,
            name = Alphabet.key(rest:match("[^/]+$") or rest) }
    end
    table.sort(files, function(a, b)
        local x, y = key[a], key[b]
        if x.dir ~= y.dir then return x.dir < y.dir end
        if x.n ~= y.n then return x.n < y.n end
        if x.name ~= y.name then return x.name < y.name end
        return a < b
    end)
    return files
end

function Folders.split(root, files, volume)
    local folders, by_name, loose = {}, {}, {}
    for _i, file in ipairs(files) do
        local rest = inside(root, file)
        local name = rest and rest:match("^([^/]+)/")
        if name then
            local f = by_name[name]
            if not f then
                f = { name = name, path = root .. "/" .. name, files = {} }
                by_name[name] = f
                folders[#folders + 1] = f
            end
            f.files[#f.files + 1] = file
        elseif rest then
            loose[#loose + 1] = file
        end
    end
    for _i, f in ipairs(folders) do
        f.open, f.inner = Folders.through(f.path, f.files)
        inOrder(f.path, f.files, volume)
    end
    table.sort(folders, function(a, b)
        local x, y = Alphabet.key(a.name), Alphabet.key(b.name)
        if x ~= y then return x < y end
        return a.name < b.name
    end)
    return folders, loose
end

function Folders.up(root, path, files)
    if path:sub(1, #root + 1) ~= root .. "/" then return root end
    local parent = path
    repeat
        parent = parent:match("^(.*)/[^/]*$") or root
        if #parent <= #root then return root end
    until Folders.through(parent, files) == parent
    return parent
end

function Folders.trail(root, path)
    if path:sub(1, #root + 1) ~= root .. "/" then return path:match("[^/]+$") or path end
    return (path:sub(#root + 2):gsub("/", "  \u{203A}  "))
end

return Folders
