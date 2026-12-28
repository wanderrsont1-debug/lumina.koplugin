-- Run from the plugin folder: luajit tests/updater_test.lua
-- The updates from GitHub (lumina/data/updater.lua): which version is newer, what is taken as a release
-- and as a certificate, a package that is not right and the change of folder.
package.path = "./?.lua;" .. package.path

local function check(want, got) assert(got == want, tostring(got) .. "   and not   " .. tostring(want)) end
local base = os.tmpname()
os.remove(base)
local function sh(cmd) assert(os.execute(cmd) == 0, cmd) end
local function test(flag, path) return os.execute("test " .. flag .. " '" .. path .. "'") == 0 end
local function write(path, text)
    sh("mkdir -p '" .. path:match("^(.*)/") .. "'")
    local f = assert(io.open(path, "w"))
    f:write(text)
    f:close()
end
local function read(path)
    local f = io.open(path, "r")
    if not f then return nil end
    local text = f:read("*a")
    f:close()
    return text
end

-- ── What KOReader has ──
local DIR = base .. "/plugins/lumina.koplugin"
package.preload["logger"] = function() return { warn = function() end } end
package.preload["lumina.meta"] = function() return { DIR = DIR, REPO = "x/lumina.koplugin", BETA = "beta", VERSION = "1.1.0" } end
package.preload["libs/libkoreader-lfs"] = function()
    local function kind(path) return test("-d", path) and "directory" or test("-e", path) and "file" or nil end
    return {
        attributes = kind,
        symlinkattributes = function(path) return test("-L", path) and "link" or kind(path) end,
        dir = function(path)
            local pipe = io.popen("ls -a '" .. path .. "'")
            return function() return pipe:read("*l") end
        end,
    }
end
package.preload["ffi/util"] = function() return { purgeDir = function(dir)
    assert(dir:sub(1, #base) == base, dir)
    sh("rm -rf '" .. dir .. "'")
end } end
-- the package: a list of { path, text, mode }
local package_files, broken, full
package.preload["ffi/archiver"] = function()
    local Reader = {}
    Reader.__index = Reader
    function Reader:new() return setmetatable({}, Reader) end
    function Reader:open() return package_files ~= nil end
    function Reader:iterate()
        local i = 0
        return function()
            i = i + 1
            local f = package_files[i]
            if not f then self.err = broken return nil end
            return { path = f[1], mode = f[3] or "file", index = i }
        end
    end
    function Reader:extractToPath(path, to)
        if full then return false end
        for _i, f in ipairs(package_files) do if f[1] == path then write(to, f[2]) return true end end
    end
    function Reader:close() self.err = nil end
    return { Reader = Reader }
end
-- the network: https://… = { code, body or where it leads }
local web, asked = {}, {}
package.preload["socket"] = function() return { skip = function(n, ...) return select(n + 1, ...) end } end
package.preload["socket.url"] = function() return { absolute = function(_from, to) return to end } end
package.preload["socketutil"] = function() return { set_timeout = function() end, reset_timeout = function() end } end
package.preload["ssl.https"] = function() return { tcp = function(o)
    check("peer", o.verify)
    check("data/ca-bundle.crt", o.cafile)
    return function() return {} end
end } end
package.preload["socket.http"] = function() return { request = function(r)
    asked[#asked + 1] = r.url
    check("KOReader-Lumina", r.headers["User-Agent"])      -- (and nothing of who uses it)
    assert(r.redirect == false and r.create, "each stop checks its own certificate")
    local a = web[r.url]
    if not a then return nil, "timeout" end
    if a[1] == 200 then
        for i = 1, #a[2], 7 do assert(r.sink(a[2]:sub(i, i + 6))) end
        r.sink(nil)
    end
    return 1, a[1], { location = a[1] ~= 200 and a[2] or nil }
end } end
-- a sum that is easy to foresee: 64 digits out of the length
local function sumOf(text) return string.format("%064x", #text) end
package.preload["ffi/sha2"] = function() return { sha256 = function()
    local all = ""
    return function(c) if c then all = all .. c else return sumOf(all) end end
end } end
local answer
package.preload["rapidjson"] = function() return { decode = function(text) assert(text == "json", text) return answer end } end

local Updater = require("lumina.data.updater")

-- ── Which is newer ──
for _i, v in ipairs({ { "1.1.0", "1.0.0" }, { "1.10.0", "1.9.9" }, { "1.1.10", "1.1.9" }, { "2.0", "1.9.9" }, { "v1.1.1", "1.1.0" }, { "1.1.0.1", "1.1" } }) do
    check(true, Updater.isNewer(v[1], v[2]))
    check(false, Updater.isNewer(v[2], v[1]))
end
check(false, Updater.isNewer("1.1", "1.1.0"))
check(false, Updater.isNewer("1.1.0", "1.1.0"))

-- ── The notes ──
check("New\n• Cards of Home\n• See the page, in Settings", Updater.plain("## New\r\n\r\n- **Cards** of `Home`\n* See [the page](https://x.y/z), in *Settings*\n", 200))
check("", Updater.plain(nil, 200))
check("one two…", Updater.plain("one two three four", 11))          -- (a long paragraph is cut, not left out)
check("one\ntwo…", Updater.plain("one\ntwo three four", 9))
check("one\n…", Updater.plain("one\n- abcdefghijkl", 9))
check("one\ntwo\n…", Updater.plain("one\ntwo\nthree\nfour", 200, 2))
check("one\ntwo", Updater.plain("one\ntwo", 200, 2))
check("ação…", Updater.plain("ação é tudo", 8))                       -- (never in the middle of a letter)

-- ── Whose certificate ──
check(true, Updater.covers({ "*.github.com", "github.com" }, "api.github.com"))
check(true, Updater.covers({ "GitHub.com" }, "github.com"))
check(false, Updater.covers({ "*.github.com" }, "github.com"))
check(false, Updater.covers({ "*.github.com" }, "a.b.github.com"))
check(false, Updater.covers({ "github.com" }, "github.com.evil.org"))
check(false, Updater.covers({ "*.com" }, "github.com"))
check(false, Updater.covers(nil, "github.com"))

-- ── What is a release ──
local ZIP = "the package"
local LATEST, FILE, STORE = "https://api.github.com/repos/x/lumina.koplugin/releases/latest", "https://github.com/z.zip", "https://store.githubusercontent.com/z"
local function release(o)
    o = o or {}
    return { tag_name = o.tag or "v1.2.0", body = "What is new", assets = {
        { name = "other.zip", browser_download_url = "https://github.com/other" },
        { name = "lumina.koplugin.zip", browser_download_url = FILE, size = o.size or #ZIP, digest = o.digest or "sha256:" .. sumOf(ZIP) },
    } }
end
local function latest(code, value) web[LATEST] = { code, "json" } answer = value return Updater.latest() end
local info = assert(latest(200, release()))
check("1.2.0", info.version)
check(FILE, info.url)
check("What is new", info.notes)
local function why(want, _got, reason) check(nil, _got) check(want, reason) end
why("none", latest(404))
why("busy", latest(403))
why("offline", latest(500))
why("none", latest(200, { tag_name = "v1.2.0", assets = {} }))
why("none", latest(200, release{ tag = "beta" }))
why("damaged", latest(200, release{ digest = "md5:1" }))
web[LATEST] = nil
why("offline", Updater.latest())
-- its commit is told only when it is one: a release can also be made from the name of a branch
local A, B = ("a1"):rep(20), ("b2"):rep(20)
local told = release()
told.target_commitish = A:upper()
check(A, latest(200, told).commit)
told.target_commitish = "main"
check(nil, latest(200, told).commit)

-- ── What the beta is ──
local BRANCH = "https://api.github.com/repos/x/lumina.koplugin/branches/beta"
local INSIDE = "https://api.github.com/repos/x/lumina.koplugin/contents/_meta.lua?ref=" .. A
local function metaOf(version, commit)
    return 'local M = {\n    VERSION = "' .. version .. '",\n    COMMIT  = ("' .. (commit or "$Format:%H$") .. '"):match("^%x+$"),\n}\nreturn M\n'
end
local function branch(sha, message) return { name = "beta", commit = { sha = sha, commit = { message = message } } } end
local function beta(code, value, meta)
    web[BRANCH], web[INSIDE] = { code, "json" }, meta and { 200, meta } or { 404 }
    answer = value
    return Updater.beta()
end
local b = assert(beta(200, branch(A, "The folders have a timeline\n\nCo-Authored-By: x"), metaOf("1.3.0")))
check("1.3.0", b.version)
check(A, b.commit)
check(true, b.beta)
check("The folders have a timeline", b.notes)
check("https://github.com/x/lumina.koplugin/archive/" .. A .. ".zip", b.url)
check("lumina.koplugin-" .. A .. "/", b.root)
why("none", beta(404))                                          -- there is no such branch
why("busy", beta(403))
why("offline", beta(500))
why("offline", beta(200, nil))                                  -- an answer that is not JSON
for _i, bad in ipairs({ {}, { commit = "x" }, { commit = {} }, branch("a1b2"), branch(("zz"):rep(20)), branch(7), "text" }) do
    why("damaged", beta(200, bad, metaOf("1.3.0")))
end
for _i, meta in ipairs({ "", "return {}", 'VERSION = "next"', 'VERSION = ""', "<html>404</html>" }) do
    why("damaged", beta(200, branch(A), meta))
end
why("damaged", beta(200, branch(A)))                            -- a branch with no _meta.lua
check("", beta(200, branch(A), metaOf("1.3.0")).notes)

-- ── What each one is for who has a version ──
local function stable(v, c) return { version = v, commit = c } end
local function beta_(v, c) return { version = v, commit = c, beta = true } end
for i, c in ipairs({
    { "update", stable("1.2.0", A), "1.1.0" }, { "same", stable("1.2.0", A), "1.2.0", A }, { "older", stable("1.1.0", A), "1.2.0", B },
    { "same", stable("1.2.0", A), "1.2.0" }, { "same", stable("1.2.0"), "1.2.0", B },   -- (one of them does not say its commit)
    { "final", stable("1.2.0", A), "1.2.0", B },
    { "update", beta_("1.3.0", A), "1.2.0", B }, { "same", beta_("1.3.0", A), "1.3.0", A }, { "update", beta_("1.3.0", A), "1.3.0", B },
    { "update", beta_("1.3.0", A), "1.3.0" }, { "older", beta_("1.3.0", A), "1.3.1", B }, { "older", beta_("1.1.9", A), "1.1.10" },
}) do
    local got = Updater.step(c[2], c[3], c[4])
    assert(got == c[1], "case " .. i .. ": " .. tostring(got))
end

-- ── The package ──
local META = 'local M = {\n    VERSION = "1.2.0",\n}\nreturn M\n'
local function good()
    return { { "lumina.koplugin/", "", "directory" }, { "lumina.koplugin/_meta.lua", META }, { "lumina.koplugin/main.lua", "return 2" },
        { "lumina.koplugin/lumina/ui/a.lua", "return 2" } }
end
write(DIR .. "/_meta.lua", "old")
write(DIR .. "/main.lua", "return 1")
write(DIR .. "/lumina/gone.lua", "return 1")
write(DIR .. "/.git/HEAD", "mine")
web[FILE], web[STORE] = { 302, STORE }, { 200, ZIP }
local function refused(reason)
    why(reason, Updater.fetch(info))
    assert(not test("-e", DIR .. ".new") and not test("-e", DIR .. ".zip"), "nothing is left behind")
    check("return 1", read(DIR .. "/main.lua"))
end
package_files = good()
asked = {}
local folder = assert(Updater.fetch(info))
check(FILE .. " " .. STORE, table.concat(asked, " "))
check("return 1", read(DIR .. "/main.lua"))      -- (still the old one)
check(false, test("-e", DIR .. ".zip"))

for _i, bad in ipairs({ "lumina.koplugin/../../x.lua", "/etc/x", "other/x.lua", "lumina.koplugin//x", "lumina.koplugin/a\\b" }) do
    package_files = good()
    table.insert(package_files, 2, { bad, "return 3" })
    refused("damaged")
end
package_files = good()
table.insert(package_files, { "lumina.koplugin/x", "/etc", "link" })
refused("damaged")
package_files = good()
package_files[4][2] = "return ("                -- a file that does not load
refused("damaged")
package_files = good()
package_files[2][2] = META:gsub("1.2.0", "1.1.0")
refused("damaged")
package_files, broken = good(), "truncated"
refused("damaged")
package_files, broken = nil, nil
refused("damaged")
package_files = good()
web[STORE] = { 200, ZIP .. "!" }                -- another size
refused("damaged")
info.size = nil                                 -- another sum
refused("damaged")
web[STORE] = nil
refused("offline")
web[FILE] = { 302, "http://github.com/z.zip" }  -- out of HTTPS
refused("damaged")

web[FILE] = { 302, STORE }
web[STORE] = { 200, ZIP }
package_files = good()
full = true                                     -- no room for the files, and then not for the zip either
refused("disk")
full = false
local open = io.open
io.open = function(path, how)
    if how ~= "wb" then return open(path, how) end
    return { seek = function() end, close = function() return true end, write = function() return nil, "No space left on device" end }
end
refused("disk")
io.open = open

-- ── The package of a beta ──
-- It has no sum and another folder inside, and it has to say the commit that was asked for.
local CODELOAD = "https://codeload.github.com/x/lumina.koplugin/zip/" .. A
local function goodBeta(version, commit)
    local list = {}
    for i, f in ipairs(good()) do list[i] = { f[1]:gsub("^lumina%.koplugin/", b.root), f[2], f[3] } end
    list[2][2] = metaOf(version or "1.3.0", commit or A)
    return list
end
local release_info = info
info = b
web[b.url], web[CODELOAD] = { 302, CODELOAD }, { 200, "any package" }
package_files = goodBeta()
folder = assert(Updater.fetch(info))
check(metaOf("1.3.0", A), read(folder .. "/_meta.lua"))
check("return 1", read(DIR .. "/main.lua"))
package_files = goodBeta("1.3.0", B)            -- another commit
refused("damaged")
package_files = goodBeta()
package_files[2][2] = metaOf("1.3.0")           -- none
refused("damaged")
package_files = goodBeta("1.2.9")               -- another version
refused("damaged")
package_files = good()                          -- the folder of a release
refused("damaged")
package_files = goodBeta()
table.insert(package_files, 2, { b.root .. "../x.lua", "return 3" })
refused("damaged")
package_files = goodBeta()
package_files[4][2] = "return ("
refused("damaged")
package_files, broken = goodBeta(), "truncated"
refused("damaged")
package_files, broken = goodBeta(), nil
web[CODELOAD] = { 404 }
refused("none")
web[CODELOAD] = nil
refused("offline")
-- the release of the beta that is here: its sum, and also its commit
info = { version = "1.2.0", url = FILE, size = #ZIP, sha256 = sumOf(ZIP), commit = A, by_commit = true }
web[FILE], web[STORE] = { 302, STORE }, { 200, ZIP }
package_files = good()
refused("damaged")
package_files[2][2] = metaOf("1.2.0", A)
assert(Updater.fetch(info))
info, package_files = release_info, good()

-- ── The change of folder ──
web[FILE], web[STORE] = { 302, STORE }, { 200, ZIP }
folder = assert(Updater.fetch(info))
check(true, Updater.install(folder))
check("return 2", read(DIR .. "/main.lua"))
check("return 2", read(DIR .. "/lumina/ui/a.lua"))
check(nil, read(DIR .. "/lumina/gone.lua"))
check("mine", read(DIR .. "/.git/HEAD"))        -- (what is not of Lumina stays)
check("return 1", read(DIR .. ".old/main.lua")) -- (and the one before is at hand)
check(false, test("-e", DIR .. ".new"))

-- the new folder cannot be put in: the old one goes back to its place
local rename = os.rename
folder = assert(Updater.fetch(info))
write(DIR .. "/main.lua", "return 1")
os.rename = function(from, to) if from == folder then return nil, "no" end return rename(from, to) end
why("disk", Updater.install(folder))
os.rename = rename
check("return 1", read(DIR .. "/main.lua"))
check("mine", read(DIR .. "/.git/HEAD"))

-- a link to the folder where Lumina is written is left alone
sh("mv '" .. DIR .. "' '" .. base .. "/work' && ln -s '" .. base .. "/work' '" .. DIR .. "'")
folder = assert(Updater.fetch(info))
why("disk", Updater.install(folder))
check("return 1", read(base .. "/work/main.lua"))

sh("rm -rf '" .. base .. "'")
print("updater_test: ok")
