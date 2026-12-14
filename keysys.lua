local refreshMarker = ...
if refreshMarker ~= "tickrate:fresh:v1" then
    local latestUrl = "https://raw.githubusercontent.com/sh5sui/tickrate.wip/refs/heads/main/keysys.lua"
    local ok, err = pcall(function()
        local nonce = tostring(os.time()) .. "-" .. tostring(math.random(100000, 999999))
        local source = game:HttpGet(latestUrl .. "?_tickrate=" .. nonce, true)
        local latest, compileError = loadstring(source, "tickrate.keysys.latest")
        assert(latest, tostring(compileError))
        latest("tickrate:fresh:v1")
    end)
    if not ok then
        warn("tickrate.wip: Could not start the latest key system: " .. tostring(err))
    end
    return
end

local API = "https://api.nameify.cc/v1/validate"
local LOADER = "https://raw.githubusercontent.com/sh5sui/tickrate.wip/refs/heads/main/loader.lua"
local http = game:GetService("HttpService")
local send = request or http_request or (syn and syn.request)

local function typewrite(text)
    for i = 1, #text do
        rconsoleprint(text:sub(i, i))
        task.wait(0.008)
    end
end

local function authenticate()
    assert(not API:find("YOUR%-LICENSE%-DOMAIN"), "Configure the license API URL first.")
    assert(type(send) == "function", "Executor does not provide an HTTP request function.")
    assert(type(gethwid) == "function", "Executor does not provide gethwid().")
    local device = tostring(gethwid())
    assert(#device >= 8 and #device <= 512, "Invalid device identifier.")
    local environment = type(getgenv) == "function" and getgenv() or _G
    local supplied = environment.key or key
    local automatic = type(supplied) == "string" and supplied:match("%S") ~= nil
    local licenseKey
    if automatic then
        licenseKey = supplied:match("^%s*(.-)%s*$")
        local started = os.clock()
        typewrite("[*] Authenticating...\n")
        task.wait(math.max(0, 3 - (os.clock() - started)))
    else
        typewrite("[+] tickrate.wip\n")
        typewrite("[*] License authentication\n")
        typewrite("[?] Enter your redeemed license key: ")
        licenseKey = rconsoleinput():match("^%s*(.-)%s*$")
        typewrite("[*] Authenticating...\n")
    end
    assert(#licenseKey >= 16 and #licenseKey <= 128, "Invalid key format.")
    local response = send({
        Url = API,
        Method = "POST",
        Headers = { ["Content-Type"] = "application/json" },
        Body = http:JSONEncode({ key = licenseKey, hwid = device }),
    })
    assert(type(response) == "table", "License service unavailable.")
    local decoded, data = pcall(function() return http:JSONDecode(response.Body or "") end)
    assert(decoded and type(data) == "table", "Invalid license service response.")
    assert(response.StatusCode == 200 and data.ok == true,
        tostring(data.error or "License validation failed."))
    typewrite("[+] Authentication successful.\n")
    task.wait(2)
    local source = game:HttpGet(LOADER .. "?t=" .. os.time())
    local compiled, err = loadstring(source)
    assert(compiled, tostring(err))
    rconsoledestroy()
    compiled()
end

rconsolecreate()
rconsolesettitle("tickrate.wip")
local ok, err = pcall(authenticate)
if not ok then
    warn("tickrate.wip: " .. tostring(err))
    pcall(function()
        typewrite("[-] " .. tostring(err) .. "\n")
        task.wait(5)
        rconsoledestroy()
    end)
end
