-- lumina/data/updater.lua — Lumina
-- New versions of Lumina, from GitHub (LuminaMeta.REPO). No UI: the screen (lumina/ui/update.lua)
-- asks what is out, and has it downloaded and put in. There are two channels:
--
--   Updater.latest()          the stable one, its last release -> { version, url, size, sha256, notes, commit },
--                             or nil and a reason
--   Updater.beta()            the branch LuminaMeta.BETA as it is now -> { version, url, root, notes, commit,
--                             beta = true }, or nil and a reason
--   Updater.step(info, version, commit) -> what `info` is for who has this version, made from this commit:
--                             "same"    it is what they have
--                             "update"  it is newer; for a beta, also another one with the same number
--                             "final"   the release of the version they have a beta of
--                             "older"   they have a newer one: a beta before its release, or the beta was left behind
--   Updater.isNewer(a, b)     -> whether version `a` came after `b`
--   Updater.plain(notes, max, most) -> the notes as plain text, cut when they are long
--   Updater.fetch(info)       -> the new folder, downloaded and checked, or nil and a reason
--   Updater.install(folder)   -> true, or nil and a reason; KOReader has to restart after it
--
-- Reasons: "offline", "unsafe" (the certificate), "busy" (GitHub's limit), "none" (no release, or no
-- beta branch), "damaged" (what came is not what was asked for), "disk".
--
-- A release has the tag vX.Y.Z and carries lumina.koplugin.zip (tools/release.sh makes both).
-- A beta is no release: GitHub makes the package out of the branch, and it has no sum to compare. What
-- stands for it is the commit: it is asked for by its number, and the package has to say the same one
-- (LuminaMeta.COMMIT). By that number a device also knows that it has the last beta, or that the release
-- is the beta it has: what was just put in is never offered again.
-- Nothing is touched until the whole package is here and checked: its size and SHA-256, or its commit, the
-- certificate of every server on the way, the version inside and that every file loads. Then the
-- folder is swapped; the one that was in use stays beside it, as lumina.koplugin.old.
-- KOReader requires are lazy, so the pure helpers can run on their own.

local logger     = require("logger")
local LuminaMeta = require("lumina.meta")

local Updater = {}

local PACKAGE  = "lumina.koplugin.zip"
local ROOT     = "lumina.koplugin/"      -- the folder inside the package of a release
local CA_FILE  = "data/ca-bundle.crt"    -- KOReader's own list, relative to its folder
local MAX_JSON = 512 * 1024
local MAX_ZIP  = 64 * 1024 * 1024

local function failed(reason, detail)
    logger.warn("Lumina: update:", reason, detail or "")
    return nil, reason
end

-- ── Versions ────────────────────────────────────────────────────────────────

local function numbers(version)
    local list = {}
    for n in tostring(version or ""):gmatch("%d+") do list[#list + 1] = tonumber(n) end
    return list
end

function Updater.isNewer(a, b)
    local x, y = numbers(a), numbers(b)
    for i = 1, math.max(#x, #y) do
        local m, n = x[i] or 0, y[i] or 0
        if m ~= n then return m > n end
    end
    return false
end

-- A commit written whole, in small letters, or nil.
local function commitOf(text)
    text = type(text) == "string" and text:lower() or ""
    return #text == 40 and text:match("^%x+$") or nil
end

function Updater.step(info, version, commit)
    if Updater.isNewer(version, info.version) then return "older" end
    if Updater.isNewer(info.version, version) then return "update" end
    if info.commit and info.commit == commit then return "same" end
    if info.beta then return "update" end
    -- the same number: another one only when both say which commit they are
    return info.commit and commit and "final" or "same"
end

-- The notes of a release, written in Markdown, as plain text of about `max` bytes and at most `most`
-- lines: whole lines, then whole words of the first one that does not fit.
function Updater.plain(text, max, most)
    local lines, size = {}, 0
    for line in (tostring(text or ""):gsub("\r", "") .. "\n"):gmatch("(.-)\n") do
        line = line:gsub("^%s*#+%s*", ""):gsub("^%s*[%-%*]%s+", "• "):gsub("%[([^%]]*)%]%([^%)]*%)", "%1")
            :gsub("[%*`]", ""):gsub("%s+$", "")
        if line ~= "" then
            local room = #lines < (most or math.huge) and max - size or 0
            if #line > room then
                local cut = line:sub(1, room):match("^(.*%S)%s")
                lines[#lines + 1] = cut and cut ~= "•" and cut .. "…" or "…"
                break
            end
            lines[#lines + 1] = line
            size = size + #line
        end
    end
    return table.concat(lines, "\n")
end

-- What the answer of GitHub says of a release, or nil and a reason.
function Updater.read(release)
    if type(release) ~= "table" or type(release.tag_name) ~= "string" then return nil, "none" end
    local version = release.tag_name:match("^v?(%d+[%d%.]*)$")
    for _i, asset in ipairs(type(release.assets) == "table" and release.assets or {}) do
        if version and asset.name == PACKAGE and type(asset.browser_download_url) == "string" then
            local digest = type(asset.digest) == "string" and asset.digest:match("^sha256:(%x+)$")
            -- without the sum there is no telling whether what comes is the release
            if not digest or #digest ~= 64 then return nil, "damaged" end
            return {
                version = version, url = asset.browser_download_url, size = tonumber(asset.size),
                sha256 = digest:lower(), notes = type(release.body) == "string" and release.body or "",
                commit = commitOf(release.target_commitish),
            }
        end
    end
    return nil, "none"
end

-- What the answers of GitHub say of the beta: the branch, and the _meta.lua that is in it. Or nil and a reason.
function Updater.readBeta(branch, meta)
    local head = type(branch) == "table" and type(branch.commit) == "table" and branch.commit or {}
    local commit = commitOf(head.sha)
    local version = type(meta) == "string" and meta:match('VERSION%s*=%s*"(%d+[%d%.]*)"')
    if not commit or not version then return nil, "damaged" end
    local message = type(head.commit) == "table" and head.commit.message
    return {
        beta = true, version = version, commit = commit,
        url = "https://github.com/" .. LuminaMeta.REPO .. "/archive/" .. commit .. ".zip",
        root = LuminaMeta.REPO:match("[^/]+$") .. "-" .. commit .. "/",
        -- (the first line of the commit says what changed; the rest is for who writes the code)
        notes = type(message) == "string" and message:match("^[^\r\n]*") or "",
    }
end

-- ── The network ─────────────────────────────────────────────────────────────

-- Whether a certificate's names (its dNSName list) cover `host`. "*" stands for one part only.
function Updater.covers(names, host)
    host = tostring(host or ""):lower()
    local rest = host:match("^[^.]+%.(.+)$")
    for _i, name in ipairs(names or {}) do
        name = tostring(name):lower()
        if name == host then return true end
        local wild = name:match("^%*%.(.+%..+)$")
        if wild and wild == rest then return true end
    end
    return false
end

-- How LuaSocket connects to `host`. The HTTPS of KOReader takes any certificate unless told not to,
-- and in some versions never looks at whose it is: what comes here is run as code, so it must do both.
local function connector(host)
    local make = require("ssl.https").tcp{ verify = "peer", cafile = CA_FILE }
    return function()
        local conn = make()
        local connect = conn.connect
        function conn:connect(...)
            local ok, err = connect(self, ...)
            if not ok then return nil, err end
            local cert = self.sock:getpeercertificate()
            local names = cert and (cert:extensions() or {})["2.5.29.17"]
            if not Updater.covers(names and names.dNSName, host) then
                self.sock:close()
                return nil, "certificate of another site"
            end
            return ok
        end
        return conn
    end
end

-- One GET, following where it leads (each stop with its own certificate check). `newSink` makes the
-- ltn12 sink, new for each stop. Returns true, or nil and a reason.
local function get(url, newSink, accept, total)
    local http, socket, socketutil = require("socket.http"), require("socket"), require("socketutil")
    for _i = 1, 5 do
        local host = url:match("^https://([%w%.%-]+)/")
        if not host then return failed("damaged", "address: " .. url) end
        local ok, code, headers = pcall(function()
            socketutil:set_timeout(8, total)
            return socket.skip(1, http.request{
                url = url, method = "GET", redirect = false, create = connector(host), sink = newSink(),
                headers = { ["User-Agent"] = "KOReader-Lumina", ["Accept"] = accept },
            })
        end)
        socketutil:reset_timeout()
        if not ok or type(code) ~= "number" then
            local why = tostring(code)
            return failed(why:find("certificate", 1, true) and "unsafe" or "offline", why)
        end
        if code == 200 then return true end
        local to = code >= 301 and code <= 308 and headers and headers.location
        if not to then
            return failed(code == 404 and "none" or (code == 403 or code == 429) and "busy" or "offline", "HTTP " .. code)
        end
        url = require("socket.url").absolute(url, to)
    end
    return failed("offline", "too many redirects")
end

-- A sink that gives each piece to `take`, up to `max` bytes and `seconds` in all.
local function limited(take, max, seconds)
    local size, start = 0, os.time()
    return function(chunk)
        if chunk then
            size = size + #chunk
            if size > max then return nil, "too large" end
            if os.time() - start > seconds then return nil, "too slow" end
            take(chunk)
        end
        return 1
    end
end

-- What GitHub answers about the repository, as text. Or nil and a reason.
local function ask(path, accept)
    if not LuminaMeta.REPO then return failed("none", "no repository") end
    local chunks
    local ok, why = get("https://api.github.com/repos/" .. LuminaMeta.REPO .. path, function()
        chunks = {}
        return limited(function(c) chunks[#chunks + 1] = c end, MAX_JSON, 15)
    end, accept or "application/vnd.github+json", 15)
    if not ok then return nil, why end
    return table.concat(chunks)
end

local function askTable(path)
    local text, why = ask(path)
    if not text then return nil, why end
    local ok, answer = pcall(function() return require("rapidjson").decode(text) end)
    if not ok or answer == nil then return failed("offline", "answer: " .. tostring(answer)) end
    return answer
end

function Updater.beta()
    if not LuminaMeta.BETA then return failed("none", "no beta branch") end
    local branch, why = askTable("/branches/" .. LuminaMeta.BETA)
    if not branch then return nil, why end
    local commit = type(branch) == "table" and type(branch.commit) == "table" and commitOf(branch.commit.sha)
    if not commit then return failed("damaged", "a branch with no commit") end
    -- (by its commit: the branch can move between one request and the next)
    local meta, reason = ask("/contents/_meta.lua?ref=" .. commit, "application/vnd.github.raw+json")
    if not meta then return nil, reason == "none" and "damaged" or reason end
    local info
    info, reason = Updater.readBeta(branch, meta)
    if not info then return failed(reason, "beta " .. commit) end
    return info
end

function Updater.latest()
    local release, why = askTable("/releases/latest")
    if not release then return nil, why end
    local info, reason = Updater.read(release)
    if not info then return failed(reason, "release " .. tostring(type(release) == "table" and release.tag_name)) end
    return info
end

-- ── The package ─────────────────────────────────────────────────────────────

local function mode(path) return require("libs/libkoreader-lfs").attributes(path, "mode") end

local function remove(path)
    if mode(path) == "directory" then require("ffi/util").purgeDir(path) else os.remove(path) end
end

local function download(info, path)
    local file, err = io.open(path, "wb")
    if not file then return failed("disk", err) end
    local sum, size, unwritten
    local ok, why = get(info.url, function()
        file:seek("set", 0)
        sum, size = require("ffi/sha2").sha256(), 0
        return limited(function(c)
            sum(c)
            size = size + #c
            local wrote, reason = file:write(c)
            if not wrote then unwritten = reason or "?" error(unwritten) end
        end, MAX_ZIP, 180)
    end, "application/octet-stream", 180)
    local closed = file:close()
    if unwritten or ok and not closed then return failed("disk", unwritten or "could not write " .. path) end
    if not ok then return nil, why end
    if info.size and size ~= info.size then return failed("damaged", size .. " bytes and not " .. info.size) end
    if not info.beta and sum() ~= info.sha256 then return failed("damaged", "SHA-256") end
    return true
end

-- Where a file of the package goes, under the new folder: nil for a name that leads out of it.
-- `root`: the folder that is in the package, when it is not the one of a release.
function Updater.inside(name, root)
    root = root or ROOT
    if name:sub(1, #root) ~= root then return nil end
    local rel = name:sub(#root + 1)
    if rel == "" or rel:find("\\", 1, true) or rel:sub(1, 1) == "/" then return nil end
    for part in rel:gmatch("[^/]+") do if part == ".." or part == "." then return nil end end
    return rel
end

local function unpackTo(path, folder, info)
    local version = info.version
    local reader = require("ffi/archiver").Reader:new()
    if not reader:open(path) then return failed("damaged", "not a zip") end
    local why
    for entry in reader:iterate() do
        if entry.mode ~= "directory" then
            local rel = entry.mode == "file" and Updater.inside(entry.path, info.root)
            local to = rel and (folder .. "/" .. rel)
            if not to then why = "name: " .. entry.path break end
            if not reader:extractToPath(entry.path, to) then      -- (what was asked of it is there: it is the device that has no room)
                local err = reader.err
                reader:close()
                return failed("disk", "could not unpack " .. entry.path .. ": " .. tostring(err))
            end
            if to:match("%.lua$") then
                local ok, err = loadfile(to)
                if not ok then why = err break end
            end
        end
    end
    why = why or reader.err     -- (a zip cut short ends the loop as a whole one does)
    reader:close()
    if why then return failed("damaged", why) end
    local meta = io.open(folder .. "/_meta.lua", "r")
    local text = meta and meta:read("*a") or ""
    if meta then meta:close() end
    if mode(folder .. "/main.lua") ~= "file" or text:match('VERSION%s*=%s*"([^"]+)"') ~= version then
        return failed("damaged", "it is not version " .. version)
    end
    -- One that is told by its commit (a beta, or the release of the beta that is here) has to be that one:
    -- otherwise it would be offered again as soon as it was in.
    if info.by_commit or info.beta then
        local commit = text:match('COMMIT%s*=%s*%("(%x+)"%)')
        if commit ~= info.commit then return failed("damaged", "it is not commit " .. tostring(info.commit)) end
    end
    return true
end

-- Everything is made beside the plugin's folder, so that putting it in is only a change of name.
-- KOReader takes no notice of these: their names do not end in .koplugin.
function Updater.fetch(info)
    local folder, zip = LuminaMeta.DIR .. ".new", LuminaMeta.DIR .. ".zip"
    remove(folder)
    remove(zip)
    local done, ok, why = pcall(function()
        local got, reason = download(info, zip)
        if not got then return nil, reason end
        return unpackTo(zip, folder, info)
    end)
    os.remove(zip)
    if done and ok then return folder end
    remove(folder)
    if not done then return failed("disk", ok) end
    return nil, why
end

function Updater.install(folder)
    local lfs = require("libs/libkoreader-lfs")
    local dir, old = LuminaMeta.DIR, LuminaMeta.DIR .. ".old"
    -- A link leads to a folder that is somebody's work, not an installed copy.
    if lfs.symlinkattributes(dir, "mode") ~= "directory" then
        remove(folder)
        return failed("disk", dir .. " is not a folder")
    end
    remove(old)
    local ok, err = os.rename(dir, old)
    if ok then
        ok, err = os.rename(folder, dir)
        if not ok then os.rename(old, dir) end
    end
    if not ok then
        remove(folder)
        return failed("disk", err)
    end
    -- What stands in the folder and is not of Lumina (a file of yours, a .git) goes along. Only there: in the
    -- folders of Lumina there is no telling a file of yours from one that this version left out.
    for name in lfs.dir(old) do
        if name ~= "." and name ~= ".." and not mode(dir .. "/" .. name) then
            os.rename(old .. "/" .. name, dir .. "/" .. name)
        end
    end
    return true
end

return Updater
