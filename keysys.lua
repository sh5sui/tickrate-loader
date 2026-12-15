local API = "https://api.nameify.cc/v1/validate"
local CONTENT = "https://api.nameify.cc/v1/content"
local http = game:GetService("HttpService")
local environment = type(getgenv) == "function" and getgenv() or _G
local supplied = key or environment.key
local automatic = type(supplied) == "string" and supplied:match("%S") ~= nil
local send = request or http_request or (syn and syn.request)
local screen, status, input, button
local typing = 0
local busy = false

local function make(class, properties, parent)
    local object = Instance.new(class)
    for property, value in pairs(properties) do object[property] = value end
    object.Parent = parent
    return object
end

local function createUI()
    local parent
    if type(gethui) == "function" then
        local ok, result = pcall(gethui)
        if ok then parent = result end
    end
    if not parent then parent = game:GetService("CoreGui") end
    local previous = parent:FindFirstChild("TickrateLicense")
    if previous then previous:Destroy() end
    screen = make("ScreenGui", {
        Name = "TickrateLicense", ResetOnSpawn = false,
        IgnoreGuiInset = true, DisplayOrder = 10000,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    }, parent)
    local panel = make("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.new(0.9, 0, 0, 234), BackgroundColor3 = Color3.fromRGB(17, 17, 21),
        BorderSizePixel = 0,
    }, screen)
    make("UISizeConstraint", {MaxSize = Vector2.new(430, 234)}, panel)
    make("UICorner", {CornerRadius = UDim.new(0, 10)}, panel)
    make("UIStroke", {Color = Color3.fromRGB(173, 101, 235), Thickness = 1}, panel)
    make("TextLabel", {
        BackgroundTransparency = 1, Position = UDim2.fromOffset(22, 16),
        Size = UDim2.new(1, -44, 0, 30), Font = Enum.Font.GothamBold,
        TextSize = 21, TextColor3 = Color3.fromRGB(244, 241, 250),
        Text = "tickrate.wip", TextXAlignment = Enum.TextXAlignment.Left,
    }, panel)
    status = make("TextLabel", {
        BackgroundTransparency = 1, Position = UDim2.fromOffset(22, 52),
        Size = UDim2.new(1, -44, 0, 60), Font = Enum.Font.Gotham,
        TextSize = 14, TextColor3 = Color3.fromRGB(201, 195, 211),
        Text = "", TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top,
    }, panel)
    input = make("TextBox", {
        Position = UDim2.fromOffset(22, 120), Size = UDim2.new(1, -44, 0, 38),
        BackgroundColor3 = Color3.fromRGB(29, 28, 35), BorderSizePixel = 0,
        Font = Enum.Font.Code, TextSize = 14, TextColor3 = Color3.fromRGB(240, 237, 247),
        PlaceholderText = "enter your redeemed license key", Text = "",
        ClearTextOnFocus = false, Visible = not automatic,
    }, panel)
    make("UICorner", {CornerRadius = UDim.new(0, 6)}, input)
    button = make("TextButton", {
        Position = UDim2.fromOffset(22, 172), Size = UDim2.new(1, -44, 0, 38),
        BackgroundColor3 = Color3.fromRGB(153, 85, 211), BorderSizePixel = 0,
        Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = Color3.fromRGB(255, 255, 255),
        Text = "authenticate", Visible = not automatic,
    }, panel)
    make("UICorner", {CornerRadius = UDim.new(0, 6)}, button)
end

local function typewrite(text)
    typing = typing + 1
    local revision = typing
    status.Text = ""
    for i = 1, #text do
        if revision ~= typing then return end
        status.Text = text:sub(1, i)
        task.wait(0.008)
    end
end

local function failure(message)
    warn("tickrate.wip: " .. tostring(message))
    if screen then
        screen.Enabled = true
        input.Visible, button.Visible = true, true
        button.Text = "try again"
        local text = tostring(message):gsub("^.-:%d+: ", "")
        typewrite("[-] " .. text)
    else
        pcall(function()
            game:GetService("StarterGui"):SetCore("SendNotification", {
                Title = "tickrate.wip", Text = "Could not open authentication. Check executor output.", Duration = 10,
            })
        end)
    end
end

local function authenticate(licenseKey, started)
    assert(type(send) == "function", "Executor does not provide an HTTP request function.")
    assert(type(gethwid) == "function", "Executor does not provide gethwid().")
    licenseKey = tostring(licenseKey or ""):match("^%s*(.-)%s*$")
    assert(#licenseKey >= 16 and #licenseKey <= 128 and not licenseKey:find("%s"), "Invalid key format.")
    local device = tostring(gethwid())
    assert(#device >= 8 and #device <= 512, "Invalid device identifier.")
    local function openSession()
        local response = send({
            Url = API, Method = "POST",
            Headers = { ["Content-Type"] = "application/json" },
            Body = http:JSONEncode({ key = licenseKey, hwid = device }),
        })
        assert(type(response) == "table", "License service unavailable.")
        local code = tonumber(response.StatusCode or response.Status)
        local decoded, data = pcall(function() return http:JSONDecode(response.Body or "") end)
        assert(decoded and type(data) == "table", "License service returned HTTP " .. tostring(code) .. ". Try again later.")
        assert(code == 200 and data.ok == true, tostring(data.error or "License validation failed."))
        assert(type(data.session) == "string" and #data.session > 0, "Update the bot to enable private script delivery.")
        return data.session
    end
    local session = openSession()
    local privateLoad
    privateLoad = function(asset, mode)
        local function fetch()
            return send({
                Url = CONTENT, Method = "POST",
                Headers = { ["Content-Type"] = "application/json", ["Authorization"] = "Bearer " .. session },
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
    task.wait(math.max(0, 3 - (os.clock() - started)))
    typewrite("[+] authentication successful")
    task.wait(2)
    screen.Enabled = false
    privateLoad("loader.lua")
    screen:Destroy()
end

local function submit(value)
    if busy then return end
    busy = true
    button.Text = "authenticating..."
    local started = os.clock()
    typewrite("[*] authenticating...")
    local ok, err = pcall(authenticate, value, started)
    if not ok then failure(err) end
    busy = false
end

local ok, err = pcall(function()
    createUI()
    button.Activated:Connect(function() submit(input.Text) end)
    input.FocusLost:Connect(function(enterPressed)
        if enterPressed then submit(input.Text) end
    end)
    if automatic then
        submit(supplied)
    else
        typewrite("[?] enter your redeemed license key")
    end
end)
if not ok then failure(err) end
