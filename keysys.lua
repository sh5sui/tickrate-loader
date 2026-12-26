local environment = type(getgenv) == "function" and getgenv() or _G
local previous = environment.TickrateLoaderState
if type(previous) == "table" and previous.busy then
    warn("tickrate.wip: loader already starting; use the existing authentication console.")
    return
end
local state = {busy=true, stage="starting", consoleOpen=type(previous)=="table" and previous.consoleOpen==true}
environment.TickrateLoaderState = state
local traceLines = {}
local function stage(name)
    state.stage = name
    local line = string.format("%.3f %s", os.clock(), name)
    table.insert(traceLines, line)
    if #traceLines > 100 then table.remove(traceLines, 1) end
    if type(writefile) == "function" then
        pcall(writefile, "tickrate-loader.log", table.concat(traceLines, "\n") .. "\n")
    end
end
stage("loader entered")
local API = "https://api.nameify.cc/v1/validate"
local http = game:GetService("HttpService")
local send = request or http_request or (syn and syn.request)

local consoleOpen = state.consoleOpen
local function openConsole()
    assert(type(rconsolecreate) == "function" and type(rconsoleprint) == "function",
        "Executor does not support rconsolecreate/rconsoleprint.")
    if not consoleOpen then
        stage("console create begin")
        rconsolecreate()
        consoleOpen = true
        state.consoleOpen = true
        stage("console create complete")
    end
    if type(rconsolesettitle) == "function" then rconsolesettitle("tickrate.wip") end
    stage("console ready")
end

local function typewrite(text)
    for i = 1, #text, 3 do
        rconsoleprint(text:sub(i, i + 2))
        task.wait(0.024)
    end
end

local function authenticate()
    assert(not API:find("YOUR%-LICENSE%-DOMAIN"), "Configure the license API URL first.")
    assert(type(send) == "function", "Executor does not provide an HTTP request function.")
    assert(type(gethwid) == "function", "Executor does not provide gethwid().")
    stage("device identifier begin")
    local device = tostring(gethwid())
    stage("device identifier complete")
    assert(#device >= 8 and #device <= 512, "Invalid device identifier.")
    local supplied = key or environment.key
    local automatic = type(supplied) == "string" and supplied:match("%S") ~= nil
    local licenseKey
    if automatic then
        licenseKey = supplied:match("^%s*(.-)%s*$")
        local started = os.clock()
        stage("authentication text begin")
        typewrite("[*] Authenticating...\n")
        stage("authentication text complete")
        task.wait(math.max(0, 3 - (os.clock() - started)))
    else
        typewrite("[+] tickrate.wip\n")
        typewrite("[*] License authentication\n")
        typewrite("[?] Enter your redeemed license key: ")
        assert(type(rconsoleinput) == "function", "Executor does not provide rconsoleinput().")
        licenseKey = tostring(rconsoleinput() or ""):match("^%s*(.-)%s*$")
        stage("authentication text begin")
        typewrite("[*] Authenticating...\n")
        stage("authentication text complete")
    end
    assert(#licenseKey >= 16 and #licenseKey <= 128 and not licenseKey:find("%s"), "Invalid key format.")
    local function openSession()
        stage("license request begin")
        local response = send({
            Url = API,
            Method = "POST",
            Headers = { ["Content-Type"] = "application/json" },
            Body = http:JSONEncode({ key = licenseKey, hwid = device }),
        })
        stage("license response received")
        assert(type(response) == "table", "License service unavailable.")
        local status = tonumber(response.StatusCode or response.Status)
        local decoded, data = pcall(function() return http:JSONDecode(response.Body or "") end)
        if not decoded or type(data) ~= "table" then
            error("License service returned HTTP " .. tostring(status) .. ". Check the bot and tunnel address.")
        end
        assert(status == 200 and data.ok == true, tostring(data.error or "License validation failed."))
        assert(type(data.session) == "string" and #data.session > 0, "Update the bot to enable private script delivery.")
        stage("license session accepted")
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
        stage("private asset request: " .. tostring(asset))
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
        stage("private asset compile: " .. tostring(asset))
        local compiled, compileError = loadstring(response.Body, "tickrate.private." .. asset)
        assert(compiled, tostring(compileError))
        stage("private asset execute: " .. tostring(asset))
        return compiled(privateLoad, licenseApi)
    end

    stage("authentication success text begin")
    typewrite("[+] Authentication successful.\n")
    stage("authentication success text complete")
    task.wait(2)
    if type(rconsoledestroy) == "function" then
        stage("console close begin")
        rconsoledestroy()
        consoleOpen = false state.consoleOpen = false
        stage("console close complete")
    end
    privateLoad("loader.lua")
end

local ok, err = pcall(function()
    openConsole()
    authenticate()
end)
state.busy = false
if ok then
    stage("startup complete")
else
    local failedStage = state.stage
    stage("startup failed at: " .. tostring(failedStage))
    warn("tickrate.wip: " .. tostring(err) .. " · stage: " .. tostring(failedStage))
end
