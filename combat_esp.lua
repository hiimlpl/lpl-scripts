-- ============================================================================
-- 1. LOADER COMPACT & CLEANUP PROPRE (SANS BLOQUER ÉCHAP / MENUS)
-- ============================================================================
local g = (type(getgenv) == "function") and getgenv() or nil
local LOADER_URL = "https://gist.githubusercontent.com/hiimlpl/fb160feeeb10e64ba4cd13bb69fdc916/raw/loader.lua"

local function destroyOldInstances()
    if g then
        for _, key in ipairs({ "UniversalCombatCleanup", "lpl_FearlessCombatCleanup" }) do
            if type(g[key]) == "function" then
                pcall(g[key])
                g[key] = nil
            end
        end
    end

    local roots = { game:GetService("CoreGui") }
    local lp = game:GetService("Players").LocalPlayer
    local pg = lp and lp:FindFirstChildOfClass("PlayerGui")
    if pg then table.insert(roots, pg) end
    if type(gethui) == "function" then
        pcall(function()
            local hg = gethui()
            if hg then table.insert(roots, hg) end
        end)
    end

    for _, root in ipairs(roots) do
        for _, child in ipairs(root:GetChildren()) do
            if child:IsA("ScreenGui") or child:IsA("Folder") or child:IsA("Frame") then
                local low = string.lower(child.Name)
                local match = string.find(low, "linoria", 1, true)
                    or string.find(low, "fearless", 1, true)
                    or string.find(low, "lpl", 1, true)
                if not match then
                    for _, d in ipairs(child:GetDescendants()) do
                        if (d:IsA("TextLabel") or d:IsA("TextButton")) and string.find(d.Text, "lpl | Fearless Contract", 1, true) then
                            match = true
                            break
                        end
                    end
                end
                if match then pcall(function() child:Destroy() end) end
            end
        end
    end
end

destroyOldInstances()
if g then g.lpl_FearlessCombatRunning = true end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local CoreGui = game:GetService("CoreGui")

local LocalPlayer = Players.LocalPlayer
local function GetCamera() return workspace.CurrentCamera end

local queueTeleport = queue_on_teleport or (syn and syn.queue_on_teleport) or (fluxus and fluxus.queue_on_teleport)
if type(queueTeleport) == "function" and not (g and g.UniversalCombatTeleportHooked) then
    if g then g.UniversalCombatTeleportHooked = true end
    local queued = false
    LocalPlayer.OnTeleport:Connect(function(tpState)
        if not queued and (tpState == Enum.TeleportState.Started or tpState == Enum.TeleportState.InProgress or tpState == Enum.TeleportState.WaitingForServer) then
            queued = true
            pcall(function()
                queueTeleport(('loadstring(game:HttpGet("%s?t=" .. tostring(os.time())))()'):format(LOADER_URL))
            end)
        end
    end)
end

local function loadLinoria()
    local urls = {
        "https://raw.githubusercontent.com/violin-suzutsuki/LinoriaLib/main/Library.lua",
        "https://raw.githubusercontent.com/wally-rblx/LinoriaLib/main/Library.lua",
    }
    for _, url in ipairs(urls) do
        local ok, res = pcall(function() return loadstring(game:HttpGet(url))() end)
        if ok and type(res) == "table" and type(res.CreateWindow) == "function" then
            return res
        end
    end
end

local Library = loadLinoria()
if not Library then
    warn("[lpl | Fearless Contract] Impossible de charger Linoria.")
    return
end

-- ============================================================================
-- 2. CATALOGUE DES SKINS & ETAT PAR MODULE INDEPENDANT
-- ============================================================================
local SkinCatalogData = {
    Classic = { ["Forsaken Classic (Gold)"] = "c612138e-4007-6d0c-64ad-3690c65ee4a7", ["Standard Classic"] = "24aee897-4cdc-b0fd-e596-1ba90fa6d1b2" },
    Shorty = { ["Neptune Shorty"] = "646e713f-4999-6c56-094c-dd9114bdb35a" },
    Frenzy = { ["Standard Frenzy"] = "f06657f3-48b6-6314-7235-a9a2749df5b9" },
    Ghost = { ["Gaia's Vengeance Ghost"] = "daed0e44-4ab6-22b4-a5a5-57a4957a056b", ["Prime Ghost"] = "a1d885fc-8cb5-5fba-8305-8f2599f808f2" },
    Bandit = { ["Standard Bandit"] = "b576b9f1-407d-310a-6009-6287fb6829bc" },
    Revolver = { ["Singularity Sheriff"] = "bfd9e773-4376-1f6a-98f2-dc93f0c0607c", ["Standard Sheriff"] = "1ef6ba68-4dbe-30c7-6bc8-93a6c6f13f04" },
    Stinger = { ["Standard Stinger"] = "940fb417-4a9c-3004-41f5-3e8f1f4178b2" },
    SilentSMG = { ["Prime Spectre"] = "20807bd8-4259-35e5-e54e-c1b214f58cc8", ["Standard Spectre"] = "f01d1307-4299-42f5-2c5e-7dab7e69ab19" },
    Bucky = { ["Standard Bucky"] = "70c97fb2-4d79-d4bb-5173-a1888cd4bfd9" },
    Scattergun = { ["Standard Judge"] = "acd26127-48ff-8b9e-7ba6-b989af8a4b24" },
    Bulldog = { ["Prime Bulldog"] = "100ecbc6-7b4d-5199-84e4-785c94400e86", ["Standard Bulldog"] = "724a7f42-4315-eccf-0e76-77bdd3ec2e09" },
    Ranger = { ["Solarstride Guardian"] = "41e6c204-4ba2-31dc-70b4-4d99b4ac9668", ["Standard Guardian"] = "3bf1e8e0-47e8-f27a-6054-929575f41a54" },
    Phantom = { ["Champions 2024 Phantom"] = "cc1da8cd-452f-a007-0bf8-b68a471c3a6e", ["Champions 2026 Phantom"] = "7b17cfbb-4d50-4908-9da5-18afb3a63d8a", ["Recon Phantom"] = "d67b929f-4431-61c0-286e-3ebf3d11c4af" },
    AK = {
        ["Champions 2021 Vandal"] = "9bf19b77-4b33-7203-9f2c-16932970622f",
        ["Forsaken Vandal (Gold)"] = "437307c6-424c-6a48-9738-949b91166353",
        ["Prelude to Chaos Vandal"] = "522a264e-4ca7-adb0-6cf1-28b2ef938727",
        ["Primordium Vandal"] = "a70fd508-44ea-8de3-3b30-d3a7eb9db42e",
        ["Solarstride Vandal"] = "6d0e7907-45e1-ca59-3bd4-66a454963957",
        ["Standard Vandal"] = "27f21d97-4c4b-bd1c-1f08-31830ab0be84",
    },
    Warden = { ["Prime Warden"] = "847bfb00-1540-5a44-9d5e-a15f65a2cb25", ["Standard Warden"] = "61d99a36-4033-0fa9-2c94-71aaf901e120" },
    Marshal = { ["Neo Frontier Marshal"] = "d70d33ff-4a88-bf66-f256-bcb05fa9bd60" },
    Outlaw = { ["Prime Outlaw"] = "27590e9b-6413-5545-b63f-3952f2325528", ["Standard Outlaw"] = "740b9572-44b1-57bf-767e-6aa01811f94d" },
    Harpoon = { ["Forsaken Operator (Gold)"] = "c692e38e-4f38-0141-d0c9-aa99fab9362a", ["Standard Operator"] = "d1f2920f-469a-3431-ad96-96afbd0017f2" },
    Ares = { ["Standard Ares"] = "5305d9c4-4f46-fbf4-9e9a-dea772c263b5" },
    Anvil = { ["Standard Odin"] = "f454efd1-49cb-372f-7096-d394df615308" },
    Knife = {
        ["Champions 2021 Karambit"] = "1ea64c8d-43c4-fce8-7354-01bdd6c0ee17",
        ["Champions 2026 Fan"] = "f401b55f-4b7d-c7a5-d698-a5ab0a54df39",
        ["Kuronami no Yaiba"] = "e37229ed-4ddf-5e7e-e744-8fba60fa2c37",
        ["Prime Kunai"] = "03294feb-2642-5e87-b21f-ad8f21bbcf90",
        ["Solarstride Flamethrower"] = "846e2477-46bf-a583-0d35-8db82054e53a",
        ["Standard Knife"] = "12cc9ed2-4430-d2fe-3064-f7a19b1ba7c7",
        ["Xenohunter Knife"] = "c5482640-4652-6948-29c6-769e8198db27",
    },
}

local SkinVisualThemes = {
    ["Prelude to Chaos Vandal"] = { Color = Color3.fromRGB(130, 65, 220), Material = Enum.Material.Neon },
    ["Forsaken Vandal (Gold)"] = { Color = Color3.fromRGB(245, 195, 55), Material = Enum.Material.Metal },
    ["Champions 2021 Vandal"] = { Color = Color3.fromRGB(220, 175, 70), Material = Enum.Material.SmoothPlastic },
    ["Primordium Vandal"] = { Color = Color3.fromRGB(210, 55, 45), Material = Enum.Material.SmoothPlastic },
    ["Solarstride Vandal"] = { Color = Color3.fromRGB(255, 145, 40), Material = Enum.Material.Neon },
    ["Kuronami no Yaiba"] = { Color = Color3.fromRGB(45, 165, 255), Material = Enum.Material.Neon },
    ["Prime Kunai"] = { Color = Color3.fromRGB(235, 240, 255), Material = Enum.Material.Metal },
    ["Champions 2021 Karambit"] = { Color = Color3.fromRGB(225, 180, 75), Material = Enum.Material.Metal },
    ["Champions 2026 Fan"] = { Color = Color3.fromRGB(255, 95, 130), Material = Enum.Material.SmoothPlastic },
    ["Solarstride Flamethrower"] = { Color = Color3.fromRGB(255, 130, 35), Material = Enum.Material.Neon },
    ["Xenohunter Knife"] = { Color = Color3.fromRGB(90, 95, 110), Material = Enum.Material.Metal },
}

local WeaponList = {}
for weaponName in pairs(SkinCatalogData) do table.insert(WeaponList, weaponName) end
table.sort(WeaponList)

local function getSkinsForWeapon(weaponName)
    local out = {}
    local map = SkinCatalogData[weaponName]
    if type(map) == "table" then
        for skinName in pairs(map) do table.insert(out, skinName) end
        table.sort(out)
    end
    return out
end

local State = {
    Aimbot = {
        Enabled = true,
        ShowFOV = true,
        HideFOV = false,
        FOVRadius = 110,
        Smoothness = 0.25,
        TeamCheck = true,
        VisibilityCheck = false,
        HoldKey = Enum.KeyCode.Underscore,
        FOVColor = Color3.fromRGB(255, 255, 255),
    },
    Triggerbot = {
        Enabled = false,
        Delay = 0.06,
        HeadOnly = false,
    },
    Blatant = {
        SnapNoSmooth = false,
        BlatantFOV = 118,
        AutoFire = false,
        SilentAim = false,
        SilentAimHeadOnly = true,
        NoRecoil = true,
        RecoilReduction = 0.85,
        NoSpread = true,
        SpreadReduction = 0.90,
    },
    Movement = {
        AutoBHop = true,
        BHopDelay = 0.015,
    },
    ESP = {
        Enabled = true,
        ShowSkeleton = true,
        ShowBoxes = true,
        ShowOutline = true,
        ShowNames = true,
        ShowDistance = true,
        TeamCheck = true,
        ESPColor = Color3.fromRGB(255, 65, 65),
        TextColor = Color3.fromRGB(255, 255, 255),
    },
    Spoof = {
        Mode = "Off",
    },
    Skins = {
        SelectedWeapon = "AK",
        SelectedSkin = "Prelude to Chaos Vandal",
        AutoEquipOnSpawn = true,
        LocalSkinFallback = true,
        SavedSkins = { AK = "Prelude to Chaos Vandal" },
    },
}

local ConfigState = {
    Root = "lpl_boost_configs",
    Folder = "lpl_boost_configs/combat_configs",
    GlobalAutoload = "lpl_boost_configs/combat_autoload_global.json",
    PlaceAutoload = "lpl_boost_configs/combat_autoload_place.json",
    Name = "default",
    Selected = "default",
}

local R15_BONES = {
    {"Head", "UpperTorso"}, {"UpperTorso", "LowerTorso"},
    {"UpperTorso", "LeftUpperArm"}, {"LeftUpperArm", "LeftLowerArm"}, {"LeftLowerArm", "LeftHand"},
    {"UpperTorso", "RightUpperArm"}, {"RightUpperArm", "RightLowerArm"}, {"RightLowerArm", "RightHand"},
    {"LowerTorso", "LeftUpperLeg"}, {"LeftUpperLeg", "LeftLowerLeg"}, {"LeftLowerLeg", "LeftFoot"},
    {"LowerTorso", "RightUpperLeg"}, {"RightUpperLeg", "RightLowerLeg"}, {"RightLowerLeg", "RightFoot"},
}
local R6_BONES = {
    {"Head", "Torso"}, {"Torso", "Left Arm"}, {"Torso", "Right Arm"},
    {"Torso", "Left Leg"}, {"Torso", "Right Leg"},
}
local MAX_BONES = math.max(#R15_BONES, #R6_BONES)

-- ============================================================================
-- 3. SYSTEME DE CONFIG REEL & FICHIERS
-- ============================================================================
local function hasFileIO()
    return typeof(writefile) == "function" and typeof(readfile) == "function" and typeof(isfile) == "function"
end

local function ensureDirs()
    if typeof(makefolder) == "function" and typeof(isfolder) == "function" then
        for _, dir in ipairs({ ConfigState.Root, ConfigState.Folder }) do
            pcall(function() if not isfolder(dir) then makefolder(dir) end end)
        end
    end
end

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
        local ok, files = pcall(function() return listfiles(ConfigState.Folder) end)
        if ok and type(files) == "table" then
            for _, f in ipairs(files) do
                local base = tostring(f):match("([^/\\]+)%.json$")
                if base and base ~= "" then table.insert(names, base) end
            end
        end
    end
    table.sort(names)
    if #names == 0 then table.insert(names, "default") end
    return names
end

local function decodeBind(val, fallback)
    if typeof(val) == "EnumItem" then return val end
    if type(val) == "string" then
        local enumName, itemName = string.match(val, "^Enum%.([%w_]+)%.([%w_]+)$")
        if enumName and itemName and Enum[enumName] and Enum[enumName][itemName] then
            return Enum[enumName][itemName]
        end
        if Enum.KeyCode[val] then return Enum.KeyCode[val] end
    end
    return fallback or Enum.KeyCode.Underscore
end

local function notify(msg, dur)
    if Library and type(Library.Notify) == "function" then
        pcall(function() Library:Notify(tostring(msg), dur or 2.5) end)
    end
end

-- ============================================================================
-- 4. MODULES INDEPENDANTS (AIMBOT | TRIGGERBOT | BLATANT)
-- ============================================================================
local function createFeatureModule(name)
    return {
        Name = name,
        Enabled = false,
        connections = {},
        DisconnectAll = function(self)
            for _, conn in ipairs(self.connections) do
                pcall(function() conn:Disconnect() end)
            end
            table.clear(self.connections)
        end,
    }
end

local AimbotMod = createFeatureModule("Aimbot")
local TriggerbotMod = createFeatureModule("Triggerbot")
local BlatantMod = createFeatureModule("Blatant")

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

local function getClosestTargetInFOV(maxScreenDist, headOnly)
    local cam = GetCamera()
    if not cam then return nil end
    local center = GetAimPoint()
    local bestPart, bestDist = nil, maxScreenDist

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr == LocalPlayer or (State.Aimbot.TeamCheck and IsTeammate(plr)) then continue end
        local char = plr.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not char or not hum or hum.Health <= 0 then continue end

        local part = (headOnly and char:FindFirstChild("Head"))
            or char:FindFirstChild("Head")
            or char:FindFirstChild("HumanoidRootPart")
            or char:FindFirstChild("UpperTorso")
        if not part then continue end

        local sp, onScreen = cam:WorldToViewportPoint(part.Position)
        if onScreen then
            local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
            if d < bestDist then
                bestDist = d
                bestPart = part
            end
        end
    end
    return bestPart
end

-- ============================================================================
-- 5. INTERFACE LINORIA UI & ONGLETS INDEPENDANTS
-- ============================================================================
local Window = Library:CreateWindow({
    Title = "lpl | Fearless Contract",
    Center = true,
    AutoShow = true,
    TabPadding = 6,
    MenuFadeTime = 0.15,
})

local function findLinoriaGui()
    local targets = { CoreGui }
    local pGui = LocalPlayer and LocalPlayer:FindFirstChildOfClass("PlayerGui")
    if pGui then table.insert(targets, pGui) end
    if type(gethui) == "function" then
        pcall(function()
            local hg = gethui()
            if hg then table.insert(targets, hg) end
        end)
    end
    for _, parent in ipairs(targets) do
        for _, child in ipairs(parent:GetChildren()) do
            if child:IsA("ScreenGui") then
                for _, d in ipairs(child:GetDescendants()) do
                    if (d:IsA("TextLabel") or d:IsA("TextButton")) and string.find(d.Text, "lpl | Fearless Contract", 1, true) then
                        return child
                    end
                end
            end
        end
    end
end

local linoriaGui = findLinoriaGui()

task.defer(function()
    pcall(function()
        local cam = GetCamera()
        local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
        local w = math.clamp(vp.X * 0.42, 460, 580)
        local h = math.clamp(vp.Y * 0.56, 320, 440)
        local pos = UDim2.fromOffset(math.floor((vp.X - w) * 0.5), math.floor((vp.Y - h) * 0.5))
        if Window and Window.HolderFrame then
            Window.HolderFrame.Size = UDim2.fromOffset(w, h)
            Window.HolderFrame.Position = pos
        elseif linoriaGui then
            for _, child in ipairs(linoriaGui:GetChildren()) do
                if child:IsA("Frame") and child.Size.X.Offset > 250 then
                    child.Size = UDim2.fromOffset(w, h)
                    child.Position = pos
                    break
                end
            end
        end
    end)
end)

local uiRefs = {}

-- [Onglet 1 : Aimbot (Indépendant)]
local AimbotTab = Window:AddTab("Aimbot")
local AimbotBox = AimbotTab:AddLeftGroupbox("Aimbot & FOV")

uiRefs.aimToggle = AimbotBox:AddToggle("AimbotEnabledToggle", {
    Text = "Enable Aimbot",
    Default = State.Aimbot.Enabled,
    Callback = function(v)
        State.Aimbot.Enabled = v
        AimbotMod.Enabled = v
    end,
})
uiRefs.fovToggle = AimbotBox:AddToggle("AimbotShowFOVToggle", {
    Text = "Show FOV Circle",
    Default = State.Aimbot.ShowFOV,
    Callback = function(v) State.Aimbot.ShowFOV = v end,
})
uiRefs.hideFovToggle = AimbotBox:AddToggle("AimbotHideFOVToggle", {
    Text = "Hide FOV Circle",
    Default = State.Aimbot.HideFOV,
    Callback = function(v) State.Aimbot.HideFOV = v end,
})
uiRefs.fovSlider = AimbotBox:AddSlider("AimbotFOVSlider", {
    Text = "FOV Radius",
    Default = State.Aimbot.FOVRadius,
    Min = 20, Max = 400, Rounding = 0, Compact = false,
    Callback = function(v) State.Aimbot.FOVRadius = v end,
})
uiRefs.smoothSlider = AimbotBox:AddSlider("AimbotSmoothnessSlider", {
    Text = "Aimbot Smoothness",
    Default = State.Aimbot.Smoothness,
    Min = 0.05, Max = 1, Rounding = 2, Compact = false,
    Callback = function(v) State.Aimbot.Smoothness = v end,
})
uiRefs.teamToggle = AimbotBox:AddToggle("AimbotTeamCheckToggle", {
    Text = "Team Check (Ignore Teammates)",
    Default = State.Aimbot.TeamCheck,
    Callback = function(v) State.Aimbot.TeamCheck = v end,
})
uiRefs.visToggle = AimbotBox:AddToggle("AimbotVisCheckToggle", {
    Text = "Wall / Visibility Check",
    Default = State.Aimbot.VisibilityCheck,
    Callback = function(v) State.Aimbot.VisibilityCheck = v end,
})

-- [Onglet 2 : Triggerbot (Indépendant)]
local TriggerTab = Window:AddTab("Triggerbot")
local TriggerBox = TriggerTab:AddLeftGroupbox("Triggerbot")

uiRefs.trigToggle = TriggerBox:AddToggle("TriggerbotEnabledToggle", {
    Text = "Enable Triggerbot",
    Default = State.Triggerbot.Enabled,
    Callback = function(v)
        State.Triggerbot.Enabled = v
        TriggerbotMod.Enabled = v
    end,
})
uiRefs.delaySlider = TriggerBox:AddSlider("TriggerbotDelaySlider", {
    Text = "Triggerbot Delay",
    Default = State.Triggerbot.Delay,
    Min = 0.02, Max = 0.5, Rounding = 2, Compact = false,
    Callback = function(v) State.Triggerbot.Delay = v end,
})
uiRefs.headToggle = TriggerBox:AddToggle("TriggerbotHeadToggle", {
    Text = "Triggerbot Head Only",
    Default = State.Triggerbot.HeadOnly,
    Callback = function(v) State.Triggerbot.HeadOnly = v end,
})

-- [Onglet 3 : Blatant (Indépendant)]
local BlatantTab = Window:AddTab("Blatant")
local BlatantBox = BlatantTab:AddLeftGroupbox("Blatant & Gun Mods")

uiRefs.blatantSnapToggle = BlatantBox:AddToggle("BlatantSnapToggle", {
    Text = "Blatant Snap (No Smooth)",
    Default = State.Blatant.SnapNoSmooth,
    Callback = function(v)
        State.Blatant.SnapNoSmooth = v
        BlatantMod.Enabled = v or State.Blatant.AutoFire or State.Blatant.SilentAim or State.Blatant.NoRecoil or State.Blatant.NoSpread
    end,
})
uiRefs.blatantFovSlider = BlatantBox:AddSlider("BlatantFOVSlider", {
    Text = "Blatant FOV",
    Default = State.Blatant.BlatantFOV,
    Min = 20, Max = 600, Rounding = 0, Compact = false,
    Callback = function(v) State.Blatant.BlatantFOV = v end,
})
uiRefs.blatantAutoFireToggle = BlatantBox:AddToggle("BlatantAutoFireToggle", {
    Text = "Blatant Auto-Fire",
    Default = State.Blatant.AutoFire,
    Callback = function(v)
        State.Blatant.AutoFire = v
        BlatantMod.Enabled = v or State.Blatant.SnapNoSmooth or State.Blatant.SilentAim or State.Blatant.NoRecoil or State.Blatant.NoSpread
    end,
})
uiRefs.silentToggle = BlatantBox:AddToggle("SilentAimEnabledToggle", {
    Text = "Enable Silent Aim",
    Default = State.Blatant.SilentAim,
    Callback = function(v)
        State.Blatant.SilentAim = v
        BlatantMod.Enabled = v or State.Blatant.SnapNoSmooth or State.Blatant.AutoFire or State.Blatant.NoRecoil or State.Blatant.NoSpread
    end,
})
uiRefs.silentHeadToggle = BlatantBox:AddToggle("SilentAimHeadOnlyToggle", {
    Text = "Silent Aim Head Only",
    Default = State.Blatant.SilentAimHeadOnly,
    Callback = function(v) State.Blatant.SilentAimHeadOnly = v end,
})
uiRefs.noRecoilToggle = BlatantBox:AddToggle("NoRecoilEnabledToggle", {
    Text = "No Recoil (Cam Stabilizer)",
    Default = State.Blatant.NoRecoil,
    Callback = function(v)
        State.Blatant.NoRecoil = v
        BlatantMod.Enabled = v or State.Blatant.SnapNoSmooth or State.Blatant.AutoFire or State.Blatant.SilentAim or State.Blatant.NoSpread
    end,
})
uiRefs.recoilSlider = BlatantBox:AddSlider("RecoilReductionSlider", {
    Text = "Recoil Reduction",
    Default = State.Blatant.RecoilReduction,
    Min = 0.1, Max = 1, Rounding = 2, Compact = false,
    Callback = function(v) State.Blatant.RecoilReduction = v end,
})
uiRefs.noSpreadToggle = BlatantBox:AddToggle("NoSpreadEnabledToggle", {
    Text = "No Spread (SMG Tight)",
    Default = State.Blatant.NoSpread,
    Callback = function(v)
        State.Blatant.NoSpread = v
        BlatantMod.Enabled = v or State.Blatant.SnapNoSmooth or State.Blatant.AutoFire or State.Blatant.SilentAim or State.Blatant.NoRecoil
    end,
})
uiRefs.spreadSlider = BlatantBox:AddSlider("SpreadReductionSlider", {
    Text = "Spread Reduction",
    Default = State.Blatant.SpreadReduction,
    Min = 0.1, Max = 1, Rounding = 2, Compact = false,
    Callback = function(v) State.Blatant.SpreadReduction = v end,
})

-- [Onglet 4 : Movement]
local MoveTab = Window:AddTab("Movement")
local MoveBox = MoveTab:AddLeftGroupbox("Bunny Hop")

uiRefs.bhopToggle = MoveBox:AddToggle("AutoBHopToggle", {
    Text = "Auto B-Hop (Hold Space)",
    Default = State.Movement.AutoBHop,
    Callback = function(v) State.Movement.AutoBHop = v end,
})
uiRefs.bhopDelaySlider = MoveBox:AddSlider("AutoBHopDelaySlider", {
    Text = "Jump Cooldown",
    Default = State.Movement.BHopDelay,
    Min = 0.01, Max = 0.15, Rounding = 3, Compact = false,
    Callback = function(v) State.Movement.BHopDelay = v end,
})

-- [Onglet 5 : ESP]
local ESPTab = Window:AddTab("ESP")
local ESPBox = ESPTab:AddLeftGroupbox("ESP")

uiRefs.espToggle = ESPBox:AddToggle("ESPEnabledToggle", {
    Text = "Enable ESP",
    Default = State.ESP.Enabled,
    Callback = function(v) State.ESP.Enabled = v end,
})
uiRefs.skelToggle = ESPBox:AddToggle("ESPSkeletonToggle", {
    Text = "Skeleton Bones",
    Default = State.ESP.ShowSkeleton,
    Callback = function(v) State.ESP.ShowSkeleton = v end,
})
uiRefs.boxToggle = ESPBox:AddToggle("ESPBoxesToggle", {
    Text = "2D Boxes",
    Default = State.ESP.ShowBoxes,
    Callback = function(v) State.ESP.ShowBoxes = v end,
})
uiRefs.outlineToggle = ESPBox:AddToggle("ESPModelOutlineToggle", {
    Text = "Real Model Outline",
    Default = State.ESP.ShowOutline,
    Callback = function(v) State.ESP.ShowOutline = v end,
})
uiRefs.nameToggle = ESPBox:AddToggle("ESPShowNamesToggle", {
    Text = "Show Names",
    Default = State.ESP.ShowNames,
    Callback = function(v) State.ESP.ShowNames = v end,
})
uiRefs.distToggle = ESPBox:AddToggle("ESPShowDistToggle", {
    Text = "Show Distance",
    Default = State.ESP.ShowDistance,
    Callback = function(v) State.ESP.ShowDistance = v end,
})
uiRefs.espTeamToggle = ESPBox:AddToggle("ESPTeamCheckToggle", {
    Text = "ESP Team Check (Hide Teammates)",
    Default = State.ESP.TeamCheck,
    Callback = function(v) State.ESP.TeamCheck = v end,
})
ESPBox:AddLabel("ESP Color"):AddColorPicker("ESPColorPicker", {
    Default = State.ESP.ESPColor,
    Title = "ESP Color",
    Callback = function(v) State.ESP.ESPColor = v end,
})

-- [Onglet 6 : Spoof]
local SpoofTab = Window:AddTab("Spoof")
local SpoofBox = SpoofTab:AddLeftGroupbox("Spoof")

local spoofAliases, spoofOriginals = {}, {}
local spoofPool = { "VexPlayz", "KairoAim", "ZedShot", "MyloArc", "NoxRim", "SolisTap", "JaxFade", "TobyFlick" }
local spoofQueued = false

local function getAlias(plr)
    if not spoofAliases[plr.UserId] then
        spoofAliases[plr.UserId] = spoofPool[math.random(1, #spoofPool)] .. tostring(math.random(10, 999))
    end
    return spoofAliases[plr.UserId]
end

local function buildSpoofMap()
    local map = {}
    if State.Spoof.Mode == "User Only" then
        local a = getAlias(LocalPlayer)
        if LocalPlayer.Name ~= "" then map[LocalPlayer.Name] = a end
        if LocalPlayer.DisplayName ~= "" then map[LocalPlayer.DisplayName] = a end
    elseif State.Spoof.Mode == "Everyone" then
        for _, plr in ipairs(Players:GetPlayers()) do
            local a = getAlias(plr)
            if plr.Name ~= "" then map[plr.Name] = a end
            if plr.DisplayName ~= "" then map[plr.DisplayName] = a end
        end
    end
    return map
end

local function applySpoofToLabel(lbl, map)
    if not lbl or not lbl:IsA("TextLabel") or lbl.Text == "" then return end
    local base = spoofOriginals[lbl] or lbl.Text
    local updated = base
    for realName, fakeName in pairs(map) do
        updated = string.gsub(updated, realName, fakeName)
    end
    if updated ~= base then
        spoofOriginals[lbl] = base
        pcall(function() lbl.Text = updated end)
    end
end

local function refreshSpoofLabels()
    if State.Spoof.Mode == "Off" then
        for lbl, orig in pairs(spoofOriginals) do
            if lbl and lbl.Parent then pcall(function() lbl.Text = orig end) end
        end
        table.clear(spoofOriginals)
        return
    end
    local map = buildSpoofMap()
    local pGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
    if pGui then
        for _, d in ipairs(pGui:GetDescendants()) do
            if d:IsA("TextLabel") then applySpoofToLabel(d, map) end
        end
    end
end

local function queueSpoofLabel(desc)
    if State.Spoof.Mode == "Off" or not desc or not desc:IsA("TextLabel") or spoofQueued then return end
    spoofQueued = true
    task.delay(0.15, function()
        spoofQueued = false
        if State.Spoof.Mode ~= "Off" and desc.Parent then
            applySpoofToLabel(desc, buildSpoofMap())
        end
    end)
end

uiRefs.spoofDropdown = SpoofBox:AddDropdown("SpoofModeDropdown", {
    Values = { "Off", "User Only", "Everyone" },
    Default = State.Spoof.Mode,
    Multi = false,
    Text = "Spoof Mode",
    Callback = function(v)
        if v then
            State.Spoof.Mode = tostring(v)
            refreshSpoofLabels()
        end
    end,
})

-- [Onglet 7 : Skins]
local SkinsTab = Window:AddTab("Skins")
local SkinsBox = SkinsTab:AddLeftGroupbox("Skin Changer")
local lastEquipTick = {}

local function getActiveSkinRemote()
    local remotes = ReplicatedStorage:FindFirstChild("Remotes")
    if not remotes then return nil end
    local lobbyRemote = remotes:FindFirstChild("LobbyAction")
    local skinRemote = remotes:FindFirstChild("SkinAction")
    local pGui = LocalPlayer and LocalPlayer:FindFirstChildOfClass("PlayerGui")
    if lobbyRemote and pGui then
        for _, gui in ipairs(pGui:GetChildren()) do
            if gui:IsA("ScreenGui") and gui.Enabled then
                local n = string.lower(gui.Name)
                if string.find(n, "lobby", 1, true) or string.find(n, "menu", 1, true) then
                    return lobbyRemote
                end
            end
        end
    end
    return skinRemote or lobbyRemote
end

local function applyLocalSkinVisual(skinName)
    if not State.Skins.LocalSkinFallback then return end
    local theme = SkinVisualThemes[skinName]
    if not theme then return end
    local cam = GetCamera()
    local roots = {}
    if cam then table.insert(roots, cam) end
    if LocalPlayer.Character then table.insert(roots, LocalPlayer.Character) end

    for _, root in ipairs(roots) do
        for _, desc in ipairs(root:GetDescendants()) do
            if desc:IsA("BasePart") then
                local n = string.lower(desc.Name)
                if string.find(n, "body", 1, true) or string.find(n, "frame", 1, true) or string.find(n, "slide", 1, true)
                    or string.find(n, "blade", 1, true) or string.find(n, "receiver", 1, true) or string.find(n, "barrel", 1, true)
                    or string.find(n, "gun", 1, true) or string.find(n, "knife", 1, true) then
                    pcall(function()
                        desc.Color = theme.Color
                        if theme.Material then desc.Material = theme.Material end
                    end)
                end
            end
        end
    end
end

local function fireSkinRemote(weaponName, skinName, force)
    local wName = tostring(weaponName or "")
    local wMap = SkinCatalogData[wName]
    if not wMap then return false end

    local sName = tostring(skinName or "")
    local skinId = wMap[sName]
    if not skinId then
        local list = getSkinsForWeapon(wName)
        sName = list[1] or ""
        skinId = sName ~= "" and wMap[sName] or nil
    end
    if not skinId then return false end

    local now = os.clock()
    if not force and lastEquipTick[wName] and (now - lastEquipTick[wName]) < 0.35 then
        applyLocalSkinVisual(sName)
        return true, sName
    end

    local remote = getActiveSkinRemote()
    local ok = false
    if remote then
        ok = pcall(function() remote:FireServer("Equip", wName, skinId) end)
    end
    applyLocalSkinVisual(sName)
    if ok then lastEquipTick[wName] = now end
    return ok or State.Skins.LocalSkinFallback, sName
end

local function equipSelectedSkin(weaponName, skinName, saveToProfile)
    local wName = tostring(weaponName or State.Skins.SelectedWeapon or "AK")
    if not SkinCatalogData[wName] then
        notify("Arme inconnue : " .. wName)
        return
    end
    local ok, appliedName = fireSkinRemote(wName, skinName, true)
    if not ok then
        notify("Impossible d'équiper le skin pour " .. wName)
        return
    end
    if saveToProfile ~= false and appliedName and appliedName ~= "" then
        if type(State.Skins.SavedSkins) ~= "table" then State.Skins.SavedSkins = {} end
        State.Skins.SavedSkins[wName] = appliedName
    end
    notify("Equipé : " .. tostring(appliedName) .. " (" .. wName .. ")")
end

local function equipAllSavedSkins(silent, force)
    if type(State.Skins.SavedSkins) ~= "table" then return end
    local count = 0
    for wName, sName in pairs(State.Skins.SavedSkins) do
        if SkinCatalogData[wName] and type(sName) == "string" and sName ~= "" then
            if fireSkinRemote(wName, sName, force) then
                count += 1
                task.wait(0.06)
            end
        end
    end
    if not silent then notify("Skins réappliqués (" .. tostring(count) .. ")") end
end

local function detectWeaponFromInstance(inst)
    if not inst then return nil end
    local name = string.lower(inst.Name)
    for weaponName in pairs(SkinCatalogData) do
        local wLow = string.lower(weaponName)
        if name == wLow or string.find(name, wLow, 1, true) then return weaponName end
    end
    if string.find(name, "vandal", 1, true) then return "AK" end
    if string.find(name, "phantom", 1, true) then return "Phantom" end
    if string.find(name, "bulldog", 1, true) then return "Bulldog" end
    if string.find(name, "knife", 1, true) or string.find(name, "karambit", 1, true) or string.find(name, "kunai", 1, true) or string.find(name, "fan", 1, true) or string.find(name, "yaiba", 1, true) then return "Knife" end
    if string.find(name, "sheriff", 1, true) then return "Revolver" end
    if string.find(name, "spectre", 1, true) then return "SilentSMG" end
    if string.find(name, "guardian", 1, true) then return "Ranger" end
    if string.find(name, "operator", 1, true) then return "Harpoon" end
    if string.find(name, "odin", 1, true) then return "Anvil" end
    if string.find(name, "judge", 1, true) then return "Scattergun" end
    return nil
end

local initialSkins = getSkinsForWeapon(State.Skins.SelectedWeapon)
if not SkinCatalogData[State.Skins.SelectedWeapon][State.Skins.SelectedSkin] then
    State.Skins.SelectedSkin = initialSkins[1] or ""
end

uiRefs.autoEquipToggle = SkinsBox:AddToggle("AutoEquipOnSpawnToggle", {
    Text = "Auto Equip on Spawn",
    Default = State.Skins.AutoEquipOnSpawn,
    Callback = function(v) State.Skins.AutoEquipOnSpawn = v end,
})
uiRefs.localSkinToggle = SkinsBox:AddToggle("LocalSkinFallbackToggle", {
    Text = "Local Visual Override",
    Default = State.Skins.LocalSkinFallback,
    Callback = function(v) State.Skins.LocalSkinFallback = v end,
})
uiRefs.weaponDropdown = SkinsBox:AddDropdown("SkinWeaponDropdown", {
    Values = WeaponList,
    Default = State.Skins.SelectedWeapon,
    Multi = false,
    Text = "Weapon",
    Callback = function(v)
        if v and SkinCatalogData[tostring(v)] then
            State.Skins.SelectedWeapon = tostring(v)
            local skins = getSkinsForWeapon(State.Skins.SelectedWeapon)
            local saved = type(State.Skins.SavedSkins) == "table" and State.Skins.SavedSkins[State.Skins.SelectedWeapon] or nil
            State.Skins.SelectedSkin = (saved and SkinCatalogData[State.Skins.SelectedWeapon][saved]) and saved or (skins[1] or "")
            pcall(function()
                if uiRefs.skinDropdown then
                    uiRefs.skinDropdown.Values = skins
                    if uiRefs.skinDropdown.SetValues then uiRefs.skinDropdown:SetValues(skins) end
                    if uiRefs.skinDropdown.SetValue then uiRefs.skinDropdown:SetValue(State.Skins.SelectedSkin) end
                end
            end)
        end
    end,
})
uiRefs.skinDropdown = SkinsBox:AddDropdown("SkinNameDropdown", {
    Values = initialSkins,
    Default = State.Skins.SelectedSkin,
    Multi = false,
    Text = "Skin",
    Callback = function(v) if v then State.Skins.SelectedSkin = tostring(v) end end,
})
SkinsBox:AddButton({ Text = "Equip & Save Skin", Func = function() equipSelectedSkin(State.Skins.SelectedWeapon, State.Skins.SelectedSkin, true) end })
SkinsBox:AddButton({ Text = "Equip All Saved Skins", Func = function() equipAllSavedSkins(false, true) end })

-- [Onglet 8 : Configuration (Fonctionnel sur disque + Autoload Global/Place)]
local ConfigTab = Window:AddTab("Configuration")
local ConfigBox = ConfigTab:AddLeftGroupbox("Configuration")

local function refreshConfigDropdown(selectName)
    local list = listConfigs()
    pcall(function()
        if uiRefs.configDropdown then
            uiRefs.configDropdown.Values = list
            if uiRefs.configDropdown.SetValues then uiRefs.configDropdown:SetValues(list) end
            if selectName and uiRefs.configDropdown.SetValue then uiRefs.configDropdown:SetValue(selectName) end
        end
    end)
end

local function serializeCfg()
    local copiedSkins = {}
    if type(State.Skins.SavedSkins) == "table" then
        for wName, sName in pairs(State.Skins.SavedSkins) do
            if SkinCatalogData[wName] and type(sName) == "string" and SkinCatalogData[wName][sName] then
                copiedSkins[wName] = sName
            end
        end
    end
    return {
        version = 2,
        Aimbot = {
            Enabled = State.Aimbot.Enabled,
            ShowFOV = State.Aimbot.ShowFOV,
            HideFOV = State.Aimbot.HideFOV,
            FOVRadius = State.Aimbot.FOVRadius,
            Smoothness = State.Aimbot.Smoothness,
            TeamCheck = State.Aimbot.TeamCheck,
            VisibilityCheck = State.Aimbot.VisibilityCheck,
            HoldKey = tostring(State.Aimbot.HoldKey),
            FOVColor = { State.Aimbot.FOVColor.R, State.Aimbot.FOVColor.G, State.Aimbot.FOVColor.B },
        },
        Triggerbot = {
            Enabled = State.Triggerbot.Enabled,
            Delay = State.Triggerbot.Delay,
            HeadOnly = State.Triggerbot.HeadOnly,
        },
        Blatant = {
            SnapNoSmooth = State.Blatant.SnapNoSmooth,
            BlatantFOV = State.Blatant.BlatantFOV,
            AutoFire = State.Blatant.AutoFire,
            SilentAim = State.Blatant.SilentAim,
            SilentAimHeadOnly = State.Blatant.SilentAimHeadOnly,
            NoRecoil = State.Blatant.NoRecoil,
            RecoilReduction = State.Blatant.RecoilReduction,
            NoSpread = State.Blatant.NoSpread,
            SpreadReduction = State.Blatant.SpreadReduction,
        },
        Movement = {
            AutoBHop = State.Movement.AutoBHop,
            BHopDelay = State.Movement.BHopDelay,
        },
        ESP = {
            Enabled = State.ESP.Enabled,
            ShowSkeleton = State.ESP.ShowSkeleton,
            ShowBoxes = State.ESP.ShowBoxes,
            ShowOutline = State.ESP.ShowOutline,
            ShowNames = State.ESP.ShowNames,
            ShowDistance = State.ESP.ShowDistance,
            TeamCheck = State.ESP.TeamCheck,
            ESPColor = { State.ESP.ESPColor.R, State.ESP.ESPColor.G, State.ESP.ESPColor.B },
            TextColor = { State.ESP.TextColor.R, State.ESP.TextColor.G, State.ESP.TextColor.B },
        },
        Spoof = { Mode = State.Spoof.Mode },
        Skins = {
            SelectedWeapon = State.Skins.SelectedWeapon,
            SelectedSkin = State.Skins.SelectedSkin,
            AutoEquipOnSpawn = State.Skins.AutoEquipOnSpawn,
            LocalSkinFallback = State.Skins.LocalSkinFallback,
            SavedSkins = copiedSkins,
        },
    }
end

local function applyCfg(data)
    if type(data) ~= "table" then return false end

    local a = type(data.Aimbot) == "table" and data.Aimbot or data
    if type(a.Enabled) == "boolean" then State.Aimbot.Enabled = a.Enabled; AimbotMod.Enabled = a.Enabled end
    if type(a.ShowFOV) == "boolean" then State.Aimbot.ShowFOV = a.ShowFOV end
    if type(a.HideFOV) == "boolean" then State.Aimbot.HideFOV = a.HideFOV end
    if tonumber(a.FOVRadius) then State.Aimbot.FOVRadius = tonumber(a.FOVRadius) end
    if tonumber(a.Smoothness) then State.Aimbot.Smoothness = tonumber(a.Smoothness) end
    if type(a.TeamCheck) == "boolean" then State.Aimbot.TeamCheck = a.TeamCheck end
    if type(a.VisibilityCheck) == "boolean" then State.Aimbot.VisibilityCheck = a.VisibilityCheck end
    State.Aimbot.HoldKey = decodeBind(a.HoldKey, State.Aimbot.HoldKey)
    if type(a.FOVColor) == "table" and #a.FOVColor >= 3 then
        State.Aimbot.FOVColor = Color3.new(tonumber(a.FOVColor[1]) or 1, tonumber(a.FOVColor[2]) or 1, tonumber(a.FOVColor[3]) or 1)
    end

    local t = type(data.Triggerbot) == "table" and data.Triggerbot or data
    local tEn = (type(t.Enabled) == "boolean" and t.Enabled) or (type(data.TriggerbotEnabled) == "boolean" and data.TriggerbotEnabled)
    if type(tEn) == "boolean" then State.Triggerbot.Enabled = tEn; TriggerbotMod.Enabled = tEn end
    local tDel = tonumber(t.Delay) or tonumber(data.TriggerDelay)
    if tDel then State.Triggerbot.Delay = tDel end
    local tHead = (type(t.HeadOnly) == "boolean" and t.HeadOnly) or (type(data.TriggerHeadOnly) == "boolean" and data.TriggerHeadOnly)
    if type(tHead) == "boolean" then State.Triggerbot.HeadOnly = tHead end

    local b = type(data.Blatant) == "table" and data.Blatant or data
    if type(b.SnapNoSmooth) == "boolean" then State.Blatant.SnapNoSmooth = b.SnapNoSmooth end
    if tonumber(b.BlatantFOV) then State.Blatant.BlatantFOV = tonumber(b.BlatantFOV) end
    if type(b.AutoFire) == "boolean" then State.Blatant.AutoFire = b.AutoFire end
    local sEn = (type(b.SilentAim) == "boolean" and b.SilentAim) or (type(data.SilentAimEnabled) == "boolean" and data.SilentAimEnabled)
    if type(sEn) == "boolean" then State.Blatant.SilentAim = sEn end
    local sHead = (type(b.SilentAimHeadOnly) == "boolean" and b.SilentAimHeadOnly) or (type(data.SilentAimHeadOnly) == "boolean" and data.SilentAimHeadOnly)
    if type(sHead) == "boolean" then State.Blatant.SilentAimHeadOnly = sHead end
    local rEn = (type(b.NoRecoil) == "boolean" and b.NoRecoil) or (type(data.NoRecoilEnabled) == "boolean" and data.NoRecoilEnabled)
    if type(rEn) == "boolean" then State.Blatant.NoRecoil = rEn end
    local rRed = tonumber(b.RecoilReduction) or tonumber(data.RecoilReduction)
    if rRed then State.Blatant.RecoilReduction = rRed end
    local spEn = (type(b.NoSpread) == "boolean" and b.NoSpread) or (type(data.NoSpreadEnabled) == "boolean" and data.NoSpreadEnabled)
    if type(spEn) == "boolean" then State.Blatant.NoSpread = spEn end
    local spRed = tonumber(b.SpreadReduction) or tonumber(data.SpreadReduction)
    if spRed then State.Blatant.SpreadReduction = spRed end
    BlatantMod.Enabled = State.Blatant.SnapNoSmooth or State.Blatant.AutoFire or State.Blatant.SilentAim or State.Blatant.NoRecoil or State.Blatant.NoSpread

    local m = type(data.Movement) == "table" and data.Movement or data
    local bhEn = (type(m.AutoBHop) == "boolean" and m.AutoBHop) or (type(data.AutoBHopEnabled) == "boolean" and data.AutoBHopEnabled)
    if type(bhEn) == "boolean" then State.Movement.AutoBHop = bhEn end
    local bhDel = tonumber(m.BHopDelay) or tonumber(data.BHopDelay)
    if bhDel then State.Movement.BHopDelay = bhDel end

    local e = type(data.ESP) == "table" and data.ESP or data
    local eEn = (type(e.Enabled) == "boolean" and e.Enabled) or (type(data.ESPEnabled) == "boolean" and data.ESPEnabled)
    if type(eEn) == "boolean" then State.ESP.Enabled = eEn end
    if type(e.ShowSkeleton) == "boolean" then State.ESP.ShowSkeleton = e.ShowSkeleton end
    if type(e.ShowBoxes) == "boolean" then State.ESP.ShowBoxes = e.ShowBoxes end
    if type(e.ShowOutline) == "boolean" then State.ESP.ShowOutline = e.ShowOutline end
    if type(e.ShowNames) == "boolean" then State.ESP.ShowNames = e.ShowNames end
    if type(e.ShowDistance) == "boolean" then State.ESP.ShowDistance = e.ShowDistance end
    if type(e.TeamCheck) == "boolean" then State.ESP.TeamCheck = e.TeamCheck end
    if type(e.ESPColor) == "table" and #e.ESPColor >= 3 then
        State.ESP.ESPColor = Color3.new(tonumber(e.ESPColor[1]) or 1, tonumber(e.ESPColor[2]) or 0.25, tonumber(e.ESPColor[3]) or 0.25)
    end
    if type(e.TextColor) == "table" and #e.TextColor >= 3 then
        State.ESP.TextColor = Color3.new(tonumber(e.TextColor[1]) or 1, tonumber(e.TextColor[2]) or 1, tonumber(e.TextColor[3]) or 1)
    end

    local sp = type(data.Spoof) == "table" and data.Spoof.Mode or data.SpoofMode
    if type(sp) == "string" then State.Spoof.Mode = sp end

    local sk = type(data.Skins) == "table" and data.Skins or data
    if type(sk.AutoEquipOnSpawn) == "boolean" then State.Skins.AutoEquipOnSpawn = sk.AutoEquipOnSpawn end
    if type(sk.LocalSkinFallback) == "boolean" then State.Skins.LocalSkinFallback = sk.LocalSkinFallback end
    if type(sk.SavedSkins) == "table" then
        local clean = {}
        for wName, sName in pairs(sk.SavedSkins) do
            if SkinCatalogData[wName] and type(sName) == "string" and SkinCatalogData[wName][sName] then
                clean[wName] = sName
            end
        end
        State.Skins.SavedSkins = clean
    end
    if type(sk.SelectedWeapon) == "string" and SkinCatalogData[sk.SelectedWeapon] then
        State.Skins.SelectedWeapon = sk.SelectedWeapon
    end
    if type(sk.SelectedSkin) == "string" then
        State.Skins.SelectedSkin = sk.SelectedSkin
    end

    pcall(function()
        if uiRefs.aimToggle then uiRefs.aimToggle:SetValue(State.Aimbot.Enabled) end
        if uiRefs.fovToggle then uiRefs.fovToggle:SetValue(State.Aimbot.ShowFOV) end
        if uiRefs.hideFovToggle then uiRefs.hideFovToggle:SetValue(State.Aimbot.HideFOV) end
        if uiRefs.fovSlider then uiRefs.fovSlider:SetValue(State.Aimbot.FOVRadius) end
        if uiRefs.smoothSlider then uiRefs.smoothSlider:SetValue(State.Aimbot.Smoothness) end
        if uiRefs.teamToggle then uiRefs.teamToggle:SetValue(State.Aimbot.TeamCheck) end
        if uiRefs.visToggle then uiRefs.visToggle:SetValue(State.Aimbot.VisibilityCheck) end

        if uiRefs.trigToggle then uiRefs.trigToggle:SetValue(State.Triggerbot.Enabled) end
        if uiRefs.delaySlider then uiRefs.delaySlider:SetValue(State.Triggerbot.Delay) end
        if uiRefs.headToggle then uiRefs.headToggle:SetValue(State.Triggerbot.HeadOnly) end

        if uiRefs.blatantSnapToggle then uiRefs.blatantSnapToggle:SetValue(State.Blatant.SnapNoSmooth) end
        if uiRefs.blatantFovSlider then uiRefs.blatantFovSlider:SetValue(State.Blatant.BlatantFOV) end
        if uiRefs.blatantAutoFireToggle then uiRefs.blatantAutoFireToggle:SetValue(State.Blatant.AutoFire) end
        if uiRefs.silentToggle then uiRefs.silentToggle:SetValue(State.Blatant.SilentAim) end
        if uiRefs.silentHeadToggle then uiRefs.silentHeadToggle:SetValue(State.Blatant.SilentAimHeadOnly) end
        if uiRefs.noRecoilToggle then uiRefs.noRecoilToggle:SetValue(State.Blatant.NoRecoil) end
        if uiRefs.recoilSlider then uiRefs.recoilSlider:SetValue(State.Blatant.RecoilReduction) end
        if uiRefs.noSpreadToggle then uiRefs.noSpreadToggle:SetValue(State.Blatant.NoSpread) end
        if uiRefs.spreadSlider then uiRefs.spreadSlider:SetValue(State.Blatant.SpreadReduction) end

        if uiRefs.bhopToggle then uiRefs.bhopToggle:SetValue(State.Movement.AutoBHop) end
        if uiRefs.bhopDelaySlider then uiRefs.bhopDelaySlider:SetValue(State.Movement.BHopDelay) end

        if uiRefs.espToggle then uiRefs.espToggle:SetValue(State.ESP.Enabled) end
        if uiRefs.skelToggle then uiRefs.skelToggle:SetValue(State.ESP.ShowSkeleton) end
        if uiRefs.boxToggle then uiRefs.boxToggle:SetValue(State.ESP.ShowBoxes) end
        if uiRefs.outlineToggle then uiRefs.outlineToggle:SetValue(State.ESP.ShowOutline) end
        if uiRefs.nameToggle then uiRefs.nameToggle:SetValue(State.ESP.ShowNames) end
        if uiRefs.distToggle then uiRefs.distToggle:SetValue(State.ESP.ShowDistance) end
        if uiRefs.espTeamToggle then uiRefs.espTeamToggle:SetValue(State.ESP.TeamCheck) end

        if uiRefs.spoofDropdown and uiRefs.spoofDropdown.SetValue then uiRefs.spoofDropdown:SetValue(State.Spoof.Mode) end
        if uiRefs.autoEquipToggle then uiRefs.autoEquipToggle:SetValue(State.Skins.AutoEquipOnSpawn) end
        if uiRefs.localSkinToggle then uiRefs.localSkinToggle:SetValue(State.Skins.LocalSkinFallback) end
        if uiRefs.weaponDropdown and uiRefs.weaponDropdown.SetValue then uiRefs.weaponDropdown:SetValue(State.Skins.SelectedWeapon) end
        if uiRefs.skinDropdown then
            local skins = getSkinsForWeapon(State.Skins.SelectedWeapon)
            uiRefs.skinDropdown.Values = skins
            if uiRefs.skinDropdown.SetValues then uiRefs.skinDropdown:SetValues(skins) end
            if uiRefs.skinDropdown.SetValue then uiRefs.skinDropdown:SetValue(State.Skins.SelectedSkin) end
        end
    end)

    refreshSpoofLabels()
    if State.Skins.AutoEquipOnSpawn then
        task.spawn(function() equipAllSavedSkins(true, true) end)
    end
    return true
end

local function saveConfigToDisk(name, onlyIfNew)
    if not hasFileIO() then
        notify("Système de fichiers indisponible sur cet exécuteur.")
        return false
    end
    ensureDirs()
    local target = sanitizeCfgName(name)
    local path = getCfgPath(target)
    if onlyIfNew and isfile(path) then
        notify("Config déjà existante : " .. target)
        return false
    end
    local okWrite = pcall(function()
        writefile(path, HttpService:JSONEncode(serializeCfg()))
    end)
    if not okWrite then
        notify("Erreur d'écriture : " .. target)
        return false
    end
    ConfigState.Selected = target
    ConfigState.Name = target
    refreshConfigDropdown(target)
    notify("Config sauvegardée : " .. target)
    return true
end

local function loadConfigFromDisk(name, silent)
    if not hasFileIO() then
        if not silent then notify("Système de fichiers indisponible.") end
        return false
    end
    local target = sanitizeCfgName(name)
    local path = getCfgPath(target)
    if not isfile(path) then
        if not silent then notify("Config introuvable : " .. target) end
        return false
    end
    local okRead, raw = pcall(readfile, path)
    if not okRead or type(raw) ~= "string" then
        if not silent then notify("Lecture impossible : " .. target) end
        return false
    end
    local okDec, decoded = pcall(HttpService.JSONDecode, HttpService, raw)
    if not okDec or type(decoded) ~= "table" then
        if not silent then notify("JSON invalide : " .. target) end
        return false
    end
    applyCfg(decoded)
    ConfigState.Selected = target
    ConfigState.Name = target
    refreshConfigDropdown(target)
    if not silent then notify("Config chargée : " .. target) end
    return true
end

local function deleteConfigFromDisk(name)
    if not hasFileIO() then return false end
    local target = sanitizeCfgName(name)
    local path = getCfgPath(target)
    if not isfile(path) then
        notify("Config introuvable : " .. target)
        return false
    end
    pcall(function()
        if typeof(delfile) == "function" then delfile(path) else writefile(path, "") end
    end)
    if ConfigState.Selected == target then ConfigState.Selected = "default" end
    refreshConfigDropdown(ConfigState.Selected)
    notify("Config supprimée : " .. target)
    return true
end

local function readAutoload(filePath)
    if not hasFileIO() or not isfile(filePath) then return nil end
    local ok, raw = pcall(readfile, filePath)
    if not ok or type(raw) ~= "string" then return nil end
    local okDec, dec = pcall(HttpService.JSONDecode, HttpService, raw)
    if okDec and type(dec) == "table" and type(dec.name) == "string" and dec.name ~= "" then
        return sanitizeCfgName(dec.name)
    end
end

local function getAutoloadText()
    local p = readAutoload(ConfigState.PlaceAutoload)
    if p then return "Current autoload config: " .. p .. " (place)" end
    local gAutoload = readAutoload(ConfigState.GlobalAutoload)
    if gAutoload then return "Current autoload config: " .. gAutoload .. " (Global)" end
    return "Current autoload config: none"
end

uiRefs.autoloadLabel = ConfigBox:AddLabel(getAutoloadText(), true)

local function syncAutoloadLabel()
    local txt = getAutoloadText()
    pcall(function()
        if uiRefs.autoloadLabel then
            if type(uiRefs.autoloadLabel.SetText) == "function" then
                uiRefs.autoloadLabel:SetText(txt)
            else
                uiRefs.autoloadLabel.Text = txt
            end
        end
    end)
end

local function setAutoload(filePath, tag)
    if not hasFileIO() then return end
    ensureDirs()
    local target = sanitizeCfgName(ConfigState.Selected or ConfigState.Name)
    saveConfigToDisk(target, false)
    writefile(filePath, HttpService:JSONEncode({ name = target }))
    syncAutoloadLabel()
    notify("Autoload (" .. tag .. ") : " .. target)
end

local function clearAutoload(filePath, tag)
    if hasFileIO() and isfile(filePath) then
        pcall(function()
            if typeof(delfile) == "function" then delfile(filePath) else writefile(filePath, "{}") end
        end)
    end
    syncAutoloadLabel()
    notify("Autoload supprimé (" .. tag .. ")")
end

ConfigBox:AddInput("ConfigNameInput", {
    Default = ConfigState.Name,
    Numeric = false,
    Finished = false,
    Text = "Config name",
    Placeholder = "default",
    Callback = function(txt)
        ConfigState.Name = sanitizeCfgName(txt)
        ConfigState.Selected = ConfigState.Name
    end,
})

uiRefs.configDropdown = ConfigBox:AddDropdown("ConfigListDropdown", {
    Values = listConfigs(),
    Default = ConfigState.Selected,
    Multi = false,
    Text = "Config list",
    Callback = function(v)
        if v and tostring(v) ~= "" then
            ConfigState.Selected = sanitizeCfgName(v)
            ConfigState.Name = ConfigState.Selected
        end
    end,
})

ConfigBox:AddButton({ Text = "Create config", Func = function() saveConfigToDisk(ConfigState.Name, true) end })
ConfigBox:AddButton({ Text = "Load config", Func = function() loadConfigFromDisk(ConfigState.Selected or ConfigState.Name, false) end })
ConfigBox:AddButton({ Text = "Overwrite config", Func = function() saveConfigToDisk(ConfigState.Selected or ConfigState.Name, false) end })
ConfigBox:AddButton({ Text = "Delete config", Func = function() deleteConfigFromDisk(ConfigState.Selected or ConfigState.Name) end })
ConfigBox:AddButton({ Text = "Refresh list", Func = function() refreshConfigDropdown(ConfigState.Selected) end })
ConfigBox:AddButton({ Text = "Set as autoload (Global)", Func = function() setAutoload(ConfigState.GlobalAutoload, "Global") end })
ConfigBox:AddButton({ Text = "Set as autoload (place)", Func = function() setAutoload(ConfigState.PlaceAutoload, "place") end })
ConfigBox:AddButton({ Text = "Remove Autoload (Global)", Func = function() clearAutoload(ConfigState.GlobalAutoload, "Global") end })
ConfigBox:AddButton({ Text = "Remove Autoload (place)", Func = function() clearAutoload(ConfigState.PlaceAutoload, "place") end })

local UnloadScript
ConfigBox:AddButton({
    Text = "Unload Script",
    Func = function() if type(UnloadScript) == "function" then pcall(UnloadScript) end end,
})

-- [Onglet 9 : Credits]
local CreditsTab = Window:AddTab("Credits")
local CreditsBox = CreditsTab:AddLeftGroupbox("Credits")
CreditsBox:AddLabel("lpl | Fearless Contract\nCreated by hiimlpl", true)

-- ============================================================================
-- 6. HOOKS, INPUTS & BOUCLES PAR MODULE INDEPENDANT
-- ============================================================================
local isUnloaded = false
local remotesFolder = ReplicatedStorage:FindFirstChild("Remotes")
local fireRemote = remotesFolder and remotesFolder:FindFirstChild("Fire")
local lastBaseAimDir = nil

if fireRemote and type(hookmetamethod) == "function" and type(getnamecallmethod) == "function" and not (g and g.lpl_FireHooked) then
    if g then g.lpl_FireHooked = true end
    local oldNamecall
    oldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
        local method = getnamecallmethod()
        if not isUnloaded and BlatantMod.Enabled and self == fireRemote and (method == "FireServer" or method == "fireServer") then
            local args = { ... }
            local payload = args[1]
            if type(payload) == "table" and typeof(payload.aimDir) == "Vector3" then
                local cam = GetCamera()
                local startPos = (typeof(payload.origin) == "Vector3") and payload.origin or (cam and cam.CFrame.Position or Vector3.zero)

                if State.Blatant.SilentAim then
                    local targetPart = getClosestTargetInFOV(State.Blatant.BlatantFOV, State.Blatant.SilentAimHeadOnly)
                    if targetPart then
                        local delta = targetPart.Position - startPos
                        if delta.Magnitude > 1e-4 then payload.aimDir = delta.Unit end
                    end
                elseif State.Blatant.NoSpread then
                    local rawDir = payload.aimDir.Magnitude > 1e-4 and payload.aimDir.Unit or Vector3.zAxis
                    if not lastBaseAimDir or not UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then
                        lastBaseAimDir = rawDir
                    else
                        local alpha = math.clamp(State.Blatant.SpreadReduction, 0, 1)
                        local stabilized = lastBaseAimDir:Lerp(rawDir, 1 - alpha)
                        if stabilized.Magnitude > 1e-4 then payload.aimDir = stabilized.Unit end
                    end
                end
            end
            return oldNamecall(self, unpack(args))
        end
        return oldNamecall(self, ...)
    end)
end

local underscoreHeld = false
local lastBHopTick = 0
local lastSlotWeapon = nil
local Connections = {}

local function isAimKeyInput(input)
    return input.KeyCode == Enum.KeyCode.Underscore
        or input.KeyCode == Enum.KeyCode.Eight
        or input.KeyCode == State.Aimbot.HoldKey
end

local function IsAimKeyHeld()
    if underscoreHeld then return true end
    return UserInputService:IsKeyDown(Enum.KeyCode.Underscore)
        or UserInputService:IsKeyDown(Enum.KeyCode.Eight)
        or (typeof(State.Aimbot.HoldKey) == "EnumItem" and State.Aimbot.HoldKey.EnumType == Enum.KeyCode and UserInputService:IsKeyDown(State.Aimbot.HoldKey))
end

local function syncSkinOnSlot(slotNum)
    if isUnloaded or not State.Skins.AutoEquipOnSpawn or type(State.Skins.SavedSkins) ~= "table" then return end
    local targetWeapon = (slotNum == 1 and State.Skins.SelectedWeapon) or (slotNum == 2 and "Classic") or (slotNum == 3 and "Knife") or nil
    if targetWeapon and State.Skins.SavedSkins[targetWeapon] and targetWeapon ~= lastSlotWeapon then
        lastSlotWeapon = targetWeapon
        task.delay(0.1, function()
            if not isUnloaded and State.Skins.AutoEquipOnSpawn and State.Skins.SavedSkins[targetWeapon] then
                fireSkinRemote(targetWeapon, State.Skins.SavedSkins[targetWeapon], false)
            end
        end)
    end
end

table.insert(Connections, UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if isUnloaded then return end
    if isAimKeyInput(input) then underscoreHeld = true end
    if not gameProcessed then
        if input.KeyCode == Enum.KeyCode.One then syncSkinOnSlot(1)
        elseif input.KeyCode == Enum.KeyCode.Two then syncSkinOnSlot(2)
        elseif input.KeyCode == Enum.KeyCode.Three then syncSkinOnSlot(3)
        elseif input.KeyCode == Enum.KeyCode.End then UnloadScript() end
    end
end))

table.insert(Connections, UserInputService.InputEnded:Connect(function(input)
    if isAimKeyInput(input) then underscoreHeld = false end
end))

table.insert(Connections, UserInputService.WindowFocusReleased:Connect(function()
    underscoreHeld = false
    lastBaseAimDir = nil
end))

local pGuiObj = LocalPlayer:FindFirstChildOfClass("PlayerGui")
if pGuiObj then
    table.insert(Connections, pGuiObj.DescendantAdded:Connect(queueSpoofLabel))
end

local function hookWeaponReapply()
    local function handleAdded(obj)
        if isUnloaded or not State.Skins.AutoEquipOnSpawn or type(State.Skins.SavedSkins) ~= "table" then return end
        local wName = detectWeaponFromInstance(obj)
        if wName and State.Skins.SavedSkins[wName] then
            task.delay(0.15, function()
                if not isUnloaded and State.Skins.AutoEquipOnSpawn and State.Skins.SavedSkins[wName] then
                    fireSkinRemote(wName, State.Skins.SavedSkins[wName], false)
                end
            end)
        end
    end

    if LocalPlayer.Character then
        table.insert(Connections, LocalPlayer.Character.ChildAdded:Connect(handleAdded))
    end
    table.insert(Connections, LocalPlayer.CharacterAdded:Connect(function(char)
        if isUnloaded then return end
        lastSlotWeapon = nil
        table.insert(Connections, char.ChildAdded:Connect(handleAdded))
        if State.Skins.AutoEquipOnSpawn then
            task.delay(0.6, function() if not isUnloaded and State.Skins.AutoEquipOnSpawn then equipAllSavedSkins(true, true) end end)
            task.delay(1.8, function() if not isUnloaded and State.Skins.AutoEquipOnSpawn then equipAllSavedSkins(true, true) end end)
        end
    end))

    local cam = GetCamera()
    if cam then table.insert(Connections, cam.ChildAdded:Connect(handleAdded)) end
end

local function UpdateAutoBHop(character)
    if not State.Movement.AutoBHop or not character or not UserInputService:IsKeyDown(Enum.KeyCode.Space) then return end
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    if not humanoid or humanoid.Health <= 0 then return end
    local now = os.clock()
    if now - lastBHopTick < math.max(0.02, State.Movement.BHopDelay) then return end

    local state = humanoid:GetState()
    local onGround = humanoid.FloorMaterial ~= Enum.Material.Air or state == Enum.HumanoidStateType.Running or state == Enum.HumanoidStateType.Landed
    if onGround and state ~= Enum.HumanoidStateType.Jumping then
        lastBHopTick = now
        pcall(function()
            humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
            humanoid.Jump = true
            humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
        end)
    end
end

local prevCamLook = nil
local function UpdateBlatantRecoil(cam)
    if not BlatantMod.Enabled or not State.Blatant.NoRecoil or not cam then
        prevCamLook = nil
        return
    end
    local firingHold = UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
    local currentLook = cam.CFrame.LookVector
    if firingHold and prevCamLook and not (AimbotMod.Enabled and IsAimKeyHeld()) then
        local dot = math.clamp(prevCamLook:Dot(currentLook), -1, 1)
        local angle = math.acos(dot)
        if angle > 0.004 and angle < 0.14 then
            local compAlpha = math.clamp(State.Blatant.RecoilReduction * 0.45, 0, 0.65)
            local dampedLook = currentLook:Lerp(prevCamLook, compAlpha)
            if dampedLook.Magnitude > 1e-4 then
                cam.CFrame = CFrame.lookAt(cam.CFrame.Position, cam.CFrame.Position + dampedLook.Unit)
                currentLook = cam.CFrame.LookVector
            end
        end
    end
    prevCamLook = currentLook
end

local lastShotTime, firing = 0, false
local function FireTriggerClick()
    if firing or os.clock() - lastShotTime < State.Triggerbot.Delay then return end
    lastShotTime = os.clock()
    firing = true
    task.spawn(function()
        pcall(function()
            if type(mouse1click) == "function" then
                mouse1click()
            elseif type(mouse1press) == "function" and type(mouse1release) == "function" then
                mouse1press()
                task.wait(0.015)
                mouse1release()
            else
                local loc = GetAimPoint()
                VirtualInputManager:SendMouseButtonEvent(loc.X, loc.Y, 0, true, game, 1)
                task.wait(0.015)
                VirtualInputManager:SendMouseButtonEvent(loc.X, loc.Y, 0, false, game, 1)
            end
        end)
        firing = false
    end)
end

local function GetCrosshairEnemy()
    local cam = GetCamera()
    if not cam then return nil end
    local aimScreen = GetAimPoint()
    local unitRay = cam:ViewportPointToRay(aimScreen.X, aimScreen.Y)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = { LocalPlayer.Character }

    local result = workspace:Raycast(unitRay.Origin, unitRay.Direction * 1000, params)
    if not result or not result.Instance then return nil end

    local hitPart = result.Instance
    local model = hitPart:FindFirstAncestorOfClass("Model")
    if not model then return nil end

    local targetPlayer = Players:GetPlayerFromCharacter(model)
    if not targetPlayer or targetPlayer == LocalPlayer then return nil end
    if State.Aimbot.TeamCheck and IsTeammate(targetPlayer) then return nil end

    local humanoid = model:FindFirstChildOfClass("Humanoid")
    if not humanoid or humanoid.Health <= 0 then return nil end
    if State.Triggerbot.HeadOnly and hitPart.Name ~= "Head" then return nil end
    return targetPlayer
end

local function setModelHighlight(character, enabled, color)
    if not character then return end
    local hl = character:FindFirstChild("lpl_ModelOutline")
    if enabled then
        if not hl then
            hl = Instance.new("Highlight")
            hl.Name = "lpl_ModelOutline"
            hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
            hl.FillTransparency = 0.85
            hl.OutlineTransparency = 0
            hl.Parent = character
        end
        if hl.OutlineColor ~= color then hl.OutlineColor = color end
        if hl.FillColor ~= color then hl.FillColor = color end
        hl.Enabled = true
    elseif hl and hl.Enabled then
        hl.Enabled = false
    end
end

local function clearModelHighlight(character)
    if not character then return end
    local hl = character:FindFirstChild("lpl_ModelOutline")
    if hl then pcall(function() hl:Destroy() end) end
end

local fovCircle = Drawing.new("Circle")
fovCircle.Thickness = 1.5
fovCircle.Filled = false
fovCircle.NumSides = 64
fovCircle.Color = State.Aimbot.FOVColor

local ESP_Objects = {}

local function CreateESP(player)
    if player == LocalPlayer or ESP_Objects[player] then return end
    local bones = {}
    for i = 1, MAX_BONES do
        local line = Drawing.new("Line")
        line.Visible = false
        line.Color = State.ESP.ESPColor
        line.Thickness = 1.5
        bones[i] = line
    end
    local box = Drawing.new("Square")
    box.Visible = false
    box.Filled = false
    box.Thickness = 1.5
    box.Color = State.ESP.ESPColor

    local text = Drawing.new("Text")
    text.Visible = false
    text.Center = true
    text.Outline = true
    text.Color = State.ESP.TextColor
    text.Size = 14
    text.Font = 2

    ESP_Objects[player] = { Bones = bones, Box = box, Text = text }
end

local function HideESP(esp, character)
    for _, line in ipairs(esp.Bones) do line.Visible = false end
    esp.Box.Visible = false
    esp.Text.Visible = false
    clearModelHighlight(character)
end

local function RemoveESP(player)
    if player.Character then clearModelHighlight(player.Character) end
    local esp = ESP_Objects[player]
    if esp then
        for _, line in ipairs(esp.Bones) do
            pcall(function() line.Visible = false; line:Remove() end)
        end
        pcall(function() esp.Box.Visible = false; esp.Box:Remove() end)
        pcall(function() esp.Text.Visible = false; esp.Text:Remove() end)
        ESP_Objects[player] = nil
    end
end

local function destroyFovCircle()
    pcall(function()
        if fovCircle then
            fovCircle.Visible = false
            fovCircle.Radius = 0
            fovCircle.Transparency = 0
            if type(fovCircle.Remove) == "function" then fovCircle:Remove()
            elseif type(fovCircle.Destroy) == "function" then fovCircle:Destroy() end
            fovCircle = nil
        end
    end)
end

for _, p in ipairs(Players:GetPlayers()) do CreateESP(p) end
table.insert(Connections, Players.PlayerAdded:Connect(CreateESP))
table.insert(Connections, Players.PlayerRemoving:Connect(RemoveESP))

-- Boucle indépendante Triggerbot
table.insert(TriggerbotMod.connections, RunService.Heartbeat:Connect(function()
    if isUnloaded or not TriggerbotMod.Enabled or not State.Triggerbot.Enabled then return end
    if GetCrosshairEnemy() then FireTriggerClick() end
end))

-- Boucle indépendante Blatant
table.insert(BlatantMod.connections, RunService.Heartbeat:Connect(function()
    if isUnloaded or not BlatantMod.Enabled then return end
    local cam = GetCamera()
    UpdateBlatantRecoil(cam)
    if State.Blatant.AutoFire and GetCrosshairEnemy() then
        FireTriggerClick()
    end
end))

UnloadScript = function()
    if isUnloaded then return end
    isUnloaded = true

    AimbotMod.Enabled = false
    TriggerbotMod.Enabled = false
    BlatantMod.Enabled = false
    AimbotMod:DisconnectAll()
    TriggerbotMod:DisconnectAll()
    BlatantMod:DisconnectAll()

    if g then
        g.lpl_FearlessCombatRunning = false
        g.UniversalCombatCleanup = nil
        g.lpl_FearlessCombatCleanup = nil
    end

    pcall(function() RunService:UnbindFromRenderStep("UniversalCombatESP_Linoria") end)

    for _, conn in ipairs(Connections) do pcall(function() conn:Disconnect() end) end
    table.clear(Connections)

    for player in pairs(ESP_Objects) do RemoveESP(player) end
    table.clear(ESP_Objects)

    destroyFovCircle()

    pcall(function()
        if linoriaGui and linoriaGui.Parent then linoriaGui:Destroy() end
        if Library then
            if type(Library.Unload) == "function" then Library:Unload() end
            if Library.Container and Library.Container.Parent then Library.Container:Destroy() end
        end
    end)

    pcall(destroyOldInstances)
end

if g then
    g.UniversalCombatCleanup = UnloadScript
    g.lpl_FearlessCombatCleanup = UnloadScript
end

hookWeaponReapply()

local autoLoadCfg = readAutoload(ConfigState.PlaceAutoload) or readAutoload(ConfigState.GlobalAutoload)
if autoLoadCfg then
    task.delay(0.3, function()
        if not isUnloaded then loadConfigFromDisk(autoLoadCfg, true) end
    end)
elseif State.Skins.AutoEquipOnSpawn then
    task.delay(0.8, function()
        if not isUnloaded and State.Skins.AutoEquipOnSpawn then equipAllSavedSkins(true, true) end
    end)
end

-- Boucle indépendante Aimbot + ESP + Movement
RunService:BindToRenderStep("UniversalCombatESP_Linoria", Enum.RenderPriority.Camera.Value + 1, function()
    if isUnloaded or not fovCircle then return end
    local cam = GetCamera()
    if not cam then return end

    local localChar = LocalPlayer.Character
    local localRoot = localChar and localChar:FindFirstChild("HumanoidRootPart")

    UpdateAutoBHop(localChar)

    local aimCenter = GetAimPoint()
    local activeFov = (BlatantMod.Enabled and State.Blatant.SnapNoSmooth) and State.Blatant.BlatantFOV or State.Aimbot.FOVRadius
    fovCircle.Position = aimCenter
    fovCircle.Radius = activeFov
    fovCircle.Color = State.Aimbot.FOVColor
    fovCircle.Visible = State.Aimbot.ShowFOV and (not State.Aimbot.HideFOV) and (AimbotMod.Enabled or BlatantMod.Enabled)

    local closestHead = nil
    local shortestDist = activeFov

    for _, player in ipairs(Players:GetPlayers()) do
        if player == LocalPlayer then continue end

        local esp = ESP_Objects[player]
        local character = player.Character
        local rootPart = character and character:FindFirstChild("HumanoidRootPart")
        local head = character and character:FindFirstChild("Head")
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        local alive = rootPart and head and humanoid and humanoid.Health > 0
        local teammate = IsTeammate(player)

        if esp then
            local showForPlayer = State.ESP.Enabled and alive and not (State.ESP.TeamCheck and teammate)
            if showForPlayer then
                setModelHighlight(character, State.ESP.ShowOutline, State.ESP.ESPColor)
                local boneList = character:FindFirstChild("UpperTorso") and R15_BONES or R6_BONES
                local anyVisible = false

                for i = 1, MAX_BONES do
                    local line = esp.Bones[i]
                    local pair = boneList[i]
                    if State.ESP.ShowSkeleton and pair then
                        local partA = character:FindFirstChild(pair[1])
                        local partB = character:FindFirstChild(pair[2])
                        if partA and partB then
                            local posA, onScreenA = cam:WorldToViewportPoint(partA.Position)
                            local posB, onScreenB = cam:WorldToViewportPoint(partB.Position)
                            if onScreenA and onScreenB then
                                line.From = Vector2.new(posA.X, posA.Y)
                                line.To = Vector2.new(posB.X, posB.Y)
                                line.Color = State.ESP.ESPColor
                                line.Visible = true
                                anyVisible = true
                            else
                                line.Visible = false
                            end
                        else
                            line.Visible = false
                        end
                    else
                        line.Visible = false
                    end
                end

                if State.ESP.ShowBoxes then
                    local topPt, topOk = cam:WorldToViewportPoint(head.Position + Vector3.new(0, 0.8, 0))
                    local botPt, botOk = cam:WorldToViewportPoint(rootPart.Position - Vector3.new(0, 3.0, 0))
                    if topOk and botOk then
                        local height = math.max(12, math.abs(botPt.Y - topPt.Y))
                        local width = math.max(8, height * 0.55)
                        local cx = (topPt.X + botPt.X) * 0.5
                        esp.Box.Position = Vector2.new(cx - width * 0.5, math.min(topPt.Y, botPt.Y))
                        esp.Box.Size = Vector2.new(width, height)
                        esp.Box.Color = State.ESP.ESPColor
                        esp.Box.Visible = true
                        anyVisible = true
                    else
                        esp.Box.Visible = false
                    end
                else
                    esp.Box.Visible = false
                end

                local headTop, headOnScreen = cam:WorldToViewportPoint(head.Position + Vector3.new(0, 0.7, 0))
                if (State.ESP.ShowNames or State.ESP.ShowDistance) and (headOnScreen or anyVisible) then
                    local label = ""
                    if State.ESP.ShowNames then
                        local dName = (State.Spoof.Mode == "Everyone" and spoofAliases[player.UserId]) or player.DisplayName
                        local rName = (State.Spoof.Mode == "Everyone" and spoofAliases[player.UserId]) or player.Name
                        label = dName .. " (@" .. rName .. ")"
                    end
                    if State.ESP.ShowDistance and localRoot then
                        local dist = math.floor((localRoot.Position - rootPart.Position).Magnitude)
                        label = label .. (label ~= "" and "\n" or "") .. "[" .. dist .. " studs]"
                    end
                    esp.Text.Text = label
                    esp.Text.Color = State.ESP.TextColor
                    esp.Text.Position = Vector2.new(headTop.X, headTop.Y - 26)
                    esp.Text.Visible = true
                else
                    esp.Text.Visible = false
                end
            else
                HideESP(esp, character)
            end
        end

        if AimbotMod.Enabled and State.Aimbot.Enabled and alive and not (State.Aimbot.TeamCheck and teammate) then
            local headScreen, onScreen = cam:WorldToViewportPoint(head.Position)
            if onScreen then
                local screenDist = (Vector2.new(headScreen.X, headScreen.Y) - aimCenter).Magnitude
                if screenDist < shortestDist then
                    local visible = true
                    if State.Aimbot.VisibilityCheck then
                        local params = RaycastParams.new()
                        params.FilterType = Enum.RaycastFilterType.Exclude
                        params.FilterDescendantsInstances = { localChar, character }
                        if workspace:Raycast(cam.CFrame.Position, head.Position - cam.CFrame.Position, params) then
                            visible = false
                        end
                    end
                    if visible then
                        shortestDist = screenDist
                        closestHead = head
                    end
                end
            end
        end
    end

    if AimbotMod.Enabled and State.Aimbot.Enabled and closestHead and IsAimKeyHeld() then
        local targetCFrame = CFrame.lookAt(cam.CFrame.Position, closestHead.Position)
        local alpha = (BlatantMod.Enabled and State.Blatant.SnapNoSmooth) and 1 or State.Aimbot.Smoothness
        cam.CFrame = cam.CFrame:Lerp(targetCFrame, alpha)
    end
end)