-- ============================================================================
-- COMBAT ESP : lpl | Fearless Contract (Silent Aim Tab + Blatant + Config)
-- ============================================================================
local g = (type(getgenv) == "function") and getgenv() or nil
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")

local LocalPlayer = Players.LocalPlayer
local function GetCamera() return workspace.CurrentCamera end

if g then
	g.lpl_IsUnloaded = true
	pcall(function()
		RunService:UnbindFromRenderStep("lpl_FluentCombatESP")
	end)
	if type(g.lpl_ActiveConnections) == "table" then
		for _, c in ipairs(g.lpl_ActiveConnections) do
			pcall(function() c:Disconnect() end)
		end
		table.clear(g.lpl_ActiveConnections)
	end
	if type(g.lpl_ActiveESPObjects) == "table" then
		for plr, e in pairs(g.lpl_ActiveESPObjects) do
			if e then
				pcall(function()
					if e.Box then e.Box.Visible = false; if e.Box.Remove then e.Box:Remove() end end
					if e.Text then e.Text.Visible = false; if e.Text.Remove then e.Text:Remove() end end
				end)
			end
			g.lpl_ActiveESPObjects[plr] = nil
		end
	end
	if g.lpl_ActiveFOVCircle then
		pcall(function()
			g.lpl_ActiveFOVCircle.Visible = false
			if g.lpl_ActiveFOVCircle.Remove then g.lpl_ActiveFOVCircle:Remove() end
		end)
		g.lpl_ActiveFOVCircle = nil
	end
end

local InstanceId = tostring(os.clock()) .. "_" .. tostring(math.random(100000, 999999))
local isUnloaded = false
if g then g.lpl_IsUnloaded = false end
local Connections = {}

local ConfigDirs = {
	Root = "lpl_combat_configs",
	Configs = "lpl_combat_configs/combat_configs",
	Autoload = "lpl_combat_configs/combat_autoload.json",
}

local function ensureDirs()
	if type(makefolder) == "function" and type(isfolder) == "function" then
		pcall(function()
			if not isfolder(ConfigDirs.Root) then makefolder(ConfigDirs.Root) end
		end)
		pcall(function()
			if not isfolder(ConfigDirs.Configs) then makefolder(ConfigDirs.Configs) end
		end)
	end
end

local function sanitizeCfgName(n)
	local clean = tostring(n or "")
		:gsub("^%s+", "")
		:gsub("%s+$", "")
		:gsub("[^%w_%-]", "_")
	return clean ~= "" and clean or "default"
end

local function getCfgPath(name)
	return ConfigDirs.Configs .. "/" .. sanitizeCfgName(name) .. ".json"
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
	Size = UDim2.fromOffset(580, 440),
	Acrylic = false,
	Theme = "Dark",
	MinimizeKey = Enum.KeyCode.RightShift,
})

local Tabs = {
	Aimbot = Window:AddTab({ Title = "Aimbot", Icon = "" }),
	SilentAim = Window:AddTab({ Title = "Silent Aim", Icon = "" }),
	Blatant = Window:AddTab({ Title = "Blatant", Icon = "" }),
	ESP = Window:AddTab({ Title = "ESP", Icon = "" }),
	Skins = Window:AddTab({ Title = "Skins", Icon = "" }),
	Config = Window:AddTab({ Title = "Config", Icon = "" }),
}

local Options = Fluent.Options

local State = {
	Aimbot = {
		Enabled = false,
		ShowFOV = true,
		FOVRadius = 110,
		Smoothness = 0.25,
		TeamCheck = true,
		HoldKey = Enum.KeyCode.Underscore,
		FOVColor = Color3.fromRGB(255, 255, 255),
	},
	SilentAim = {
		Enabled = false,
		FOVRadius = 130,
		HitChance = 100,
		TargetPart = "Head",
		TeamCheck = true,
	},
	Blatant = {
		BlatantFullMode = false,
		WallCheck = true,
		BlatantFOV = 118,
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

local function notify(msg)
	pcall(function()
		Fluent:Notify({
			Title = "lpl | Fearless Contract",
			Content = tostring(msg),
			Duration = 2.5,
		})
	end)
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

-- UI Silent Aim
Tabs.SilentAim:AddToggle("SilentAimEnabled", {
	Title = "Enable Silent Aim",
	Default = State.SilentAim.Enabled,
	Callback = function(v) State.SilentAim.Enabled = v end,
})
Tabs.SilentAim:AddSlider("SilentAimFOV", {
	Title = "Silent FOV Radius",
	Default = State.SilentAim.FOVRadius,
	Min = 20, Max = 600, Rounding = 0,
	Callback = function(v) State.SilentAim.FOVRadius = v end,
})
Tabs.SilentAim:AddSlider("SilentAimHitChance", {
	Title = "Hit Chance (%)",
	Default = State.SilentAim.HitChance,
	Min = 1, Max = 100, Rounding = 0,
	Callback = function(v) State.SilentAim.HitChance = v end,
})
Tabs.SilentAim:AddDropdown("SilentAimTargetPart", {
	Title = "Target Part",
	Values = { "Head", "HumanoidRootPart" },
	Multi = false,
	Default = State.SilentAim.TargetPart,
	Callback = function(v)
		if v then State.SilentAim.TargetPart = tostring(v) end
	end,
})
Tabs.SilentAim:AddToggle("SilentAimTeamCheck", {
	Title = "Team Check",
	Default = State.SilentAim.TeamCheck,
	Callback = function(v) State.SilentAim.TeamCheck = v end,
})

-- UI Blatant (Wall Check sous Blatant)
Tabs.Blatant:AddToggle("BlatantFullMode", {
	Title = "Blatant Mode (Head Lock)",
	Default = State.Blatant.BlatantFullMode,
	Callback = function(v) State.Blatant.BlatantFullMode = v end,
})
Tabs.Blatant:AddToggle("BlatantWallCheck", {
	Title = "Wall Check",
	Default = State.Blatant.WallCheck,
	Callback = function(v) State.Blatant.WallCheck = v end,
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

local function syncUIWithState()
	pcall(function()
		if Options.AimbotEnabled then Options.AimbotEnabled:SetValue(State.Aimbot.Enabled) end
		if Options.AimbotShowFOV then Options.AimbotShowFOV:SetValue(State.Aimbot.ShowFOV) end
		if Options.AimbotFOV then Options.AimbotFOV:SetValue(State.Aimbot.FOVRadius) end
		if Options.AimbotSmooth then Options.AimbotSmooth:SetValue(State.Aimbot.Smoothness) end
		if Options.AimbotTeamCheck then Options.AimbotTeamCheck:SetValue(State.Aimbot.TeamCheck) end

		if Options.SilentAimEnabled then Options.SilentAimEnabled:SetValue(State.SilentAim.Enabled) end
		if Options.SilentAimFOV then Options.SilentAimFOV:SetValue(State.SilentAim.FOVRadius) end
		if Options.SilentAimHitChance then Options.SilentAimHitChance:SetValue(State.SilentAim.HitChance) end
		if Options.SilentAimTargetPart then Options.SilentAimTargetPart:SetValue(State.SilentAim.TargetPart) end
		if Options.SilentAimTeamCheck then Options.SilentAimTeamCheck:SetValue(State.SilentAim.TeamCheck) end

		if Options.BlatantFullMode then Options.BlatantFullMode:SetValue(State.Blatant.BlatantFullMode) end
		if Options.BlatantWallCheck then Options.BlatantWallCheck:SetValue(State.Blatant.WallCheck) end
		if Options.BlatantFOV then Options.BlatantFOV:SetValue(State.Blatant.BlatantFOV) end

		if Options.ESPEnabled then Options.ESPEnabled:SetValue(State.ESP.Enabled) end
		if Options.ESPBoxes then Options.ESPBoxes:SetValue(State.ESP.ShowBoxes) end
		if Options.ESPNames then Options.ESPNames:SetValue(State.ESP.ShowNames) end
		if Options.ESPDistance then Options.ESPDistance:SetValue(State.ESP.ShowDistance) end
		if Options.ESPTeamCheck then Options.ESPTeamCheck:SetValue(State.ESP.TeamCheck) end

		if Options.SkinsEnabled then Options.SkinsEnabled:SetValue(State.Skins.Enabled) end
		if Options.SkinSelector then Options.SkinSelector:SetValue(State.Skins.SelectedSkin) end
	end)
end

-- Gestion des fichiers de config en local
local function listConfigs()
	ensureDirs()
	local names, seen = {}, {}
	if type(listfiles) == "function" then
		local ok, files = pcall(listfiles, ConfigDirs.Configs)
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

local function saveConfig(name, onlyIfMissing)
	if type(writefile) ~= "function" then
		return false, "writefile indisponible"
	end
	ensureDirs()
	local target = sanitizeCfgName(name)
	local path = getCfgPath(target)
	if onlyIfMissing and type(isfile) == "function" then
		local okEx, exists = pcall(isfile, path)
		if okEx and exists then
			return false, "Config déjà existante : " .. target
		end
	end
	local payload = serializeValue(State)
	local okEnc, encoded = pcall(HttpService.JSONEncode, HttpService, payload)
	if not okEnc or type(encoded) ~= "string" then
		return false, "Erreur encodage JSON"
	end
	local okW, errW = pcall(writefile, path, encoded)
	if not okW then
		return false, tostring(errW)
	end
	return true, target
end

local function loadConfig(name)
	if type(isfile) ~= "function" or type(readfile) ~= "function" then
		return false
	end
	local target = sanitizeCfgName(name)
	local path = getCfgPath(target)
	local okEx, exists = pcall(isfile, path)
	if not okEx or not exists then
		return false
	end
	local okR, raw = pcall(readfile, path)
	if not okR or type(raw) ~= "string" or raw == "" then
		return false
	end
	local okD, decoded = pcall(HttpService.JSONDecode, HttpService, raw)
	if not okD or type(decoded) ~= "table" then
		return false
	end
	local restored = deserializeValue(decoded)
	for secKey, secVal in pairs(restored) do
		if type(State[secKey]) == "table" and type(secVal) == "table" then
			for k, v in pairs(secVal) do
				if State[secKey][k] ~= nil then
					State[secKey][k] = v
				end
			end
		end
	end
	return true
end

local function getAutoloadName()
	if type(isfile) ~= "function" or type(readfile) ~= "function" then
		return nil
	end
	local okEx, exists = pcall(isfile, ConfigDirs.Autoload)
	if not okEx or not exists then
		return nil
	end
	local okR, raw = pcall(readfile, ConfigDirs.Autoload)
	if not okR or type(raw) ~= "string" or raw == "" then
		return nil
	end
	local okD, decoded = pcall(HttpService.JSONDecode, HttpService, raw)
	if okD and type(decoded) == "table" and type(decoded.name) == "string" and decoded.name ~= "" then
		return sanitizeCfgName(decoded.name)
	end
	return nil
end

local function setAutoloadName(name)
	if type(writefile) ~= "function" then
		return false
	end
	local target = sanitizeCfgName(name)
	local okSave = saveConfig(target, false)
	if not okSave then
		return false
	end
	return pcall(writefile, ConfigDirs.Autoload, HttpService:JSONEncode({ name = target }))
end

local SelectedConfigName = getAutoloadName() or (g and g.lpl_ActiveAutoloadConfig) or "default"

local AutoloadParagraph = Tabs.Config:AddParagraph({
	Title = "Workspace & Autoload",
	Content = "Folder: " .. ConfigDirs.Configs .. "\nAutoload: none",
})

local function refreshAutoloadStatus()
	local autoCfg = getAutoloadName()
	local txt = string.format("Folder: %s\nAutoload: %s", ConfigDirs.Configs, autoCfg or "none")
	pcall(function()
		AutoloadParagraph:SetDesc(txt)
	end)
end

local ConfigDropdown

local function refreshDropdown(sel)
	local vals = listConfigs()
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
	Values = listConfigs(),
	Multi = false,
	Default = SelectedConfigName,
	Callback = function(v)
		if v and tostring(v) ~= "" then
			local clean = sanitizeCfgName(v)
			SelectedConfigName = clean
			if loadConfig(clean) then
				syncUIWithState()
				notify("Loaded : " .. clean)
			end
		end
	end,
})

Tabs.Config:AddButton({
	Title = "Create Config",
	Callback = function()
		local target = sanitizeCfgName(SelectedConfigName)
		SelectedConfigName = target
		local ok, msg = saveConfig(target, true)
		refreshDropdown(target)
		notify(ok and ("Created : " .. target) or msg)
	end,
	Func = function()
		local target = sanitizeCfgName(SelectedConfigName)
		SelectedConfigName = target
		local ok, msg = saveConfig(target, true)
		refreshDropdown(target)
		notify(ok and ("Created : " .. target) or msg)
	end,
})

Tabs.Config:AddButton({
	Title = "Overwrite",
	Callback = function()
		local target = sanitizeCfgName(SelectedConfigName)
		SelectedConfigName = target
		local ok, msg = saveConfig(target, false)
		refreshDropdown(target)
		notify(ok and ("Overwritten : " .. target) or msg)
	end,
	Func = function()
		local target = sanitizeCfgName(SelectedConfigName)
		SelectedConfigName = target
		local ok, msg = saveConfig(target, false)
		refreshDropdown(target)
		notify(ok and ("Overwritten : " .. target) or msg)
	end,
})

Tabs.Config:AddButton({
	Title = "Refresh",
	Callback = function()
		refreshDropdown(SelectedConfigName)
		notify("Configs refreshed")
	end,
	Func = function()
		refreshDropdown(SelectedConfigName)
		notify("Configs refreshed")
	end,
})

Tabs.Config:AddButton({
	Title = "Auto Load",
	Callback = function()
		local target = sanitizeCfgName(SelectedConfigName)
		SelectedConfigName = target
		local ok = setAutoloadName(target)
		refreshDropdown(target)
		notify(ok and ("Autoload set : " .. target) or "Erreur Autoload")
	end,
	Func = function()
		local target = sanitizeCfgName(SelectedConfigName)
		SelectedConfigName = target
		local ok = setAutoloadName(target)
		refreshDropdown(target)
		notify(ok and ("Autoload set : " .. target) or "Erreur Autoload")
	end,
})

-- Combat / Silent Aim / Wall Check / ESP / FOV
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

local function IsVisible(originPos, targetPart, targetCharacter)
	if not State.Blatant.WallCheck then
		return true
	end
	if not targetPart then
		return false
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignoreList = {}
	if LocalPlayer.Character then
		table.insert(ignoreList, LocalPlayer.Character)
	end
	local cam = GetCamera()
	if cam then
		table.insert(ignoreList, cam)
	end
	params.FilterDescendantsInstances = ignoreList

	local direction = targetPart.Position - originPos
	local result = workspace:Raycast(originPos, direction, params)
	if not result then
		return true
	end
	if targetCharacter and result.Instance:IsDescendantOf(targetCharacter) then
		return true
	end
	return false
end

local function GetAimPoint()
	local cam = GetCamera()
	return cam and Vector2.new(cam.ViewportSize.X * 0.5, cam.ViewportSize.Y * 0.5) or Vector2.new(0, 0)
end

local function getClosestSilentTarget(maxDist, partName, teamCheck)
	local cam = GetCamera()
	if not cam then return nil end
	local center = GetAimPoint()
	local best, bestD = nil, maxDist

	for _, plr in ipairs(Players:GetPlayers()) do
		if plr == LocalPlayer or (teamCheck and IsTeammate(plr)) then continue end
		local char = plr.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not char or not hum or hum.Health <= 0 then continue end
		local part = char:FindFirstChild(partName) or char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart")
		if not part then continue end
		if not IsVisible(cam.CFrame.Position, part, char) then continue end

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

if g then
	g.lpl_CurrentInstanceId = InstanceId
	g.lpl_CurrentState = State
	g.lpl_GetSilentTarget = getClosestSilentTarget
	g.lpl_IsVisible = IsVisible
end

-- Hook FireServer unique sans jamais bloquer le tir ni la recharge
if type(hookmetamethod) == "function" and type(getnamecallmethod) == "function" and not (g and g.lpl_FluentFireHooked) then
	if g then g.lpl_FluentFireHooked = true end
	local oldNamecall
	oldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
		local method = getnamecallmethod()
		if g and not g.lpl_IsUnloaded and g.lpl_CurrentState and (method == "FireServer" or method == "fireServer") then
			local activeState = g.lpl_CurrentState
			local silentCfg = activeState.SilentAim
			local remotesFolder = ReplicatedStorage:FindFirstChild("Remotes")
			local fireRemote = remotesFolder and remotesFolder:FindFirstChild("Fire")
			if silentCfg and silentCfg.Enabled and fireRemote and self == fireRemote then
				local chance = tonumber(silentCfg.HitChance) or 100
				if math.random(1, 100) <= chance then
					local getTargetFn = g.lpl_GetSilentTarget
					local visFn = g.lpl_IsVisible
					if type(getTargetFn) == "function" and type(visFn) == "function" then
						local targetPart = getTargetFn(silentCfg.FOVRadius, silentCfg.TargetPart, silentCfg.TeamCheck)
						if targetPart and visFn(workspace.CurrentCamera and workspace.CurrentCamera.CFrame.Position or Vector3.zero, targetPart, targetPart.Parent) then
							local args = { ... }
							local payload = args[1]
							local cam = workspace.CurrentCamera
							local origin = (type(payload) == "table" and typeof(payload.origin) == "Vector3") and payload.origin or (cam and cam.CFrame.Position or Vector3.zero)
							local delta = targetPart.Position - origin
							if delta.Magnitude > 1e-4 then
								if type(payload) == "table" and typeof(payload.aimDir) == "Vector3" then
									local newPayload = table.clone(payload)
									newPayload.aimDir = delta.Unit
									args[1] = newPayload
									return oldNamecall(self, unpack(args))
								elseif typeof(args[1]) == "Vector3" then
									args[1] = delta.Unit
									return oldNamecall(self, unpack(args))
								end
							end
						end
					end
				end
			end
		end
		return oldNamecall(self, ...)
	end)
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
	if g and g.lpl_CurrentInstanceId == InstanceId then
		g.lpl_IsUnloaded = true
	end
	State.Aimbot.Enabled = false
	State.Aimbot.ShowFOV = false
	State.SilentAim.Enabled = false
	State.Blatant.BlatantFullMode = false

	pcall(function() RunService:UnbindFromRenderStep("lpl_FluentCombatESP") end)
	for _, c in ipairs(Connections) do pcall(function() c:Disconnect() end) end
	table.clear(Connections)

	for plr in pairs(ESP_Objects) do removeESP(plr) end
	table.clear(ESP_Objects)

	destroyDrawingObj(fovCircle)
	fovCircle = nil

	if g and g.lpl_CurrentInstanceId == InstanceId then
		g.lpl_CurrentInstanceId = nil
		g.lpl_CurrentState = nil
		g.lpl_GetSilentTarget = nil
		g.lpl_IsVisible = nil
		g.lpl_ActiveFOVCircle = nil
		g.lpl_ActiveESPObjects = nil
		g.lpl_ActiveConnections = nil
	end

	pcall(function()
		if Window and type(Window.Destroy) == "function" then
			Window:Destroy()
		end
	end)
	pcall(function()
		if Fluent and type(Fluent.Destroy) == "function" then
			Fluent:Destroy()
		end
	end)
	pcall(function()
		if Window and Window.Instance then
			Window.Instance:Destroy()
		end
	end)
end

if g then
	g.UniversalCombatCleanup = UnloadScript
	g.lpl_FearlessCombatCleanup = UnloadScript
end

Tabs.Config:AddButton({
	Title = "Unload",
	Description = "Ferme l'UI et coupe FOV / ESP",
	Callback = UnloadScript,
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
	local activeFov = State.SilentAim.Enabled and State.SilentAim.FOVRadius
		or (State.Blatant.BlatantFullMode and State.Blatant.BlatantFOV or State.Aimbot.FOVRadius)
	fovCircle.Position = center
	fovCircle.Radius = activeFov
	fovCircle.Color = State.Aimbot.FOVColor
	fovCircle.Visible = State.Aimbot.ShowFOV and (State.Aimbot.Enabled or State.SilentAim.Enabled or State.Blatant.BlatantFullMode)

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
			if IsVisible(cam.CFrame.Position, head, char) then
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
	end

	local cursorFree = (UserInputService.MouseBehavior == Enum.MouseBehavior.Default)
	if closestHead and not cursorFree and (State.Blatant.BlatantFullMode or (State.Aimbot.Enabled and UserInputService:IsKeyDown(State.Aimbot.HoldKey))) then
		local targetCF = CFrame.lookAt(cam.CFrame.Position, closestHead.Position)
		local alpha = State.Blatant.BlatantFullMode and 1 or State.Aimbot.Smoothness
		cam.CFrame = cam.CFrame:Lerp(targetCF, alpha)
	end
end)

task.defer(function()
	local autoName = getAutoloadName()
	if autoName and loadConfig(autoName) then
		SelectedConfigName = autoName
		syncUIWithState()
	end
	refreshDropdown(SelectedConfigName)
end)
