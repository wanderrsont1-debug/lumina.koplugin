-- Run from the plugin folder: luajit tests/modules_test.lua
-- What a file calls in another one has to be there. The other tests put small pieces in the place of the modules, so a function
-- that was taken away while something still called it would only be seen on the device.
-- Seen here: Module.name and Module:name, when the module comes from require, pcall(require, …) or package.loaded, and the names
-- in Module[ … "name" … ].

-- The code without its comments, and with the texts empty when `bare`
local function strip(code, bare)
    local out, at = {}, 1
    while at <= #code do
        local s = code:find("[-\"'%[]", at)
        if not s then out[#out + 1] = code:sub(at) break end
        out[#out + 1] = code:sub(at, s - 1)
        local c, e = code:sub(s, s), nil
        if code:find("^%-%-%[%[", s) then e = select(2, code:find("]]", s, true)) at = e + 1
        elseif code:find("^%-%-", s) then at = code:find("\n", s, true) or #code + 1
        elseif code:find("^%[%[", s) then e = select(2, code:find("]]", s, true)) out[#out + 1] = bare and '""' or code:sub(s, e) at = e + 1
        elseif c == '"' or c == "'" then
            e = s + 1
            while code:sub(e, e) ~= c do e = e + (code:sub(e, e) == "\\" and 2 or 1) end
            out[#out + 1] = bare and '""' or code:sub(s, e)
            at = e + 1
        else out[#out + 1] = c at = s + 1 end
    end
    return table.concat(out)
end

-- Which module each name of a file stands for: { name = { ["lumina.ui.toast"] = true } }
local function aliases(code)
    local out = {}
    local function add(name, module) out[name] = out[name] or {} out[name][module] = true end
    for line in code:gmatch("[^\n]+") do
        for name, module in line:gmatch('([%w_]+)%s*=%s*require%s*%(?%s*"(lumina%.[%w_.]+)"%s*%)?%s*%f[^%s.:(]') do add(name, module) end
        for name, module in line:gmatch('([%w_]+)%s*=%s*require%s*%(?%s*"(lumina%.[%w_.]+)"%s*%)?%s*$') do add(name, module) end
        for name, module in line:gmatch('([%w_]+)%s*=%s*pcall%(require,%s*"(lumina%.[%w_.]+)"') do add(name, module) end
        for name, module in line:gmatch('([%w_]+)%s*=%s*package%.loaded%["(lumina%.[%w_.]+)"%]') do add(name, module) end
        -- local A, B = require("a"), require("b")
        local names, values = line:match("local%s+([%w_,%s]+)=%s*(require.*)$")
        if names and names:find(",") then
            local modules = {}
            for module in values:gmatch('require%(?%s*"([%w_./]+)"%)?') do modules[#modules + 1] = module end
            local i = 0
            for name in names:gmatch("[%w_]+") do
                i = i + 1
                if modules[i] and modules[i]:find("^lumina%.") then add(name, modules[i]) end
            end
        end
    end
    return out
end

-- The names a module gives, or nil when it does not give a table that is written here
local function given(code)
    local own = code:match("\nreturn%s+([%w_]+)%s*$")
    if not own then return end
    local out = {}
    for name in code:gmatch("function%s+" .. own .. "[.:]([%w_]+)") do out[name] = true end
    for name in code:gmatch("%f[%w_]" .. own .. "%.([%w_]+)%s*[,=]") do out[name] = true end
    local body = code:match("local%s+" .. own .. "%s*=%s*[%w_.:]*(%b{})")
    for name in (body or ""):gmatch("([%w_]+)%s*=") do out[name] = true end
    -- (a class of KOReader has what that one gives, too: init, new, paintTo…)
    return out, code:find("local%s+" .. own .. "%s*=%s*[%w_]+:extend") ~= nil or code:find("setmetatable%(" .. own) ~= nil
end

-- What `code` calls and is not there: a list of "module.name". `read(module)` gives the code of a module.
local function missing(code, read)
    local out, known = {}, {}
    local full, bare = strip(code), strip(code, true)
    local function look(module, name)
        if not known[module] then
            local text = read(module)
            local names, class = nil, nil
            if text then names, class = given(strip(text, true)) end
            known[module] = { names = names, class = class, gone = text == nil }
        end
        local k = known[module]
        if k.gone then out[#out + 1] = module .. " (no such file)"
        elseif k.names and not k.class and not k.names[name] then out[#out + 1] = module .. "." .. name end
    end
    for name, modules in pairs(aliases(full)) do
        for module in pairs(modules) do
            for used in bare:gmatch("%f[%w_.]" .. name .. "[.:]([%a_][%w_]*)") do look(module, used) end
            for inside in full:gmatch("%f[%w_.]" .. name .. "(%b[])") do
                for used in inside:gmatch('"([%a_][%w_]*)"%s*%f[%]%s]') do
                    if not inside:find('==%s*"' .. used .. '"') then look(module, used) end
                end
            end
        end
    end
    for module, used in full:gmatch('require%(?"(lumina%.[%w_.]+)"%)?%s*[.:]([%a_][%w_]*)') do look(module, used) end
    for module, used in full:gmatch('package%.loaded%["(lumina%.[%w_.]+)"%]%s*[.:]([%a_][%w_]*)') do look(module, used) end
    return out
end

do      -- (the reader itself first)
    local code = [==[
        local A = require("lumina.a")   -- A.comment()
        local ok, B = pcall(require, "lumina.a")
        local C, D = require("ui/other"), require("lumina.a")
        local E = package.loaded["lumina.a"]
        A.one() A.two() B:three() C.free() D.four() if E then E.five() end
        A[left and "one" or "six"]() print("A.text()") require("lumina.a").seven()
    ]==]
    local got = missing(code, function() return "local M = { two = 1 }\nfunction M.one() end\nreturn M\n" end)
    table.sort(got)
    assert(table.concat(got, " ") == "lumina.a.five lumina.a.four lumina.a.seven lumina.a.six lumina.a.three", table.concat(got, " "))
end

local function read(path)
    local f = io.open(path)
    if not f then return end
    local text = f:read("*a")
    f:close()
    return text
end
local function moduleOf(module)
    if module == "lumina.meta" then return read("_meta.lua") end      -- (main.lua gives it that name)
    return read(module:gsub("%.", "/") .. ".lua")
end

local wrong, files, seen = {}, 0, 0
local names = io.popen("find lumina main.lua -name '*.lua' -not -path '*/quotes/*' -not -path '*/vendor/*'")
for name in names:lines() do
    local code = read(name)
    files = files + 1
    for _alias in pairs(aliases(strip(code))) do seen = seen + 1 end
    for _i, what in ipairs(missing(code, moduleOf)) do wrong[#wrong + 1] = name .. " calls " .. what end
end
names:close()
assert(files > 150 and seen > 800, files .. " files, " .. seen .. " modules in them")
table.sort(wrong)
assert(#wrong == 0, "\n" .. table.concat(wrong, "\n"))
print("ok")
