-- ============================================================================
-- SCRIPT PRINCIPAL FLUENT : lpl | Fearless Contract
-- ============================================================================
local g = (type(getgenv) == "function") and getgenv() or nil
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")

local LocalPlayer = Players.LocalPlayer
local function GetCamera() return workspace.CurrentCamera end

local function loadFluent()
    local urls = {
        "https://github.com/dawid-scripts/Fluent/releases/latest/download/main.lua",
        "https://raw.githubusercontent.com/dawid-scripts/Fluent/master/Main.lua",
    }
    for _, url in ipairs(urls) do
        local ok, res = pcall(function()
            return loadstring(game:HttpGet(url))()
        end)
        if ok and type(res) == "table" and type(res.CreateWindow) == "function" then
            return res
        end
    end
    return nil
end

local Fluent = loadFluent()
if not Fluent then
    warn("[lpl | Fearless Contract] Impossible de charger Fluent.")
    return
end

local Window = Fluent:CreateWindow({
    Title = "lpl | Fearless Contract",
    SubTitle = "Fluent UI",
    TabWidth = 155,
    Size = UDim2.fromOffset(560, 420),
    Acrylic = false,
    Theme = "Dark",
    MinimizeKey = Enum.KeyCode.RightShift,
})

local Tabs = {
    Aimbot = Window:AddTab({ Title = "Aimbot", Icon = "" }),
    Blatant = Window:AddTab({ Title = "Blatant", Icon = "" }),
    ESP = Window:AddTab({ Title = "ESP", Icon = "" }),
    Skins = Window:AddTab({ Title = "Skins", Icon = "" }),
    Config = Window:AddTab({ Title = "Config", Icon = "" }),
}

local Options = Fluent.Options

local State = {
    Aimbot = {
        Enabled = true,
        ShowFOV = true,
        FOVRadius = 110,
        Smoothness = 0.25,
        TeamCheck = true,
        HoldKey = Enum.KeyCode.Underscore,
        FOVColor = Color3.fromRGB(255, 255, 255),
    },
    Blatant = {
        BlatantFullMode = false,
        AutoWall = false,
        BlatantFOV = 118,
        SilentAimHeadOnly = true,
    },
    ESP = {
        Enabled = true,
        ShowBoxes = true,
        ShowNames = true,
        ShowDistance = true,
        TeamCheck = true,
        ESPColor = Color3.fromRGB(255, 65, 65),
    },
    Skins = {
        Enabled = false,
        SelectedSkin = "Default",
    },
}

local ConfigState = {
    Root = "lpl_boost_configs",
    Folder = "lpl_boost_configs/combat_configs",
    GlobalAutoload = "lpl_boost_configs/combat_autoload_global.json",
    PlaceAutoload = "lpl_boost_configs/combat_autoload_place.json",
    Name = "default",
}

local function hasFileIO()
    return typeof(writefile) == "function"
        and typeof(readfile) == "function"
        and typeof(isfile) == "function"
end

local function ensureDirs()
    if typeof(makefolder) == "function" and typeof(isfolder) == "function" then
        for _, dir in ipairs({ ConfigState.Root, ConfigState.Folder }) do
            pcall(function()
                if not isfolder(dir) then
                    makefolder(dir)
                end
            end)
        end
    end
end

ensureDirs()

local function sanitizeCfgName(n)
    local clean = tostring(n or ""):gsub("^%s+", ""):gsub("%s+$", ""):gsub("[^%w_%-]", "_")
    return clean ~= "" and clean or "default"
end

local function getCfgPath(name)
    return ConfigState.Folder .. "/" .. sanitizeCfgName(name) .. ".json"
end

local function listConfigs()
    ensureDirs()
    local names = {}
    if typeof(listfiles) == "function" then
        local ok, files = pcall(function()
            return listfiles(ConfigState.Folder)
        end)
        if ok and type(files) == "table" then
            for _, f in ipairs(files) do
                local base = tostring(f):match("([^/\\]+)%.json$")
                if base and base ~= "" then
                    table.insert(names, base)
                end
            end
        end
    end
    table.sort(names)
    if #names == 0 then
        table.insert(names, "default")
    end
    return names
end

local function notify(msg)
    pcall(function()
        Fluent:Notify({
            Title = "lpl | Fearless Contract",
            Content = tostring(msg),
            Duration = 2.5,
        })
    end)
end

-- Auto Wall
local AutoWallPart = nil

local function destroyAutoWallPart()
    if AutoWallPart then
        pcall(function()
            AutoWallPart:Destroy()
        end)
        AutoWallPart = nil
    end
end

local function ensureAutoWallPart()
    if AutoWallPart and AutoWallPart.Parent then
        return AutoWallPart
    end
    local part = Instance.new("Part")
    part.Name = "lpl_AutoWallPart"
    part.Size = Vector3.new(12, 8, 1.5)
    part.Anchored = true
    part.CanCollide = true
    part.Material = Enum.Material.SmoothPlastic
    part.Transparency = 0.55
    part.Color = Color3.fromRGB(0, 145, 255)
    part.Parent = workspace
    AutoWallPart = part
    return part
end

local function updateAutoWall()
    if not State.Blatant.AutoWall then
        destroyAutoWallPart()
        return
    end
    local char = LocalPlayer.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not root or not hum or hum.Health <= 0 then
        return
    end
    local wall = ensureAutoWallPart()
    wall.CFrame = root.CFrame * CFrame.new(0, 1.5, -5)
end

-- Aimbot UI
Tabs.Aimbot:AddToggle("AimbotEnabled", {
    Title = "Enable Aimbot",
    Default = State.Aimbot.Enabled,
    Callback = function(v) State.Aimbot.Enabled = v end,
})
Tabs.Aimbot:AddToggle("AimbotShowFOV", {
    Title = "Show FOV",
    Default = State.Aimbot.ShowFOV,
    Callback = function(v) State.Aimbot.ShowFOV = v end,
})
Tabs.Aimbot:AddSlider("AimbotFOV", {
    Title = "FOV Radius",
    Default = State.Aimbot.FOVRadius,
    Min = 20, Max = 400, Rounding = 0,
    Callback = function(v) State.Aimbot.FOVRadius = v end,
})
Tabs.Aimbot:AddSlider("AimbotSmooth", {
    Title = "Smoothness",
    Default = State.Aimbot.Smoothness,
    Min = 0.05, Max = 1, Rounding = 2,
    Callback = function(v) State.Aimbot.Smoothness = v end,
})
Tabs.Aimbot:AddToggle("AimbotTeamCheck", {
    Title = "Team Check",
    Default = State.Aimbot.TeamCheck,
    Callback = function(v) State.Aimbot.TeamCheck = v end,
})

-- Blatant UI
Tabs.Blatant:AddToggle("BlatantFullMode", {
    Title = "Blatant Mode (Snap + Auto-Fire + Silent)",
    Default = State.Blatant.BlatantFullMode,
    Callback = function(v) State.Blatant.BlatantFullMode = v end,
})
Tabs.Blatant:AddToggle("AutoWall", {
    Title = "Auto Wall",
    Default = State.Blatant.AutoWall,
    Callback = function(v)
        State.Blatant.AutoWall = v
        if not v then
            destroyAutoWallPart()
        else
            updateAutoWall()
        end
    end,
})
Tabs.Blatant:AddSlider("BlatantFOV", {
    Title = "Blatant FOV",
    Default = State.Blatant.BlatantFOV,
    Min = 20, Max = 600, Rounding = 0,
    Callback = function(v) State.Blatant.BlatantFOV = v end,
})

-- ESP UI
Tabs.ESP:AddToggle("ESPEnabled", {
    Title = "Enable ESP",
    Default = State.ESP.Enabled,
    Callback = function(v) State.ESP.Enabled = v end,
})
Tabs.ESP:AddToggle("ESPBoxes", {
    Title = "2D Boxes",
    Default = State.ESP.ShowBoxes,
    Callback = function(v) State.ESP.ShowBoxes = v end,
})
Tabs.ESP:AddToggle("ESPNames", {
    Title = "Show Names",
    Default = State.ESP.ShowNames,
    Callback = function(v) State.ESP.ShowNames = v end,
})
Tabs.ESP:AddToggle("ESPDistance", {
    Title = "Show Distance",
    Default = State.ESP.ShowDistance,
    Callback = function(v) State.ESP.ShowDistance = v end,
})
Tabs.ESP:AddToggle("ESPTeamCheck", {
    Title = "Team Check",
    Default = State.ESP.TeamCheck,
    Callback = function(v) State.ESP.TeamCheck = v end,
})

-- Skins UI
Tabs.Skins:AddToggle("SkinsEnabled", {
    Title = "Enable Skins",
    Default = State.Skins.Enabled,
    Callback = function(v) State.Skins.Enabled = v end,
})
Tabs.Skins:AddDropdown("SkinSelector", {
    Title = "Skin Preset",
    Values = { "Default", "Gold", "Dark Matter", "Crimson" },
    Multi = false,
    Default = State.Skins.SelectedSkin,
    Callback = function(v)
        if v then State.Skins.SelectedSkin = tostring(v) end
    end,
})

-- Config UI
local AutoloadParagraph = Tabs.Config:AddParagraph({
    Title = "Autoload Status",
    Content = "Autoload: none",
})

local function readAutoload(filePath)
    if not hasFileIO() or not isfile(filePath) then return nil end
    local ok, raw = pcall(readfile, filePath)
    if not ok or type(raw) ~= "string" then return nil end
    local okDec, dec = pcall(HttpService.JSONDecode, HttpService, raw)
    if okDec and type(dec) == "table" and type(dec.name) == "string" and dec.name ~= "" then
        return sanitizeCfgName(dec.name)
    end
end

local function refreshAutoloadStatus()
    local p = readAutoload(ConfigState.PlaceAutoload)
    local gl = readAutoload(ConfigState.GlobalAutoload)
    local txt = "Autoload: none"
    if p then
        txt = "Autoload: " .. p .. " (place)"
    elseif gl then
        txt = "Autoload: " .. gl .. " (global)"
    end
    pcall(function()
        AutoloadParagraph:SetDesc(txt)
    end)
end

Tabs.Config:AddInput("ConfigNameInput", {
    Title = "Config name",
    Default = ConfigState.Name,
    Placeholder = "default",
    Callback = function(txt)
        ConfigState.Name = sanitizeCfgName(txt)
    end,
})

local ConfigDropdown = Tabs.Config:AddDropdown("ConfigListDropdown", {
    Title = "Config list",
    Values = listConfigs(),
    Multi = false,
    Default = ConfigState.Name,
    Callback = function(v)
        if v and tostring(v) ~= "" then
            ConfigState.Name = sanitizeCfgName(v)
        end
    end,
})

local function serializeState()
    return {
        Aimbot = {
            Enabled = State.Aimbot.Enabled,
            ShowFOV = State.Aimbot.ShowFOV,
            FOVRadius = State.Aimbot.FOVRadius,
            Smoothness = State.Aimbot.Smoothness,
            TeamCheck = State.Aimbot.TeamCheck,
        },
        Blatant = {
            BlatantFullMode = State.Blatant.BlatantFullMode,
            AutoWall = State.Blatant.AutoWall,
            BlatantFOV = State.Blatant.BlatantFOV,
        },
        ESP = {
            Enabled = State.ESP.Enabled,
            ShowBoxes = State.ESP.ShowBoxes,
            ShowNames = State.ESP.ShowNames,
            ShowDistance = State.ESP.ShowDistance,
            TeamCheck = State.ESP.TeamCheck,
        },
        Skins = {
            Enabled = State.Skins.Enabled,
            SelectedSkin = State.Skins.SelectedSkin,
        },
    }
end

local function applyState(data)
    if type(data) ~= "table" then return end
    if type(data.Aimbot) == "table" then
        if type(data.Aimbot.Enabled) == "boolean" then State.Aimbot.Enabled = data.Aimbot.Enabled end
        if type(data.Aimbot.ShowFOV) == "boolean" then State.Aimbot.ShowFOV = data.Aimbot.ShowFOV end
        if tonumber(data.Aimbot.FOVRadius) then State.Aimbot.FOVRadius = tonumber(data.Aimbot.FOVRadius) end
        if tonumber(data.Aimbot.Smoothness) then State.Aimbot.Smoothness = tonumber(data.Aimbot.Smoothness) end
        if type(data.Aimbot.TeamCheck) == "boolean" then State.Aimbot.TeamCheck = data.Aimbot.TeamCheck end
    end
    if type(data.Blatant) == "table" then
        if type(data.Blatant.BlatantFullMode) == "boolean" then State.Blatant.BlatantFullMode = data.Blatant.BlatantFullMode end
        if type(data.Blatant.AutoWall) == "boolean" then State.Blatant.AutoWall = data.Blatant.AutoWall end
        if tonumber(data.Blatant.BlatantFOV) then State.Blatant.BlatantFOV = tonumber(data.Blatant.BlatantFOV) end
    end
    if type(data.ESP) == "table" then
        if type(data.ESP.Enabled) == "boolean" then State.ESP.Enabled = data.ESP.Enabled end
        if type(data.ESP.ShowBoxes) == "boolean" then State.ESP.ShowBoxes = data.ESP.ShowBoxes end
        if type(data.ESP.ShowNames) == "boolean" then State.ESP.ShowNames = data.ESP.ShowNames end
        if type(data.ESP.ShowDistance) == "boolean" then State.ESP.ShowDistance = data.ESP.ShowDistance end
        if type(data.ESP.TeamCheck) == "boolean" then State.ESP.TeamCheck = data.ESP.TeamCheck end
    end
    if type(data.Skins) == "table" then
        if type(data.Skins.Enabled) == "boolean" then State.Skins.Enabled = data.Skins.Enabled end
        if type(data.Skins.SelectedSkin) == "string" then State.Skins.SelectedSkin = data.Skins.SelectedSkin end
    end

    pcall(function()
        if Options.AimbotEnabled then Options.AimbotEnabled:SetValue(State.Aimbot.Enabled) end
        if Options.AimbotShowFOV then Options.AimbotShowFOV:SetValue(State.Aimbot.ShowFOV) end
        if Options.AimbotFOV then Options.AimbotFOV:SetValue(State.Aimbot.FOVRadius) end
        if Options.AimbotSmooth then Options.AimbotSmooth:SetValue(State.Aimbot.Smoothness) end
        if Options.AimbotTeamCheck then Options.AimbotTeamCheck:SetValue(State.Aimbot.TeamCheck) end

        if Options.BlatantFullMode then Options.BlatantFullMode:SetValue(State.Blatant.BlatantFullMode) end
        if Options.AutoWall then Options.AutoWall:SetValue(State.Blatant.AutoWall) end
        if Options.BlatantFOV then Options.BlatantFOV:SetValue(State.Blatant.BlatantFOV) end

        if Options.ESPEnabled then Options.ESPEnabled:SetValue(State.ESP.Enabled) end
        if Options.ESPBoxes then Options.ESPBoxes:SetValue(State.ESP.ShowBoxes) end
        if Options.ESPNames then Options.ESPNames:SetValue(State.ESP.ShowNames) end
        if Options.ESPDistance then Options.ESPDistance:SetValue(State.ESP.ShowDistance) end
        if Options.ESPTeamCheck then Options.ESPTeamCheck:SetValue(State.ESP.TeamCheck) end

        if Options.SkinsEnabled then Options.SkinsEnabled:SetValue(State.Skins.Enabled) end
        if Options.SkinSelector then Options.SkinSelector:SetValue(State.Skins.SelectedSkin) end
    end)

    if State.Blatant.AutoWall then
        updateAutoWall()
    else
        destroyAutoWallPart()
    end
end

local function refreshDropdown(sel)
    local vals = listConfigs()
    pcall(function()
        ConfigDropdown:SetValues(vals)
        if sel then ConfigDropdown:SetValue(sel) end
    end)
end

local function overwriteConfig(name)
    if not hasFileIO() then return end
    ensureDirs()
    local target = sanitizeCfgName(name)
    local ok = pcall(function()
        writefile(getCfgPath(target), HttpService:JSONEncode(serializeState()))
    end)
    if ok then
        ConfigState.Name = target
        refreshDropdown(target)
        notify("Overwrite OK : " .. target)
    end
end

local function loadConfig(name, silent)
    if not hasFileIO() then return false end
    local target = sanitizeCfgName(name)
    local path = getCfgPath(target)
    if not isfile(path) then return false end
    local okR, raw = pcall(readfile, path)
    if not okR or type(raw) ~= "string" then return false end
    local okD, dec = pcall(HttpService.JSONDecode, HttpService, raw)
    if not okD or type(dec) ~= "table" then return false end
    applyState(dec)
    ConfigState.Name = target
    refreshDropdown(target)
    if not silent then notify("Loaded : " .. target) end
    return true
end

local function setAutoload(filePath, tag)
    if not hasFileIO() then return end
    ensureDirs()
    local target = sanitizeCfgName(ConfigState.Name)
    overwriteConfig(target)
    writefile(filePath, HttpService:JSONEncode({ name = target }))
    refreshAutoloadStatus()
    notify("Auto Load (" .. tag .. ") : " .. target)
end

Tabs.Config:AddButton({
    Title = "Overwrite",
    Func = function() overwriteConfig(ConfigState.Name) end,
})
Tabs.Config:AddButton({
    Title = "Refresh",
    Func = function()
        refreshDropdown(ConfigState.Name)
        refreshAutoloadStatus()
    end,
})
Tabs.Config:AddButton({
    Title = "Auto Load (Place)",
    Func = function() setAutoload(ConfigState.PlaceAutoload, "place") end,
})
Tabs.Config:AddButton({
    Title = "Auto Load (Global)",
    Func = function() setAutoload(ConfigState.GlobalAutoload, "global") end,
})
Tabs.Config:AddKeybind("MenuKeybind", {
    Title = "Menu keybind",
    Mode = "Toggle",
    Default = "RightShift",
    Callback = function()
        pcall(function()
            if Window and Window.Minimize then
                Window:Minimize()
            end
        end)
    end,
})

local isUnloaded = false
local Connections = {}

local function IsTeammate(player)
    if player == LocalPlayer then return true end
    if LocalPlayer.Team ~= nil and player.Team == LocalPlayer.Team then return true end
    if LocalPlayer.Team == nil and player.Team == nil then
        if not LocalPlayer.Neutral and not player.Neutral and LocalPlayer.TeamColor == player.TeamColor then
            return true
        end
    end
    return false
end

local function GetAimPoint()
    local cam = GetCamera()
    return cam and Vector2.new(cam.ViewportSize.X * 0.5, cam.ViewportSize.Y * 0.5) or Vector2.new(0, 0)
end

local function getClosestTargetInFOV(maxDist, headOnly)
    local cam = GetCamera()
    if not cam then return nil end
    local center = GetAimPoint()
    local best, bestD = nil, maxDist

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr == LocalPlayer or (State.Aimbot.TeamCheck and IsTeammate(plr)) then continue end
        local char = plr.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not char or not hum or hum.Health <= 0 then continue end
        local part = (headOnly and char:FindFirstChild("Head")) or char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart")
        if not part then continue end
        local sp, onScreen = cam:WorldToViewportPoint(part.Position)
        if onScreen then
            local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
            if d < bestD then
                bestD = d
                best = part
            end
        end
    end
    return best
end

local remotesFolder = ReplicatedStorage:FindFirstChild("Remotes")
local fireRemote = remotesFolder and remotesFolder:FindFirstChild("Fire")
if fireRemote and type(hookmetamethod) == "function" and type(getnamecallmethod) == "function" and not (g and g.lpl_FluentFireHooked) then
    if g then g.lpl_FluentFireHooked = true end
    local oldNamecall
    oldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
        local method = getnamecallmethod()
        if not isUnloaded and State.Blatant.BlatantFullMode and self == fireRemote and (method == "FireServer" or method == "fireServer") then
            local args = { ... }
            local payload = args[1]
            if type(payload) == "table" and typeof(payload.aimDir) == "Vector3" then
                local cam = GetCamera()
                local origin = (typeof(payload.origin) == "Vector3") and payload.origin or (cam and cam.CFrame.Position or Vector3.zero)
                local targetPart = getClosestTargetInFOV(State.Blatant.BlatantFOV, State.Blatant.SilentAimHeadOnly)
                if targetPart then
                    local delta = targetPart.Position - origin
                    if delta.Magnitude > 1e-4 then
                        payload.aimDir = delta.Unit
                    end
                end
            end
            return oldNamecall(self, unpack(args))
        end
        return oldNamecall(self, ...)
    end)
end

local lastShot = 0
table.insert(Connections, RunService.Heartbeat:Connect(function()
    if isUnloaded then return end
    if State.Blatant.AutoWall then
        updateAutoWall()
    end
    if State.Blatant.BlatantFullMode then
        local target = getClosestTargetInFOV(State.Blatant.BlatantFOV, State.Blatant.SilentAimHeadOnly)
        if target and (os.clock() - lastShot) >= 0.05 then
            lastShot = os.clock()
            pcall(function()
                if type(mouse1click) == "function" then
                    mouse1click()
                else
                    local pt = GetAimPoint()
                    VirtualInputManager:SendMouseButtonEvent(pt.X, pt.Y, 0, true, game, 1)
                    task.wait(0.015)
                    VirtualInputManager:SendMouseButtonEvent(pt.X, pt.Y, 0, false, game, 1)
                end
            end)
        end
    end
end))

local isUiHidden = false

local function setUiVisible(visible)
    isUiHidden = not visible
    pcall(function()
        if Window and Window.Root then
            Window.Root.Enabled = visible
        end
    end)
    pcall(function()
        if Window and type(Window.Minimize) == "function" then
            Window:Minimize(not visible)
        end
    end)
end

table.insert(Connections, UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if gameProcessed or isUnloaded then return end
    if input.KeyCode == Enum.KeyCode.RightShift then
        setUiVisible(isUiHidden)
    end
end))

local fovCircle = Drawing.new("Circle")
fovCircle.Thickness = 1.5
fovCircle.Filled = false
fovCircle.NumSides = 64

local ESP_Objects = {}
local function createESP(plr)
    if plr == LocalPlayer or ESP_Objects[plr] then return end
    local box = Drawing.new("Square")
    box.Visible = false
    box.Filled = false
    box.Thickness = 1.5

    local txt = Drawing.new("Text")
    txt.Visible = false
    txt.Center = true
    txt.Outline = true
    txt.Size = 14
    txt.Font = 2
    txt.Color = Color3.fromRGB(255, 255, 255)

    ESP_Objects[plr] = { Box = box, Text = txt }
end

local function removeESP(plr)
    local e = ESP_Objects[plr]
    if e then
        pcall(function() e.Box:Remove() end)
        pcall(function() e.Text:Remove() end)
        ESP_Objects[plr] = nil
    end
end

for _, p in ipairs(Players:GetPlayers()) do createESP(p) end
table.insert(Connections, Players.PlayerAdded:Connect(createESP))
table.insert(Connections, Players.PlayerRemoving:Connect(removeESP))

local function UnloadScript()
    if isUnloaded then return end
    isUnloaded = true
    State.Blatant.AutoWall = false
    destroyAutoWallPart()

    pcall(function() RunService:UnbindFromRenderStep("lpl_FluentCombatESP") end)
    for _, c in ipairs(Connections) do pcall(function() c:Disconnect() end) end
    table.clear(Connections)

    for plr in pairs(ESP_Objects) do removeESP(plr) end
    table.clear(ESP_Objects)

    pcall(function()
        if fovCircle then fovCircle:Remove() end
    end)
    pcall(function()
        Fluent:Destroy()
    end)
end

if g then
    g.UniversalCombatCleanup = UnloadScript
    g.lpl_FearlessCombatCleanup = UnloadScript
end

Tabs.Config:AddButton({
    Title = "Unload",
    Func = UnloadScript,
})

RunService:BindToRenderStep("lpl_FluentCombatESP", Enum.RenderPriority.Camera.Value + 1, function()
    if isUnloaded then return end
    local cam = GetCamera()
    if not cam then return end

    local center = GetAimPoint()
    local activeFov = State.Blatant.BlatantFullMode and State.Blatant.BlatantFOV or State.Aimbot.FOVRadius
    fovCircle.Position = center
    fovCircle.Radius = activeFov
    fovCircle.Color = State.Aimbot.FOVColor
    fovCircle.Visible = State.Aimbot.ShowFOV and (State.Aimbot.Enabled or State.Blatant.BlatantFullMode)

    local myChar = LocalPlayer.Character
    local myRoot = myChar and myChar:FindFirstChild("HumanoidRootPart")
    local closestHead = nil
    local shortest = activeFov

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr == LocalPlayer then continue end
        local e = ESP_Objects[plr]
        local char = plr.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")
        local head = char and char:FindFirstChild("Head")
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        local alive = root and head and hum and hum.Health > 0
        local mate = IsTeammate(plr)

        if e then
            if State.ESP.Enabled and alive and not (State.ESP.TeamCheck and mate) then
                if State.ESP.ShowBoxes then
                    local topP, topOk = cam:WorldToViewportPoint(head.Position + Vector3.new(0, 0.8, 0))
                    local botP, botOk = cam:WorldToViewportPoint(root.Position - Vector3.new(0, 3.0, 0))
                    if topOk and botOk then
                        local h = math.max(12, math.abs(botP.Y - topP.Y))
                        local w = math.max(8, h * 0.55)
                        e.Box.Size = Vector2.new(w, h)
                        e.Box.Position = Vector2.new(((topP.X + botP.X) * 0.5) - (w * 0.5), math.min(topP.Y, botP.Y))
                        e.Box.Color = State.ESP.ESPColor
                        e.Box.Visible = true
                    else
                        e.Box.Visible = false
                    end
                else
                    e.Box.Visible = false
                end

                local hTop, hOk = cam:WorldToViewportPoint(head.Position + Vector3.new(0, 0.7, 0))
                if (State.ESP.ShowNames or State.ESP.ShowDistance) and hOk then
                    local line = ""
                    if State.ESP.ShowNames then line = plr.DisplayName .. " (@" .. plr.Name .. ")" end
                    if State.ESP.ShowDistance and myRoot then
                        line = line .. (line ~= "" and "\n" or "") .. "[" .. math.floor((myRoot.Position - root.Position).Magnitude) .. " studs]"
                    end
                    e.Text.Text = line
                    e.Text.Position = Vector2.new(hTop.X, hTop.Y - 24)
                    e.Text.Visible = true
                else
                    e.Text.Visible = false
                end
            else
                e.Box.Visible = false
                e.Text.Visible = false
            end
        end

        local canAim = State.Blatant.BlatantFullMode or State.Aimbot.Enabled
        if canAim and alive and not (State.Aimbot.TeamCheck and mate) then
            local sp, onScreen = cam:WorldToViewportPoint(head.Position)
            if onScreen then
                local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
                if d < shortest then
                    shortest = d
                    closestHead = head
                end
            end
        end
    end

    if closestHead and (State.Blatant.BlatantFullMode or (State.Aimbot.Enabled and UserInputService:IsKeyDown(State.Aimbot.HoldKey))) then
        local targetCF = CFrame.lookAt(cam.CFrame.Position, closestHead.Position)
        local alpha = State.Blatant.BlatantFullMode and 1 or State.Aimbot.Smoothness
        cam.CFrame = cam.CFrame:Lerp(targetCF, alpha)
    end
end)

task.defer(function()
    local autoCfg = readAutoload(ConfigState.PlaceAutoload) or readAutoload(ConfigState.GlobalAutoload)
    if autoCfg then
        loadConfig(autoCfg, true)
    end
    refreshAutoloadStatus()
end)
