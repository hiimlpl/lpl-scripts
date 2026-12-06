-- ============================================================================
-- COMBAT ESP : lpl | Fearless Contract (Local Workspace Config + Clean FOV)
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

-- Accès direct à l'environnement E/S (Potassium / globals / _G / getgenv)
local GLOBAL_IO = {
	writefile = writefile,
	readfile = readfile,
	isfile = isfile,
	makefolder = makefolder,
	isfolder = isfolder,
	listfiles = listfiles,
	delfile = delfile,
}

local function getIOFunc(name)
	if type(GLOBAL_IO[name]) == "function" then
		return GLOBAL_IO[name]
	end
	if type(_G) == "table" and type(_G[name]) == "function" then
		return _G[name]
	end
	if g and type(g[name]) == "function" then
		return g[name]
	end
	return nil
end

-- Module Workspace local (aucune dépendance GitHub obligatoire)
local LocalWorkspace = {}
LocalWorkspace.__index = LocalWorkspace

local function sanitizeCfgName(n)
	local clean = tostring(n or "")
		:gsub("^%s+", "")
		:gsub("%s+$", "")
		:gsub("[^%w_%-]", "_")
	return clean ~= "" and clean or "default"
end

local function serializeValue(val)
	local t = typeof(val)
	if t == "Color3" then
		return { __type = "Color3", r = val.R, g = val.G, b = val.B }
	elseif t == "EnumItem" then
		return { __type = "EnumItem", enum = tostring(val.EnumType), name = val.Name }
	elseif type(val) == "table" then
		local copy = {}
		for k, v in pairs(val) do
			copy[k] = serializeValue(v)
		end
		return copy
	end
	return val
end

local function deserializeValue(val)
	if type(val) == "table" then
		if val.__type == "Color3" then
			return Color3.new(tonumber(val.r) or 1, tonumber(val.g) or 1, tonumber(val.b) or 1)
		elseif val.__type == "EnumItem" then
			local enumObj = Enum[val.enum]
			if enumObj and enumObj[val.name] then
				return enumObj[val.name]
			end
		end
		local copy = {}
		for k, v in pairs(val) do
			copy[k] = deserializeValue(v)
		end
		return copy
	end
	return val
end

function LocalWorkspace.new(rootFolder)
	local self = setmetatable({}, LocalWorkspace)
	self.Root = rootFolder or "lpl_combat_configs"
	self.ConfigsDir = self.Root .. "/combat_configs"
	self.AutoloadFile = self.Root .. "/combat_autoload.json"
	self.Providers = {}
	self:EnsureDirs()
	return self
end

function LocalWorkspace:EnsureDirs()
	local mk = getIOFunc("makefolder")
	local isf = getIOFunc("isfolder")
	if type(mk) == "function" and type(isf) == "function" then
		pcall(function()
			if not isf(self.Root) then mk(self.Root) end
		end)
		pcall(function()
			if not isf(self.ConfigsDir) then mk(self.ConfigsDir) end
		end)
	end
end

function LocalWorkspace:GetConfigPath(name)
	return self.ConfigsDir .. "/" .. sanitizeCfgName(name) .. ".json"
end

function LocalWorkspace:Exists(name)
	local isf = getIOFunc("isfile")
	if type(isf) ~= "function" then return false end
	local ok, res = pcall(isf, self:GetConfigPath(name))
	return ok and res == true
end

function LocalWorkspace:Register(key, getter, setter)
	self.Providers[key] = { Get = getter, Set = setter }
end

function LocalWorkspace:List()
	self:EnsureDirs()
	local names, seen = {}, {}
	local lf = getIOFunc("listfiles")
	if type(lf) == "function" then
		local ok, files = pcall(lf, self.ConfigsDir)
		if ok and type(files) == "table" then
			for _, filePath in ipairs(files) do
				local base = tostring(filePath):match("([^/\\]+)%.json$")
				if base and base ~= "" and not seen[base] then
					seen[base] = true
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

function LocalWorkspace:Overwrite(name)
	local wf = getIOFunc("writefile")
	if type(wf) ~= "function" then
		return false, "writefile indisponible"
	end
	self:EnsureDirs()
	local target = sanitizeCfgName(name)
	local payload = {}
	for key, item in pairs(self.Providers) do
		local ok, val = pcall(item.Get)
		if ok then
			payload[key] = serializeValue(val)
		end
	end
	local okEnc, encoded = pcall(HttpService.JSONEncode, HttpService, payload)
	if not okEnc or type(encoded) ~= "string" then
		return false, "Erreur JSONEncode"
	end
	local okW, errW = pcall(wf, self:GetConfigPath(target), encoded)
	if not okW then
		return false, tostring(errW)
	end
	return true, target
end

function LocalWorkspace:Create(name)
	local target = sanitizeCfgName(name)
	if self:Exists(target) then
		return false, "Config déjà existante : " .. target
	end
	return self:Overwrite(target)
end

function LocalWorkspace:Load(name)
	local isf = getIOFunc("isfile")
	local rf = getIOFunc("readfile")
	if type(isf) ~= "function" or type(rf) ~= "function" then
		return false
	end
	self:EnsureDirs()
	local target = sanitizeCfgName(name)
	local path = self:GetConfigPath(target)
	if not self:Exists(target) then
		return false
	end
	local okR, raw = pcall(rf, path)
	if not okR or type(raw) ~= "string" or raw == "" then
		return false
	end
	local okD, decoded = pcall(HttpService.JSONDecode, HttpService, raw)
	if not okD or type(decoded) ~= "table" then
		return false
	end
	for key, rawVal in pairs(decoded) do
		local item = self.Providers[key]
		if item and type(item.Set) == "function" then
			pcall(item.Set, deserializeValue(rawVal))
		end
	end
	return true
end

function LocalWorkspace:GetAutoload()
	local isf = getIOFunc("isfile")
	local rf = getIOFunc("readfile")
	if type(isf) ~= "function" or type(rf) ~= "function" then
		return nil
	end
	local okEx, exists = pcall(isf, self.AutoloadFile)
	if not okEx or not exists then
		return nil
	end
	local okR, raw = pcall(rf, self.AutoloadFile)
	if not okR or type(raw) ~= "string" or raw == "" then
		return nil
	end
	local okD, decoded = pcall(HttpService.JSONDecode, HttpService, raw)
	if okD and type(decoded) == "table" and type(decoded.name) == "string" and decoded.name ~= "" then
		return sanitizeCfgName(decoded.name)
	end
	return nil
end

function LocalWorkspace:SetAutoload(name)
	local wf = getIOFunc("writefile")
	if type(wf) ~= "function" then
		return false
	end
	self:EnsureDirs()
	local target = sanitizeCfgName(name)
	local okSave = self:Overwrite(target)
	if not okSave then
		return false
	end
	local okW = pcall(wf, self.AutoloadFile, HttpService:JSONEncode({ name = target }))
	return okW
end

local Workspace = LocalWorkspace.new("lpl_combat_configs")
if g then g.lpl_CombatWorkspace = Workspace end

-- Chargement Fluent UI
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

local SelectedConfigName = Workspace:GetAutoload() or (g and g.lpl_ActiveAutoloadConfig) or "default"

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
		pcall(function() AutoWallPart:Destroy() end)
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

-- UI Aimbot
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

-- UI Blatant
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

-- UI ESP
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

-- UI Skins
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

-- Synchronisation State <-> UI
local function syncUIWithState()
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

-- Enregistrement des sections dans LocalWorkspace
Workspace:Register("Aimbot", function()
	return State.Aimbot
end, function(v)
	if type(v) == "table" then
		if type(v.Enabled) == "boolean" then State.Aimbot.Enabled = v.Enabled end
		if type(v.ShowFOV) == "boolean" then State.Aimbot.ShowFOV = v.ShowFOV end
		if tonumber(v.FOVRadius) then State.Aimbot.FOVRadius = tonumber(v.FOVRadius) end
		if tonumber(v.Smoothness) then State.Aimbot.Smoothness = tonumber(v.Smoothness) end
		if type(v.TeamCheck) == "boolean" then State.Aimbot.TeamCheck = v.TeamCheck end
		if typeof(v.HoldKey) == "EnumItem" then State.Aimbot.HoldKey = v.HoldKey end
		if typeof(v.FOVColor) == "Color3" then State.Aimbot.FOVColor = v.FOVColor end
	end
end)

Workspace:Register("Blatant", function()
	return State.Blatant
end, function(v)
	if type(v) == "table" then
		if type(v.BlatantFullMode) == "boolean" then State.Blatant.BlatantFullMode = v.BlatantFullMode end
		if type(v.AutoWall) == "boolean" then State.Blatant.AutoWall = v.AutoWall end
		if tonumber(v.BlatantFOV) then State.Blatant.BlatantFOV = tonumber(v.BlatantFOV) end
		if type(v.SilentAimHeadOnly) == "boolean" then State.Blatant.SilentAimHeadOnly = v.SilentAimHeadOnly end
	end
end)

Workspace:Register("ESP", function()
	return State.ESP
end, function(v)
	if type(v) == "table" then
		if type(v.Enabled) == "boolean" then State.ESP.Enabled = v.Enabled end
		if type(v.ShowBoxes) == "boolean" then State.ESP.ShowBoxes = v.ShowBoxes end
		if type(v.ShowNames) == "boolean" then State.ESP.ShowNames = v.ShowNames end
		if type(v.ShowDistance) == "boolean" then State.ESP.ShowDistance = v.ShowDistance end
		if type(v.TeamCheck) == "boolean" then State.ESP.TeamCheck = v.TeamCheck end
		if typeof(v.ESPColor) == "Color3" then State.ESP.ESPColor = v.ESPColor end
	end
end)

Workspace:Register("Skins", function()
	return State.Skins
end, function(v)
	if type(v) == "table" then
		if type(v.Enabled) == "boolean" then State.Skins.Enabled = v.Enabled end
		if type(v.SelectedSkin) == "string" then State.Skins.SelectedSkin = v.SelectedSkin end
	end
end)

-- UI Config (Local Workspace)
local AutoloadParagraph = Tabs.Config:AddParagraph({
	Title = "Local Workspace & Autoload",
	Content = "Folder: " .. Workspace.ConfigsDir .. "\nAutoload: none",
})

local function refreshAutoloadStatus()
	local autoCfg = Workspace:GetAutoload()
	local txt = string.format("Folder: %s\nAutoload: %s", Workspace.ConfigsDir, autoCfg or "none")
	pcall(function()
		AutoloadParagraph:SetDesc(txt)
	end)
end

local ConfigDropdown

local function refreshDropdown(sel)
	local vals = Workspace:List()
	local target = sel and sanitizeCfgName(sel) or SelectedConfigName
	pcall(function()
		if ConfigDropdown then
			ConfigDropdown:SetValues(vals)
			if target and target ~= "" then
				ConfigDropdown:SetValue(target)
			end
		end
	end)
	refreshAutoloadStatus()
end

Tabs.Config:AddInput("ConfigNameInput", {
	Title = "Config name",
	Default = SelectedConfigName,
	Placeholder = "default",
	Callback = function(txt)
		SelectedConfigName = sanitizeCfgName(txt)
	end,
})

ConfigDropdown = Tabs.Config:AddDropdown("ConfigListDropdown", {
	Title = "Config list",
	Values = Workspace:List(),
	Multi = false,
	Default = SelectedConfigName,
	Callback = function(v)
		if v and tostring(v) ~= "" then
			local clean = sanitizeCfgName(v)
			SelectedConfigName = clean
			if Workspace:Load(clean) then
				syncUIWithState()
				notify("Loaded : " .. clean)
			end
		end
	end,
})

Tabs.Config:AddButton({
	Title = "Create Config",
	Func = function()
		local target = sanitizeCfgName(SelectedConfigName)
		SelectedConfigName = target
		local ok, msg = Workspace:Create(target)
		refreshDropdown(target)
		notify(ok and ("Created : " .. target) or msg)
	end,
})

Tabs.Config:AddButton({
	Title = "Overwrite",
	Func = function()
		local target = sanitizeCfgName(SelectedConfigName)
		SelectedConfigName = target
		local ok, msg = Workspace:Overwrite(target)
		refreshDropdown(target)
		notify(ok and ("Overwritten : " .. target) or msg)
	end,
})

Tabs.Config:AddButton({
	Title = "Refresh",
	Func = function()
		refreshDropdown(SelectedConfigName)
		notify("Configs refreshed")
	end,
})

Tabs.Config:AddButton({
	Title = "Auto Load",
	Func = function()
		local target = sanitizeCfgName(SelectedConfigName)
		SelectedConfigName = target
		local ok = Workspace:SetAutoload(target)
		refreshDropdown(target)
		notify(ok and ("Autoload set : " .. target) or "Erreur Autoload")
	end,
})

-- Combat / ESP / FOV
local isUnloaded = false
local Connections = {}
if g then g.lpl_ActiveConnections = Connections end

local function destroyDrawingObj(obj)
	if not obj then return end
	pcall(function()
		obj.Visible = false
		if type(obj.Remove) == "function" then
			obj:Remove()
		elseif type(obj.Destroy) == "function" then
			obj:Destroy()
		end
	end)
end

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

if g and g.lpl_ActiveFOVCircle then
	destroyDrawingObj(g.lpl_ActiveFOVCircle)
	g.lpl_ActiveFOVCircle = nil
end

local fovCircle = Drawing.new("Circle")
fovCircle.Thickness = 1.5
fovCircle.Filled = false
fovCircle.NumSides = 64
fovCircle.Visible = false
if g then g.lpl_ActiveFOVCircle = fovCircle end

local ESP_Objects = {}
if g then g.lpl_ActiveESPObjects = ESP_Objects end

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
		destroyDrawingObj(e.Box)
		destroyDrawingObj(e.Text)
		ESP_Objects[plr] = nil
	end
end

for _, p in ipairs(Players:GetPlayers()) do createESP(p) end
table.insert(Connections, Players.PlayerAdded:Connect(createESP))
table.insert(Connections, Players.PlayerRemoving:Connect(removeESP))

local function UnloadScript()
	if isUnloaded then return end
	isUnloaded = true
	State.Aimbot.Enabled = false
	State.Aimbot.ShowFOV = false
	State.Blatant.BlatantFullMode = false
	State.Blatant.AutoWall = false
	destroyAutoWallPart()

	pcall(function() RunService:UnbindFromRenderStep("lpl_FluentCombatESP") end)
	for _, c in ipairs(Connections) do pcall(function() c:Disconnect() end) end
	table.clear(Connections)

	for plr in pairs(ESP_Objects) do removeESP(plr) end
	table.clear(ESP_Objects)

	destroyDrawingObj(fovCircle)
	fovCircle = nil

	if g then
		if g.lpl_ActiveFOVCircle then
			destroyDrawingObj(g.lpl_ActiveFOVCircle)
		end
		g.lpl_ActiveFOVCircle = nil
		g.lpl_ActiveESPObjects = nil
		g.lpl_ActiveConnections = nil
		g.lpl_CombatWorkspace = nil
	end

	pcall(function() Fluent:Destroy() end)
end

if g then
	g.UniversalCombatCleanup = UnloadScript
	g.lpl_FearlessCombatCleanup = UnloadScript
end

-- Détection fermeture fenêtre Fluent
task.spawn(function()
	local gui = Window and (Window.Instance or Window.Root or Window.ScreenGui)
	if typeof(gui) == "Instance" then
		local screenGui = gui:IsA("ScreenGui") and gui or gui:FindFirstAncestorOfClass("ScreenGui")
		if screenGui then
			table.insert(Connections, screenGui.Destroying:Connect(UnloadScript))
			table.insert(Connections, screenGui:GetPropertyChangedSignal("Parent"):Connect(function()
				if not screenGui.Parent then
					UnloadScript()
				end
			end))
		end
	end
end)

Tabs.Config:AddButton({
	Title = "Unload",
	Func = UnloadScript,
})

RunService:BindToRenderStep("lpl_FluentCombatESP", Enum.RenderPriority.Camera.Value + 1, function()
	if isUnloaded or not fovCircle then
		destroyDrawingObj(fovCircle)
		return
	end

	local cam = GetCamera()
	if not cam then
		fovCircle.Visible = false
		return
	end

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
	local autoName = Workspace:GetAutoload()
	if autoName then
		Workspace:Load(autoName)
		SelectedConfigName = autoName
		syncUIWithState()
	end
	refreshDropdown(SelectedConfigName)
end)
