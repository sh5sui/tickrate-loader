local API = "https://api.nameify.cc/v1/validate"
local http = game:GetService("HttpService")
local send = request or http_request or (syn and syn.request)

local consoleOpen = false
local function openConsole()
    assert(type(rconsolecreate) == "function" and type(rconsoleprint) == "function",
        "Executor does not support rconsolecreate/rconsoleprint.")
    if not consoleOpen then
        rconsolecreate()
        consoleOpen = true
    end
    if type(rconsolesettitle) == "function" then rconsolesettitle("tickrate.wip") end
end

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
    local supplied = key or environment.key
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
        assert(type(rconsoleinput) == "function", "Executor does not provide rconsoleinput().")
        licenseKey = tostring(rconsoleinput() or ""):match("^%s*(.-)%s*$")
        typewrite("[*] Authenticating...\n")
    end
    assert(#licenseKey >= 16 and #licenseKey <= 128 and not licenseKey:find("%s"), "Invalid key format.")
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
        assert(type(data.session) == "string" and #data.session > 0, "Update the bot to enable private script delivery.")
        return data.session
    end
    local session = openSession()
    local contentUrl = API:gsub("/v1/validate/?$", "/v1/content")
    assert(contentUrl ~= API, "API must end in /v1/validate")
    local licenseApi = {}
    function licenseApi.Post(path, payload)
        assert(path == "/v1/chess/analyse", "Unsupported licensed API path.")
        assert(type(payload) == "table", "Expected API payload.")
        local body = {}
        for name, value in pairs(payload) do body[name] = value end
        body.hwid = device
        local function fetch()
            return send({
                Url = API:gsub("/v1/validate/?$", "") .. path,
                Method = "POST",
                Headers = {
                    ["Content-Type"] = "application/json",
                    ["Accept"] = "application/json",
                    ["User-Agent"] = "tickrate-rochess/1.0",
                    ["Authorization"] = "Bearer " .. session,
                },
                Body = http:JSONEncode(body),
            })
        end
        local response = fetch()
        if type(response) == "table" and tonumber(response.StatusCode or response.Status) == 401 then
            session = openSession()
            response = fetch()
        end
        return response
    end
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
        return compiled(privateLoad, licenseApi)
    end

    typewrite("[+] Authentication successful.\n")
    task.wait(2)
    if type(rconsoledestroy) == "function" then rconsoledestroy(); consoleOpen = false end
    privateLoad("loader.lua")
end

local ok, err = pcall(function()
    openConsole()
    authenticate()
end)
if not ok then
    warn("tickrate.wip: " .. tostring(err))
    pcall(function()
        openConsole()
        typewrite("[-] " .. tostring(err) .. "\n")
    end)
end
