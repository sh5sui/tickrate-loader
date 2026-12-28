local environment = type(getgenv) == "function" and getgenv() or _G
local previous = environment.TickrateLoaderState
if type(previous) == "table" and previous.busy then
    warn("tickrate.wip: loader already starting; use the existing authentication prompt.")
    return
end
local state = {busy=true, stage="starting", consoleOpen=type(previous)=="table" and previous.consoleOpen==true}
environment.TickrateLoaderState = state
local diagnostics = (function()
return function(state)
    local started = os.clock()
    local run = tostring(os.time()) .. "-" .. tostring(math.floor((started % 1) * 1000))
    local header = "tickrate-loader diagnostics v1 run=" .. run
    local lines, writeWarning, requests = {header}, false, 0
    state.log, state.runId, state.diagnosticsVersion = lines, run, 1
    local booleans = {json_ok=true, schema_ok=true, has_session=true, key_valid=true, device_valid=true,
        cache_read_ok=true, cached_valid=true, save_ok=true, cancelled=true, http_available=true,
        hwid_available=true, file_available=true, response_table=true, response_body_string=true,
        ok_true=true, ok_boolean=true, session_string=true, encode_ok=true, destination_expected=true,
        content_type_json=true, authorization_present=true, payload_string=true}
    local numbers = {place_id=true, universe_id=true, request_id=true, http_status=true, elapsed_ms=true, body_bytes=true}
    local enums = {
        source={supplied=true,cache=true,manual=true}, phase={initial=true,renewal=true},
        reason={exit=true,escape=true,destroyed=true,success=true,cancelled=true},
        category={timeout=true,tls=true,dns=true,connection=true,transport=true,encoding=true,other=true},
        content_type={["application/json"]=true,["text/html"]=true,["text/plain"]=true,missing=true,other=true},
        method={POST=true,GET=true},
        endpoint={["/v1/validate"]=true,["/v1/content"]=true,["/v1/chess/analyse"]=true},
    }
    local allowedAssets = {["loader.lua"]=true,["uisrc.lua"]=true,["config.lua"]=true,
        ["server_hopper.lua"]=true,["server_hopper_core.lua"]=true,["fisch_events.lua"]=true}
    for _, name in ipairs({"mmp","vef","rifo","pb","mpsstreets","universal","altfarm","drawing","fisch","rochess","kontra","bloxstrike"}) do
        allowedAssets["games/" .. name .. ".lua"] = true
    end
    local log = {}
    function log.Asset(asset) return allowedAssets[asset] and asset or "resource" end
    local function flush()
        if type(writefile) ~= "function" then return end
        local ok = pcall(writefile, "tickrate-loader.log", table.concat(lines, "\n") .. "\n")
        if not ok and not writeWarning then
            writeWarning = true
            pcall(warn, "tickrate.wip: diagnostic file write failed; log is available in TickrateLoaderState.log.")
        end
    end
    if type(readfile) == "function" and type(writefile) == "function" then
        pcall(function()
            local old = readfile("tickrate-loader.log")
            if type(old) == "string" and #old <= 65536 and old:sub(1, #"tickrate-loader diagnostics v1 run=") == "tickrate-loader diagnostics v1 run=" then
                writefile("tickrate-loader.previous.log", old)
            end
        end)
    end
    function log.Stage(name, fields)
        if not state.cancelled or name == "startup cancelled" then state.stage = name end
        local extra = {}
        for key, value in pairs(fields or {}) do
            if booleans[key] and type(value) == "boolean" then
                table.insert(extra, key .. "=" .. tostring(value))
            elseif numbers[key] and type(value) == "number" and value == value and math.abs(value) < 1e16 then
                table.insert(extra, key .. "=" .. tostring(math.floor(value)))
            elseif enums[key] and type(value) == "string" then
                table.insert(extra, key .. "=" .. (enums[key][value] and value or "other"))
            end
        end
        table.sort(extra)
        local event = tostring(name):gsub("[%c]", " "):sub(1, 120)
        local line = string.format("%s +%dms run=%s %s", os.date("!%Y-%m-%dT%H:%M:%SZ"), math.floor((os.clock() - started) * 1000), run, event)
        if #extra > 0 then line ..= " | " .. table.concat(extra, " ") end
        table.insert(lines, line)
        while #lines > 193 or #table.concat(lines, "\n") > 65535 do table.remove(lines, 2) end
        flush()
    end
    function log.Status(response)
        if type(response) ~= "table" then return 0 end
        local value = response.StatusCode or response.Status
        if type(value) ~= "string" and type(value) ~= "number" then return 0 end
        local number = tonumber(value)
        return number and number >= 100 and number <= 599 and math.floor(number) or 0
    end
    local function failureKind(message)
        local lower = tostring(message):lower()
        if lower:find("timeout",1,true) or lower:find("timed out",1,true) then return "timeout" end
        if lower:find("certificate",1,true) or lower:find("ssl",1,true) or lower:find("tls",1,true) then return "tls" end
        if lower:find("resolve",1,true) or lower:find("dns",1,true) then return "dns" end
        if lower:find("connect",1,true) then return "connection" end
        return "transport"
    end
    function log.Request(send, label, options)
        assert(label == "license" or label == "private" or label == "chess", "Invalid diagnostic request label.")
        requests += 1
        local id, start = requests, os.clock()
        local endpoint = ({license="/v1/validate",private="/v1/content",chess="/v1/chess/analyse"})[label]
        local headers = type(options.Headers) == "table" and options.Headers or {}
        log.Stage(label .. " request begin", {request_id=id, cancelled=state.cancelled == true,
            endpoint=endpoint, method=type(options.Method) == "string" and options.Method or "other",
            destination_expected=options.Url == "https://api.nameify.cc" .. endpoint,
            content_type_json=headers["Content-Type"] == "application/json",
            authorization_present=headers.Authorization ~= nil, payload_string=type(options.Body) == "string"})
        local ok, response = pcall(send, options)
        local metadata = {request_id=id, elapsed_ms=(os.clock()-start)*1000, cancelled=state.cancelled == true}
        if not ok then
            metadata.category = failureKind(response)
            log.Stage(label .. " transport failed", metadata)
            error("HTTP transport failed (" .. metadata.category .. "). See tickrate-loader.log.", 0)
        end
        metadata.response_table = type(response) == "table"
        metadata.http_status = log.Status(response)
        metadata.response_body_string = type(response) == "table" and type(response.Body) == "string"
        metadata.body_bytes = metadata.response_body_string and #response.Body or 0
        local contentType = "missing"
        if type(response) == "table" and type(response.Headers) == "table" then
            for name, value in pairs(response.Headers) do
                if type(name) == "string" and name:lower() == "content-type" and type(value) == "string" then
                    local media = value:lower():match("^%s*([^;%s]+)")
                    contentType = enums.content_type[media] and media or "other"
                    break
                end
            end
        end
        metadata.content_type = contentType
        log.Stage(label .. " response received", metadata)
        return response
    end
    log.Stage("loader entered", {place_id=tonumber(game.PlaceId) or 0, universe_id=tonumber(game.GameId) or 0,
        http_available=type(request or http_request or (syn and syn.request)) == "function",
        hwid_available=type(gethwid) == "function", file_available=type(writefile) == "function"})
    return log
end

end)()(state)
local stage = diagnostics.Stage
if game.PlaceId == 87204735676240 or game.GameId == 10764885410 then
    stage("Kontra route paused")
    state.busy = false
    warn("tickrate.wip: Kontra support is paused; the interface has moved to BloxStrike.")
    return
end
local API = "https://api.nameify.cc/v1/validate"
local http = game:GetService("HttpService")
local send = request or http_request or (syn and syn.request)

local inGame = game.PlaceId == 114234929420007 or game.GameId == 7633926880
local promptInGame = (function()
return function(options)
    local function trace(event, fields)
        if type(options.Trace) == "function" then pcall(options.Trace, event, fields) end
    end
    trace("auth UI variant styled-v1")
    trace("auth UI create begin")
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
    trace("auth UI created")
    local function finish(value, reason)
        if finished then return end
        finished, result = true, value
        if not value and type(options.OnCancel) == "function" then pcall(options.OnCancel) end
        trace(value and "auth UI completed" or "auth UI cancelled", {reason=reason or (value and "success" or "cancelled")})
        for _, connection in ipairs(connections) do connection:Disconnect() end
        if gui.Parent then gui:Destroy() end
        ready:Fire()
    end
    local function forget()
        local ok = false
        if type(delfile) == "function" then ok = pcall(delfile, cachePath)
        elseif type(writefile) == "function" then ok = pcall(writefile, cachePath, "{}") end
        trace("auth cache cleared", {save_ok=ok})
    end
    on(gui.Destroying, function() finish(nil, "destroyed") end)
    on(exit.Activated, function() finish(nil, "exit") end)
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
        trace("auth submit", {key_valid=valid(candidate) == true})
        if not valid(candidate) then status.Text = "invalid key format" status.TextColor3 = Color3.fromRGB(210, 125, 125) return end
        busy = true
        field.TextEditable = false
        login.Text, status.Text = "authenticating...", "checking license and device"
        status.TextColor3 = Color3.fromRGB(155, 155, 155)
        task.spawn(function()
            local ok, session = pcall(options.Validate, candidate)
            if finished then trace("auth result ignored after cancellation", {cancelled=true}) return end
            if not ok or type(session) ~= "string" or #session == 0 then
                trace("auth validation failed")
                busy = false field.TextEditable = true login.Text = "login"
                local message = ok and "invalid license response" or tostring(session):gsub("^.-:%d+: ", "")
                status.Text = message:sub(1, 170)
                status.TextColor3 = Color3.fromRGB(210, 125, 125)
                return
            end
            trace("auth validation accepted")
            local saved = true
            if remember and canSave then
                trace("auth cache save begin")
                saved = pcall(function() writefile(cachePath, HttpService:JSONEncode({version = 1, key = candidate})) end)
                trace("auth cache save complete", {save_ok=saved})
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
        if event.KeyCode == Enum.KeyCode.Escape and not processed and not Input:GetFocusedTextBox() then finish(nil, "escape") end
    end)
    local function resize()
        local size = gui.AbsoluteSize
        scale.Scale = math.max(.4, math.min(1, (size.X - 24) / 320, (size.Y - 40) / 228))
    end
    on(gui:GetPropertyChangedSignal("AbsoluteSize"), resize)
    resize()
    local initial = type(options.Key) == "string" and options.Key:match("^%s*(.-)%s*$") or nil
    local source = valid(initial) and "supplied" or "manual"
    if not valid(initial) and type(readfile) == "function" then
        trace("auth cache read begin")
        local ok, cached = pcall(function()
            local raw = readfile(cachePath)
            if type(raw) ~= "string" or #raw > 512 then return end
            local data = HttpService:JSONDecode(raw)
            if type(data) == "table" and data.version == 1 and valid(data.key) then return data.key end
        end)
        trace("auth cache read complete", {cache_read_ok=ok, cached_valid=valid(cached) == true})
        if ok then initial = cached if valid(cached) then source = "cache" end end
    end
    trace("auth UI ready", {source=source, file_available=canSave})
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
    stage("device identifier complete", {device_valid=#device >= 8 and #device <= 512})
    assert(#device >= 8 and #device <= 512, "Invalid device identifier.")
    local supplied = key or environment.key
    local licenseKey
    local sessionAttempts = 0
    local function openSession()
        sessionAttempts += 1
        stage("license payload encode begin", {phase=sessionAttempts == 1 and "initial" or "renewal",
            key_valid=type(licenseKey) == "string" and #licenseKey >= 16 and #licenseKey <= 128 and not licenseKey:find("%s"),
            device_valid=#device >= 8 and #device <= 512})
        local encoded, body = pcall(function() return http:JSONEncode({key=licenseKey, hwid=device}) end)
        stage("license payload encode complete", {encode_ok=encoded})
        assert(encoded, "Could not encode authentication request.")
        local response = diagnostics.Request(send, "license", {
            Url = API,
            Method = "POST",
            Headers = { ["Content-Type"] = "application/json" },
            Body = body,
        })
        if state.cancelled then
            stage("license response ignored after cancellation", {cancelled=true})
            error("Authentication cancelled.", 0)
        end
        assert(type(response) == "table", "License service unavailable.")
        local status = diagnostics.Status(response)
        local decoded, data = pcall(function() return http:JSONDecode(response.Body or "") end)
        stage("license response JSON checked", {json_ok=decoded and type(data) == "table"})
        if not decoded or type(data) ~= "table" then
            error("License service returned HTTP " .. tostring(status) .. ". Check the bot and tunnel address.")
        end
        stage("license response schema checked", {ok_boolean=type(data.ok) == "boolean", ok_true=data.ok == true,
            session_string=type(data.session) == "string", has_session=type(data.session) == "string" and #data.session > 0,
            schema_ok=type(data.ok) == "boolean" and (data.ok ~= true or (type(data.session) == "string" and #data.session > 0))})
        if status ~= 200 or data.ok ~= true then
            stage("license request rejected", {http_status=status})
            local messages={
                [403]="License denied. Check your key, expiry, HWID, or maintenance status in Discord.",
                [429]="Too many requests. Wait before trying again.",
                [503]="Validation temporarily unavailable.",
            }
            error(messages[status] or ("License validation failed (HTTP " .. tostring(status) .. ")."), 0)
        end
        assert(type(data.session) == "string" and #data.session > 0, "Update the bot to enable private script delivery.")
        stage("license session accepted")
        return data.session
    end
    local session
    if inGame then
        stage("in-game authentication prompt")
        local accepted = promptInGame({Key = supplied, Trace = stage, OnCancel = function()
            state.cancelled = true
        end, Validate = function(candidate)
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
            return diagnostics.Request(send, "chess", {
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
        stage("private asset request: " .. diagnostics.Asset(asset))
        local function fetch()
            return diagnostics.Request(send, "private", {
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
            and type(response.Body) == "string", "Private download denied or unavailable: " .. diagnostics.Asset(asset))
        if mode == "raw" then return response.Body end
        stage("private asset compile: " .. diagnostics.Asset(asset))
        local compiled, compileError = loadstring(response.Body, "tickrate.private." .. asset)
        assert(compiled, tostring(compileError))
        stage("private asset execute: " .. diagnostics.Asset(asset))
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
