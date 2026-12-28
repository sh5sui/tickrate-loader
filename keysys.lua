local environment = type(getgenv) == "function" and getgenv() or _G
local previous = environment.TickrateLoaderState
if type(previous) == "table" and previous.busy then
    warn("tickrate.wip: loader already starting; use the existing authentication prompt.")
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

local inGame = game.PlaceId == 87204735676240 or game.GameId == 10764885410
local promptInGame = (function()
return function(options)
    local Players = game:GetService("Players")
    local Input = game:GetService("UserInputService")
    local TweenService = game:GetService("TweenService")
    local HttpService = game:GetService("HttpService")
    local owner = Players.LocalPlayer:WaitForChild("PlayerGui")
    local ready = Instance.new("BindableEvent")
    local connections, finished, busy, result = {}, false, false, nil
    local cachePath = "tickrate-license.json"
    local canSave = type(readfile) == "function" and type(writefile) == "function"
    local remember = canSave
    local function valid(value)
        return type(value) == "string" and #value >= 16 and #value <= 128 and not value:find("%s")
    end
    local function node(kind, properties, parent)
        local object = Instance.new(kind)
        for key, value in pairs(properties) do object[key] = value end
        object.Parent = parent
        return object
    end
    local function on(event, callback)
        local connection = event:Connect(callback)
        table.insert(connections, connection)
    end
    local function border(object, color)
        node("UIStroke", {Color = color, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, object)
    end
    local function label(parent, value, properties)
        properties.Text, properties.Font, properties.TextSize = value, Enum.Font.Code, properties.TextSize or 11
        properties.TextColor3 = properties.TextColor3 or Color3.fromRGB(180, 180, 180)
        properties.BackgroundTransparency, properties.BorderSizePixel = 1, 0
        return node("TextLabel", properties, parent)
    end
    local old = owner:FindFirstChild("TickrateAuthentication")
    if old then old:Destroy() end
    local gui = node("ScreenGui", {Name = "TickrateAuthentication", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 100, ZIndexBehavior = Enum.ZIndexBehavior.Sibling}, owner)
    local window = node("CanvasGroup", {Name = "LoginWindow", AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(.5, .5), Size = UDim2.fromOffset(320, 228), BackgroundColor3 = Color3.fromRGB(12, 12, 12), BorderSizePixel = 0, GroupTransparency = 1}, gui)
    border(window, Color3.fromRGB(71, 71, 71))
    local scale = node("UIScale", {Scale = 1}, window)
    local inner = node("Frame", {Position = UDim2.fromOffset(5, 5), Size = UDim2.new(1, -10, 1, -10), BackgroundColor3 = Color3.fromRGB(20, 20, 20), BorderSizePixel = 0}, window)
    border(inner, Color3.fromRGB(39, 39, 39))
    local strip = node("Frame", {Position = UDim2.fromOffset(1, 1), Size = UDim2.new(1, -2, 0, 1), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0}, inner)
    node("UIGradient", {Color = ColorSequence.new({ColorSequenceKeypoint.new(0, Color3.fromRGB(82, 171, 197)), ColorSequenceKeypoint.new(.5, Color3.fromRGB(181, 85, 159)), ColorSequenceKeypoint.new(1, Color3.fromRGB(181, 199, 61))})}, strip)
    label(inner, "tickrate.wip", {Position = UDim2.fromOffset(0, 24), Size = UDim2.new(1, 0, 0, 18), TextColor3 = Color3.fromRGB(195, 205, 175), TextSize = 12})
    local field = node("TextBox", {Name = "LicenseKey", Position = UDim2.fromOffset(63, 55), Size = UDim2.new(1, -126, 0, 25), BackgroundColor3 = Color3.fromRGB(28, 28, 28), BorderSizePixel = 0, Text = "", TextTransparency = 1, ClearTextOnFocus = false, Font = Enum.Font.Code, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left}, inner)
    border(field, Color3.fromRGB(5, 5, 5))
    node("UIPadding", {PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6)}, field)
    local mask = label(field, "license key", {Position = UDim2.fromOffset(0, 0), Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromRGB(100, 100, 100), TextTruncate = Enum.TextTruncate.AtEnd})
    local rememberButton = node("TextButton", {Name = "Remember", Position = UDim2.fromOffset(63, 86), Size = UDim2.new(1, -126, 0, 16), BackgroundTransparency = 1, BorderSizePixel = 0, Text = "", AutoButtonColor = false}, inner)
    local tick = node("Frame", {Position = UDim2.fromOffset(0, 3), Size = UDim2.fromOffset(9, 9), BackgroundColor3 = remember and Color3.fromRGB(164, 184, 70) or Color3.fromRGB(36, 36, 36), BorderSizePixel = 0}, rememberButton)
    border(tick, Color3.fromRGB(5, 5, 5))
    label(rememberButton, canSave and "remember key" or "saving unavailable", {Position = UDim2.fromOffset(17, 0), Size = UDim2.new(1, -17, 1, 0), TextXAlignment = Enum.TextXAlignment.Left, TextSize = 10, TextColor3 = Color3.fromRGB(132, 132, 132)})
    local function button(name, y)
        local object = node("TextButton", {Name = name, Position = UDim2.fromOffset(63, y), Size = UDim2.new(1, -126, 0, 25), BackgroundColor3 = Color3.fromRGB(34, 34, 34), BorderSizePixel = 0, Text = name:lower(), TextColor3 = Color3.fromRGB(184, 184, 184), Font = Enum.Font.Code, TextSize = 11, AutoButtonColor = false}, inner)
        border(object, Color3.fromRGB(5, 5, 5))
        node("UIGradient", {Color = ColorSequence.new(Color3.fromRGB(235, 235, 235), Color3.fromRGB(130, 130, 130)), Rotation = 90}, object)
        on(object.MouseEnter, function() object.TextColor3 = Color3.fromRGB(177, 200, 80) end)
        on(object.MouseLeave, function() object.TextColor3 = Color3.fromRGB(184, 184, 184) end)
        return object
    end
    local login, exit = button("Login", 111), button("Exit", 143)
    local status = label(inner, "use your existing tickrate key", {Name = "Status", Position = UDim2.fromOffset(13, 179), Size = UDim2.new(1, -26, 0, 28), TextSize = 10, TextWrapped = true, TextColor3 = Color3.fromRGB(116, 116, 116)})
    local function finish(value)
        if finished then return end
        finished, result = true, value
        for _, connection in ipairs(connections) do connection:Disconnect() end
        if gui.Parent then gui:Destroy() end
        ready:Fire()
    end
    local function forget()
        if type(delfile) == "function" then pcall(delfile, cachePath)
        elseif type(writefile) == "function" then pcall(writefile, cachePath, "{}") end
    end
    on(gui.Destroying, function() finish(nil) end)
    on(exit.Activated, function() finish(nil) end)
    on(rememberButton.Activated, function()
        if busy or not canSave then return end
        remember = not remember
        tick.BackgroundColor3 = remember and Color3.fromRGB(164, 184, 70) or Color3.fromRGB(36, 36, 36)
        if not remember then forget() end
    end)
    on(field:GetPropertyChangedSignal("Text"), function()
        mask.Text = #field.Text > 0 and string.rep("*", math.min(#field.Text, 128)) or "license key"
        mask.TextColor3 = #field.Text > 0 and Color3.fromRGB(175, 175, 175) or Color3.fromRGB(100, 100, 100)
    end)
    local function submit()
        if finished or busy then return end
        local candidate = field.Text:match("^%s*(.-)%s*$")
        if not valid(candidate) then status.Text = "invalid key format" status.TextColor3 = Color3.fromRGB(210, 125, 125) return end
        busy = true
        field.TextEditable = false
        login.Text, status.Text = "authenticating...", "checking license and device"
        status.TextColor3 = Color3.fromRGB(155, 155, 155)
        task.spawn(function()
            local ok, session = pcall(options.Validate, candidate)
            if finished then return end
            if not ok or type(session) ~= "string" or #session == 0 then
                busy = false field.TextEditable = true login.Text = "login"
                local message = ok and "invalid license response" or tostring(session):gsub("^.-:%d+: ", "")
                status.Text = message:sub(1, 170)
                status.TextColor3 = Color3.fromRGB(210, 125, 125)
                return
            end
            local saved = true
            if remember and canSave then
                saved = pcall(function() writefile(cachePath, HttpService:JSONEncode({version = 1, key = candidate})) end)
            elseif canSave then forget() end
            status.Text = saved and "authentication successful" or "authenticated / could not save key"
            status.TextColor3 = Color3.fromRGB(164, 184, 70)
            login.Text = "welcome back"
            task.wait(.6)
            if finished then return end
            TweenService:Create(window, TweenInfo.new(.18, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {GroupTransparency = 1}):Play()
            task.wait(.2)
            finish({key = candidate, session = session})
        end)
    end
    on(login.Activated, submit)
    on(field.FocusLost, function(enterPressed) if enterPressed then submit() end end)
    on(Input.InputBegan, function(event, processed)
        if event.KeyCode == Enum.KeyCode.Escape and not processed and not Input:GetFocusedTextBox() then finish(nil) end
    end)
    local function resize()
        local size = gui.AbsoluteSize
        scale.Scale = math.max(.4, math.min(1, (size.X - 24) / 320, (size.Y - 40) / 228))
    end
    on(gui:GetPropertyChangedSignal("AbsoluteSize"), resize)
    resize()
    local initial = type(options.Key) == "string" and options.Key:match("^%s*(.-)%s*$") or nil
    if not valid(initial) and type(readfile) == "function" then
        local ok, cached = pcall(function()
            local raw = readfile(cachePath)
            if type(raw) ~= "string" or #raw > 512 then return end
            local data = HttpService:JSONDecode(raw)
            if type(data) == "table" and data.version == 1 and valid(data.key) then return data.key end
        end)
        if ok then initial = cached end
    end
    TweenService:Create(window, TweenInfo.new(.2, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {GroupTransparency = 0}):Play()
    if valid(initial) then field.Text = initial task.defer(submit) end
    while not finished do ready.Event:Wait() end
    ready:Destroy()
    return result
end

end)()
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
    local licenseKey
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
    local session
    if inGame then
        stage("in-game authentication prompt")
        local accepted = promptInGame({Key = supplied, Validate = function(candidate)
            licenseKey = candidate
            return openSession()
        end})
        if not accepted then return "cancelled" end
        licenseKey, session = accepted.key, accepted.session
    else
        local automatic = type(supplied) == "string" and supplied:match("%S") ~= nil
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
        if consoleOpen and type(rconsoledestroy) == "function" then
            stage("console close before network begin")
            rconsoledestroy()
            consoleOpen = false state.consoleOpen = false
            stage("console close before network complete")
        end
        session = openSession()
    end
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

    stage("authentication complete")
    print("tickrate.wip: authentication successful.")
    task.wait(inGame and .2 or 2)
    privateLoad("loader.lua")
end

local ok, err = pcall(function()
    if not inGame then openConsole() end
    return authenticate()
end)
state.busy = false
if ok and err == "cancelled" then
    stage("startup cancelled")
elseif ok then
    stage("startup complete")
else
    local failedStage = state.stage
    stage("startup failed at: " .. tostring(failedStage))
    warn("tickrate.wip: " .. tostring(err) .. " · stage: " .. tostring(failedStage))
end
