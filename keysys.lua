local refreshMarker = ...
if refreshMarker ~= "tickrate:fresh:v1" then
    local ok, err = pcall(function()
        local nonce = tostring(os.time()) .. "-" .. tostring(math.random(100000, 999999))
        local metadata = game:HttpGet("https://api.github.com/repos/sh5sui/tickrate-loader/commits/main?_tickrate=" .. nonce, true)
        local commit = game:GetService("HttpService"):JSONDecode(metadata)
        assert(type(commit) == "table" and type(commit.sha) == "string"
            and #commit.sha == 40 and commit.sha:match("^%x+$"),
            "Could not resolve the latest GitHub commit. GitHub may be rate limiting requests.")
        local latestUrl = "https://raw.githubusercontent.com/sh5sui/tickrate-loader/" .. commit.sha .. "/keysys.lua"
        local source = game:HttpGet(latestUrl, true)
        local latest, compileError = loadstring(source, "tickrate.keysys.latest")
        assert(latest, tostring(compileError))
        latest("tickrate:fresh:v1")
    end)
    if not ok then
        warn("tickrate.wip: Could not start the latest key system: " .. tostring(err))
    end
    return
end

local API = "https://hospitals-there-consultancy-residents.trycloudflare.com/v1/validate"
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
    local function openSession()
        local response = send({
            Url = API,
            Method = "POST",
            Headers = { ["Content-Type"] = "application/json" },
            Body = http:JSONEncode({ key = licenseKey, hwid = device }),
        })
        assert(type(response) == "table", "License service unavailable.")
        local status = tonumber(response.StatusCode or response.Status)
        local decoded, data = pcall(function() return http:JSONDecode(response.Body or "") end)
        if not decoded or type(data) ~= "table" then
            error("License service returned HTTP " .. tostring(status) .. ". Check the bot and tunnel address.")
        end
        assert(status == 200 and data.ok == true, tostring(data.error or "License validation failed."))
        assert(type(data.session) == "string", "Update the bot to enable private script delivery.")
        return data.session
    end
    local session = openSession()
    local contentUrl = API:gsub("/v1/validate/?$", "/v1/content")
    assert(contentUrl ~= API, "API must end in /v1/validate")
    local privateLoad
    privateLoad = function(asset, mode)
        local function fetch()
            return send({
                Url = contentUrl,
                Method = "POST",
                Headers = {
                    ["Content-Type"] = "application/json",
                    ["Authorization"] = "Bearer " .. session,
                },
                Body = http:JSONEncode({ asset = asset, hwid = device }),
            })
        end
        local response = fetch()
        if type(response) == "table" and tonumber(response.StatusCode or response.Status) == 401 then
            session = openSession()
            response = fetch()
        end
        assert(type(response) == "table" and tonumber(response.StatusCode or response.Status) == 200
            and type(response.Body) == "string", "Private download denied or unavailable: " .. tostring(asset))
        if mode == "raw" then return response.Body end
        local compiled, compileError = loadstring(response.Body, "tickrate.private." .. asset)
        assert(compiled, tostring(compileError))
        return compiled(privateLoad)
    end

    typewrite("[+] Authentication successful.\n")
    task.wait(2)
    rconsoledestroy()
    privateLoad("loader.lua")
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

