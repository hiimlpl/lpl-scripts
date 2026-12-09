-- ============================================================================
-- COMBAT / ESP MODULE : combat_esp.lua (Linoria + Loader + Silent Aim + Alert)
-- ============================================================================
local HubContext = ...
local g = (type(getgenv) == "function") and getgenv() or nil

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")
local SoundService = game:GetService("SoundService")
local CoreGui = game:GetService("CoreGui")

local LocalPlayer = Players.LocalPlayer
local scriptStartTime = os.clock()

local function GetCamera()
	return workspace.CurrentCamera
end

local Workspace = type(HubContext) == "table" and HubContext.Workspace or nil

local isUnloadingAll = false
local isUnloaded = false
local Connections = {}
local ESP_Objects = {}
local activeAlertSounds = {}
local fovCircle = nil
local silentHookInstalled = false

-- Bibliothèque de sons d'alerte
local SoundLibrary = {
	["Siren Alert (Fort)"] = "rbxassetid://9118823101",
	["Alarm Buzzer"] = "rbxassetid://9120386436",
	["Bell Chime"] = "rbxassetid://4590662766",
	["Notification Ding"] = "rbxassetid://4590657391",
	["Radar Ping"] = "rbxassetid://138081500",
	["Metal Gong"] = "rbxassetid://9114222045",
	["Warning Beep"] = "rbxassetid://138087017",
}

local SoundNamesList = {}
for name in pairs(SoundLibrary) do
	table.insert(SoundNamesList, name)
end
table.sort(SoundNamesList)

local function clearAlertSounds()
	for _, snd in ipairs(activeAlertSounds) do
		pcall(function()
			snd:Stop()
			snd:Destroy()
		end)
	end
	table.clear(activeAlertSounds)

	pcall(function()
		for _, inst in ipairs(SoundService:GetChildren()) do
			if inst:IsA("Sound") and inst.Name == "lpl_JoinAlert" then
				inst:Stop()
				inst:Destroy()
			end
		end
	end)
end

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

local function destroyHubGuis()
	local containers = { CoreGui }
	local playerGui = LocalPlayer and LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if playerGui then
		table.insert(containers, playerGui)
	end

	for _, container in ipairs(containers) do
		pcall(function()
			for _, inst in ipairs(container:GetDescendants()) do
				if inst:IsA("ScreenGui") then
					local nameLower = string.lower(inst.Name)
					local hasHubTitle = false
					if nameLower:find("fearless") or nameLower:find("lpl") or nameLower:find("linoria") then
						hasHubTitle = true
					else
						for _, lbl in ipairs(inst:GetDescendants()) do
							if (lbl:IsA("TextLabel") or lbl:IsA("TextButton")) and type(lbl.Text) == "string" then
								if string.find(lbl.Text, "Fearless Contract", 1, true) then
									hasHubTitle = true
									break
								end
							end
						end
					end
					if hasHubTitle then
						inst:Destroy()
					end
				end
			end
		end)
	end
end

local function cleanupLegacyGlobals()
	if not g then return end
	pcall(function() RunService:UnbindFromRenderStep("lpl_LinoriaESP") end)
	pcall(function() RunService:UnbindFromRenderStep("lpl_LinoriaCombatESP") end)
	pcall(function() RunService:UnbindFromRenderStep("lpl_FluentCombatESP") end)

	for _, key in ipairs({ "lpl_ActiveConnections", "lpl_ESPConnections" }) do
		if type(g[key]) == "table" then
			for _, conn in ipairs(g[key]) do
				pcall(function() conn:Disconnect() end)
			end
			table.clear(g[key])
		end
	end

	for _, key in ipairs({ "lpl_ActiveESPObjects", "lpl_ESPObjects" }) do
		if type(g[key]) == "table" then
			for plr, entry in pairs(g[key]) do
				if entry then
					destroyDrawingObj(entry.Box)
					destroyDrawingObj(entry.Text)
				end
				g[key][plr] = nil
			end
		end
	end

	if g.lpl_ActiveFOVCircle then
		destroyDrawingObj(g.lpl_ActiveFOVCircle)
		g.lpl_ActiveFOVCircle = nil
	end
end

local FallbackDirs = {
	Root = (type(HubContext) == "table" and HubContext.RootDir) or "lpl_combat_configs",
	Configs = (type(HubContext) == "table" and HubContext.ConfigsDir) or "lpl_combat_configs/combat_configs",
	Autoload = (type(HubContext) == "table" and HubContext.AutoloadFile) or "lpl_combat_configs/combat_autoload.json",
}

local function sanitizeCfgName(n)
	if Workspace and type(Workspace.SanitizeName) == "function" then
		return Workspace.SanitizeName(n)
	end
	local clean = tostring(n or ""):gsub("^%s+", ""):gsub("%s+$", ""):gsub("[^%w_%-]", "_")
	return clean ~= "" and clean or "default"
end

local function getConfigsDir()
	return (Workspace and Workspace.Dirs and Workspace.Dirs.Configs) or FallbackDirs.Configs
end

local function getAutoloadPath()
	return (Workspace and Workspace.Dirs and Workspace.Dirs.Autoload) or FallbackDirs.Autoload
end

local function getCfgPath(name)
	if Workspace and type(Workspace.GetConfigPath) == "function" then
		return Workspace.GetConfigPath(name)
	end
	return getConfigsDir() .. "/" .. sanitizeCfgName(name) .. ".json"
end

local function ensureDirs()
	if Workspace and type(Workspace.EnsureDirs) == "function" then
		Workspace.EnsureDirs()
		return
	end
	if type(makefolder) == "function" and type(isfolder) == "function" then
		pcall(function()
			if not isfolder(FallbackDirs.Root) then makefolder(FallbackDirs.Root) end
			if not isfolder(FallbackDirs.Configs) then makefolder(FallbackDirs.Configs) end
		end)
	end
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

local function loadLinoria()
	local urls = {
		"https://raw.githubusercontent.com/violin-suzutsuki/LinoriaLib/main/Library.lua",
		"https://raw.githubusercontent.com/mstudio45/LinoriaLib/main/Library.lua",
	}
	for _, url in ipairs(urls) do
		local ok, lib = pcall(function()
			return loadstring(game:HttpGet(url))()
		end)
		if ok and type(lib) == "table" and type(lib.CreateWindow) == "function" then
			return lib
		end
	end
	return nil
end

local Library = loadLinoria()
if not Library then
	warn("[lpl | Fearless Contract] Impossible de charger Linoria.")
	return
end

local Window = Library:CreateWindow({
	Title = (type(HubContext) == "table" and HubContext.Title) or "lpl | Fearless Contract",
	Center = true,
	AutoShow = true,
	TabPadding = 8,
	MenuFadeTime = 0.2,
})

local Tabs = {
	SilentAim = Window:AddTab("Silent Aim"),
	ESP = Window:AddTab("ESP"),
	Server = Window:AddTab("Server"),
	Config = Window:AddTab("Config"),
}

local State = {
	SilentAim = {
		Enabled = false,
		ShowFOV = true,
		FOVRadius = 130,
		HitChance = 100,
		TargetPart = "Head",
		TeamCheck = true,
		WallCheck = true,
		FOVColor = Color3.fromRGB(255, 255, 255),
	},
	ESP = {
		Enabled = true,
		TeamCheck = false,
		WallCheck = false,
		ShowBoxes = true,
		ShowNames = true,
		ShowDistance = true,
		VisibleColor = Color3.fromRGB(65, 255, 120),
		HiddenColor = Color3.fromRGB(255, 65, 65),
	},
	JoinAlert = {
		Enabled = true,
		SelectedSound = "Siren Alert (Fort)",
		VolumeBoost = 10, -- De 1 à 10 (10 = volume maximal + empilement sonore)
		NotifyChat = true,
	},
}

local function notify(msg)
	pcall(function()
		if type(Library.Notify) == "function" then
			Library:Notify(tostring(msg), 3)
		end
	end)
end

-- Lecture sonore avec amplification (Volume Roblox max = 10, empilement jusqu'à 3 couches pour un son très fort)
local function playJoinAlertSound(soundName)
	if isUnloaded then return end
	local chosenName = soundName or State.JoinAlert.SelectedSound
	local soundId = SoundLibrary[chosenName] or SoundLibrary["Siren Alert (Fort)"]
	local boost = math.clamp(tonumber(State.JoinAlert.VolumeBoost) or 10, 1, 10)

	local layers = 1
	if boost >= 8 then
		layers = 3
	elseif boost >= 5 then
		layers = 2
	end

	for _ = 1, layers do
		pcall(function()
			local snd = Instance.new("Sound")
			snd.Name = "lpl_JoinAlert"
			snd.SoundId = soundId
			snd.Volume = boost
			snd.PlayOnRemove = false
			snd.Parent = SoundService
			table.insert(activeAlertSounds, snd)

			snd.Ended:Connect(function()
				local idx = table.find(activeAlertSounds, snd)
				if idx then table.remove(activeAlertSounds, idx) end
				pcall(function() snd:Destroy() end)
			end)

			snd:Play()
			task.delay(8, function()
				if snd and snd.Parent then
					local idx = table.find(activeAlertSounds, snd)
					if idx then table.remove(activeAlertSounds, idx) end
					pcall(function() snd:Destroy() end)
				end
			end)
		end)
	end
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

local function IsTargetVisible(originPos, targetPart, targetCharacter, useWallCheck)
	if not useWallCheck then
		return true
	end
	if not originPos or not targetPart then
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

local function GetScreenCenter()
	local cam = GetCamera()
	if not cam then
		return Vector2.new(0, 0)
	end
	return Vector2.new(cam.ViewportSize.X * 0.5, cam.ViewportSize.Y * 0.5)
end

local function GetClosestSilentTarget(originPos)
	local cam = GetCamera()
	if not cam then
		return nil
	end

	local center = GetScreenCenter()
	local maxFov = tonumber(State.SilentAim.FOVRadius) or 130
	local partName = tostring(State.SilentAim.TargetPart or "Head")
	local useTeamCheck = (State.SilentAim.TeamCheck == true)
	local useWallCheck = (State.SilentAim.WallCheck == true)

	local bestPart = nil
	local bestDist = maxFov

	for _, plr in ipairs(Players:GetPlayers()) do
		if plr == LocalPlayer then continue end
		if useTeamCheck and IsTeammate(plr) then continue end

		local char = plr.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not char or (hum and hum.Health <= 0) then continue end

		local targetPart = char:FindFirstChild(partName)
			or char:FindFirstChild("Head")
			or char:FindFirstChild("HumanoidRootPart")
		if not targetPart then continue end

		if not IsTargetVisible(originPos or cam.CFrame.Position, targetPart, char, useWallCheck) then
			continue
		end

		local screenPos, onScreen = cam:WorldToViewportPoint(targetPart.Position)
		if onScreen then
			local dist = (Vector2.new(screenPos.X, screenPos.Y) - center).Magnitude
			if dist < bestDist then
				bestDist = dist
				bestPart = targetPart
			end
		end
	end

	return bestPart
end

local function isFireRemote(remote)
	if not remote then return false end
	if not (remote:IsA("RemoteEvent") or remote:IsA("UnreliableRemoteEvent")) then
		return false
	end
	local nameLower = string.lower(remote.Name)
	local blocked = {
		"equip", "unequip", "knife", "melee", "slot", "hotbar", "tool",
		"buy", "purchase", "shop", "reload", "ammo", "chat", "emote",
		"ui", "gui", "menu", "ping", "heartbeat"
	}
	for _, kw in ipairs(blocked) do
		if string.find(nameLower, kw, 1, true) then
			return false
		end
	end
	return string.find(nameLower, "fire", 1, true) ~= nil
		or string.find(nameLower, "shoot", 1, true) ~= nil
		or string.find(nameLower, "shot", 1, true) ~= nil
		or string.find(nameLower, "bullet", 1, true) ~= nil
		or string.find(nameLower, "cast", 1, true) ~= nil
		or string.find(nameLower, "ray", 1, true) ~= nil
end

local function rewriteFireArgs(args, origin, targetPos)
	local delta = targetPos - origin
	if delta.Magnitude <= 1e-4 then
		return nil
	end
	local aimDir = delta.Unit

	local changed = false
	local outArgs = table.create(#args)

	for i, arg in ipairs(args) do
		if type(arg) == "table" then
			local cloned = table.clone(arg)
			local subChanged = false
			for k, v in pairs(cloned) do
				local kl = string.lower(tostring(k))
				if typeof(v) == "Vector3" then
					if kl:find("dir", 1, true) or kl:find("look", 1, true) or kl:find("vec", 1, true) then
						cloned[k] = aimDir
						subChanged = true
					elseif kl:find("pos", 1, true) or kl:find("target", 1, true) or kl:find("hit", 1, true) or kl:find("end", 1, true) then
						cloned[k] = targetPos
						subChanged = true
					end
				elseif typeof(v) == "CFrame" then
					if kl:find("cf", 1, true) or kl:find("aim", 1, true) or kl:find("target", 1, true) then
						cloned[k] = CFrame.lookAt(v.Position, targetPos)
						subChanged = true
					end
				end
			end
			if subChanged then
				outArgs[i] = cloned
				changed = true
			else
				outArgs[i] = arg
			end
		elseif typeof(arg) == "Vector3" then
			outArgs[i] = (arg.Magnitude <= 2.5) and aimDir or targetPos
			changed = true
		elseif typeof(arg) == "CFrame" then
			outArgs[i] = CFrame.lookAt(arg.Position, targetPos)
			changed = true
		else
			outArgs[i] = arg
		end
	end

	return changed and outArgs or nil
end

local function ensureSilentAimHook()
	if silentHookInstalled or (g and g.lpl_SilentAimHookInstalled) then
		return
	end
	if type(hookmetamethod) ~= "function" or type(getnamecallmethod) ~= "function" then
		return
	end

	silentHookInstalled = true
	if g then g.lpl_SilentAimHookInstalled = true end

	local oldNamecall
	oldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
		local method = getnamecallmethod()
		if (method == "FireServer" or method == "fireServer")
			and g
			and not g.lpl_IsUnloaded
			and g.lpl_SilentState
			and g.lpl_SilentState.Enabled == true
			and type(g.lpl_GetSilentTarget) == "function"
			and isFireRemote(self)
		then
			local sCfg = g.lpl_SilentState
			local chance = math.clamp(tonumber(sCfg.HitChance) or 100, 0, 100)
			if math.random(1, 100) <= chance then
				local cam = workspace.CurrentCamera
				local origin = cam and cam.CFrame.Position or Vector3.zero
				local rawArgs = { ... }

				for _, item in ipairs(rawArgs) do
					if type(item) == "table" and typeof(item.origin) == "Vector3" then
						origin = item.origin
						break
					end
				end

				local targetPart = g.lpl_GetSilentTarget(origin)
				if targetPart then
					local patched = rewriteFireArgs(rawArgs, origin, targetPart.Position)
					if patched then
						return oldNamecall(self, unpack(patched))
					end
				end
			end
		end

		return oldNamecall(self, ...)
	end)
end

-- UI Silent Aim
local SilentBox = Tabs.SilentAim:AddLeftGroupbox("Silent Aim")
local SilentEnabledToggle = SilentBox:AddToggle("SilentAimEnabled", {
	Text = "Enable Silent Aim",
	Default = State.SilentAim.Enabled,
	Callback = function(v)
		State.SilentAim.Enabled = v
		if g then g.lpl_SilentState = State.SilentAim end
		if v then ensureSilentAimHook() end
	end,
})
local SilentFOVToggle = SilentBox:AddToggle("SilentAimShowFOV", {
	Text = "Show FOV Circle",
	Default = State.SilentAim.ShowFOV,
	Callback = function(v) State.SilentAim.ShowFOV = v end,
})
local SilentFOVSlider = SilentBox:AddSlider("SilentAimFOV", {
	Text = "FOV Radius",
	Default = State.SilentAim.FOVRadius,
	Min = 20, Max = 600, Rounding = 0,
	Callback = function(v) State.SilentAim.FOVRadius = v end,
})
local SilentHitSlider = SilentBox:AddSlider("SilentAimHitChance", {
	Text = "Hit Chance (%)",
	Default = State.SilentAim.HitChance,
	Min = 1, Max = 100, Rounding = 0,
	Callback = function(v) State.SilentAim.HitChance = v end,
})
local SilentPartDropdown = SilentBox:AddDropdown("SilentAimTargetPart", {
	Text = "Target Part",
	Values = { "Head", "HumanoidRootPart" },
	Default = (State.SilentAim.TargetPart == "HumanoidRootPart") and 2 or 1,
	Multi = false,
	Callback = function(v)
		if v then State.SilentAim.TargetPart = tostring(v) end
	end,
})
local SilentTeamToggle = SilentBox:AddToggle("SilentAimTeamCheck", {
	Text = "Team Check",
	Default = State.SilentAim.TeamCheck,
	Callback = function(v) State.SilentAim.TeamCheck = v end,
})
local SilentWallToggle = SilentBox:AddToggle("SilentAimWallCheck", {
	Text = "Wall Check",
	Default = State.SilentAim.WallCheck,
	Callback = function(v) State.SilentAim.WallCheck = v end,
})

-- UI ESP
local ESPBoxGroup = Tabs.ESP:AddLeftGroupbox("ESP")
local ESPEnabledToggle = ESPBoxGroup:AddToggle("ESPEnabled", {
	Text = "Enable ESP",
	Default = State.ESP.Enabled,
	Callback = function(v) State.ESP.Enabled = v end,
})
local ESPTeamToggle = ESPBoxGroup:AddToggle("ESPTeamCheck", {
	Text = "Team Check",
	Default = State.ESP.TeamCheck,
	Callback = function(v) State.ESP.TeamCheck = v end,
})
local ESPWallToggle = ESPBoxGroup:AddToggle("ESPWallCheck", {
	Text = "Wall Check",
	Default = State.ESP.WallCheck,
	Callback = function(v) State.ESP.WallCheck = v end,
})
local ESPBoxesToggle = ESPBoxGroup:AddToggle("ESPBoxes", {
	Text = "2D Boxes",
	Default = State.ESP.ShowBoxes,
	Callback = function(v) State.ESP.ShowBoxes = v end,
})
local ESPNamesToggle = ESPBoxGroup:AddToggle("ESPNames", {
	Text = "Show Names",
	Default = State.ESP.ShowNames,
	Callback = function(v) State.ESP.ShowNames = v end,
})
local ESPDistToggle = ESPBoxGroup:AddToggle("ESPDistance", {
	Text = "Show Distance",
	Default = State.ESP.ShowDistance,
	Callback = function(v) State.ESP.ShowDistance = v end,
})

-- Server Hop & Rejoin
local function rejoinServer()
	notify("Rejoin en cours...")
	task.spawn(function()
		local ok = pcall(function()
			if #Players:GetPlayers() <= 1 then
				LocalPlayer:Kick("\nRejoining...")
				task.wait(0.1)
				TeleportService:Teleport(game.PlaceId, LocalPlayer)
			else
				TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer)
			end
		end)
		if not ok then
			pcall(function() TeleportService:Teleport(game.PlaceId, LocalPlayer) end)
		end
	end)
end

local function serverHop()
	notify("Recherche d'un autre serveur...")
	task.spawn(function()
		local servers = {}
		local cursor = ""
		local placeId = game.PlaceId
		local currentJobId = game.JobId

		for _ = 1, 5 do
			local url = string.format(
				"https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=100%s",
				placeId,
				cursor ~= "" and ("&cursor=" .. HttpService:UrlEncode(cursor)) or ""
			)
			local okGet, raw = pcall(function() return game:HttpGet(url) end)
			if not okGet or type(raw) ~= "string" then break end
			local okDec, data = pcall(HttpService.JSONDecode, HttpService, raw)
			if not okDec or type(data) ~= "table" or type(data.data) ~= "table" then break end

			for _, srv in ipairs(data.data) do
				if type(srv) == "table"
					and type(srv.id) == "string"
					and srv.id ~= currentJobId
					and tonumber(srv.playing)
					and tonumber(srv.maxPlayers)
					and srv.playing < srv.maxPlayers
				then
					table.insert(servers, srv.id)
				end
			end

			if type(data.nextPageCursor) == "string" and data.nextPageCursor ~= "" then
				cursor = data.nextPageCursor
			else
				break
			end
		end

		if #servers > 0 then
			local chosenId = servers[math.random(1, #servers)]
			pcall(function() TeleportService:TeleportToPlaceInstance(placeId, chosenId, LocalPlayer) end)
		else
			notify("Aucun autre serveur trouvé, essai Rejoin...")
			pcall(function() TeleportService:Teleport(placeId, LocalPlayer) end)
		end
	end)
end

local ServerBox = Tabs.Server:AddLeftGroupbox("Server Actions")
ServerBox:AddButton({ Text = "Server Hop", Func = serverHop })
ServerBox:AddButton({ Text = "Rejoin", Func = rejoinServer })

-- UI Sound Alert Library (onglet Server à droite)
local AlertBox = Tabs.Server:AddRightGroupbox("Player Join Sound Alert")
local JoinAlertToggle = AlertBox:AddToggle("JoinAlertEnabled", {
	Text = "Enable Join Alert",
	Default = State.JoinAlert.Enabled,
	Callback = function(v) State.JoinAlert.Enabled = v end,
})
local JoinAlertNotifyToggle = AlertBox:AddToggle("JoinAlertNotify", {
	Text = "Show Notification",
	Default = State.JoinAlert.NotifyChat,
	Callback = function(v) State.JoinAlert.NotifyChat = v end,
})

local defaultSoundIdx = table.find(SoundNamesList, State.JoinAlert.SelectedSound) or 1
local JoinSoundDropdown = AlertBox:AddDropdown("JoinAlertSoundLib", {
	Text = "Sound Library",
	Values = SoundNamesList,
	Default = defaultSoundIdx,
	Multi = false,
	Callback = function(v)
		if v and SoundLibrary[tostring(v)] then
			State.JoinAlert.SelectedSound = tostring(v)
		end
	end,
})

local JoinVolumeSlider = AlertBox:AddSlider("JoinAlertVolume", {
	Text = "Volume Boost (Max 10)",
	Default = State.JoinAlert.VolumeBoost,
	Min = 1, Max = 10, Rounding = 0,
	Callback = function(v) State.JoinAlert.VolumeBoost = v end,
})

AlertBox:AddButton({
	Text = "Test Sound",
	Func = function()
		playJoinAlertSound(State.JoinAlert.SelectedSound)
		notify("Test son : " .. tostring(State.JoinAlert.SelectedSound) .. " (Vol: " .. tostring(State.JoinAlert.VolumeBoost) .. ")")
	end,
})

-- Configs locales
local function listConfigs()
	if Workspace and type(Workspace.ListConfigs) == "function" then
		return Workspace.ListConfigs()
	end
	ensureDirs()
	local names, seen = {}, {}
	if type(listfiles) == "function" then
		local ok, files = pcall(listfiles, getConfigsDir())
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
	if #names == 0 then table.insert(names, "default") end
	return names
end

local function writeJsonFile(path, tbl)
	if Workspace and type(Workspace.WriteJSON) == "function" then
		return Workspace.WriteJSON(path, tbl)
	end
	if type(writefile) ~= "function" then return false, "writefile indisponible" end
	ensureDirs()
	local okEnc, encoded = pcall(HttpService.JSONEncode, HttpService, tbl)
	if not okEnc or type(encoded) ~= "string" then return false, "Erreur encodage JSON" end
	local okW, errW = pcall(writefile, path, encoded)
	if not okW then return false, tostring(errW) end
	return true
end

local function readJsonFile(path)
	if Workspace and type(Workspace.ReadJSON) == "function" then
		return Workspace.ReadJSON(path)
	end
	if type(isfile) ~= "function" or type(readfile) ~= "function" then return nil end
	local okEx, exists = pcall(isfile, path)
	if not okEx or not exists then return nil end
	local okR, raw = pcall(readfile, path)
	if not okR or type(raw) ~= "string" or raw == "" then return nil end
	local okD, decoded = pcall(HttpService.JSONDecode, HttpService, raw)
	return (okD and type(decoded) == "table") and decoded or nil
end

local function saveConfig(name, onlyIfMissing)
	local target = sanitizeCfgName(name)
	local path = getCfgPath(target)
	if onlyIfMissing and type(isfile) == "function" then
		local okEx, exists = pcall(isfile, path)
		if okEx and exists then
			return false, "Config déjà existante : " .. target
		end
	end
	local okW, errW = writeJsonFile(path, serializeValue(State))
	if not okW then return false, tostring(errW) end
	return true, target
end

local function loadConfig(name)
	local decoded = readJsonFile(getCfgPath(name))
	if not decoded then return false end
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
	local decoded = readJsonFile(getAutoloadPath())
	if decoded and type(decoded.name) == "string" and decoded.name ~= "" then
		return sanitizeCfgName(decoded.name)
	end
	return nil
end

local function setAutoloadName(name)
	local target = sanitizeCfgName(name)
	local okSave = saveConfig(target, false)
	if not okSave then return false end
	return writeJsonFile(getAutoloadPath(), { name = target })
end

local function syncUIWithState()
	pcall(function()
		if SilentEnabledToggle and SilentEnabledToggle.SetValue then SilentEnabledToggle:SetValue(State.SilentAim.Enabled) end
		if SilentFOVToggle and SilentFOVToggle.SetValue then SilentFOVToggle:SetValue(State.SilentAim.ShowFOV) end
		if SilentFOVSlider and SilentFOVSlider.SetValue then SilentFOVSlider:SetValue(State.SilentAim.FOVRadius) end
		if SilentHitSlider and SilentHitSlider.SetValue then SilentHitSlider:SetValue(State.SilentAim.HitChance) end
		if SilentPartDropdown and SilentPartDropdown.SetValue then SilentPartDropdown:SetValue(State.SilentAim.TargetPart) end
		if SilentTeamToggle and SilentTeamToggle.SetValue then SilentTeamToggle:SetValue(State.SilentAim.TeamCheck) end
		if SilentWallToggle and SilentWallToggle.SetValue then SilentWallToggle:SetValue(State.SilentAim.WallCheck) end

		if ESPEnabledToggle and ESPEnabledToggle.SetValue then ESPEnabledToggle:SetValue(State.ESP.Enabled) end
		if ESPTeamToggle and ESPTeamToggle.SetValue then ESPTeamToggle:SetValue(State.ESP.TeamCheck) end
		if ESPWallToggle and ESPWallToggle.SetValue then ESPWallToggle:SetValue(State.ESP.WallCheck) end
		if ESPBoxesToggle and ESPBoxesToggle.SetValue then ESPBoxesToggle:SetValue(State.ESP.ShowBoxes) end
		if ESPNamesToggle and ESPNamesToggle.SetValue then ESPNamesToggle:SetValue(State.ESP.ShowNames) end
		if ESPDistToggle and ESPDistToggle.SetValue then ESPDistToggle:SetValue(State.ESP.ShowDistance) end

		if JoinAlertToggle and JoinAlertToggle.SetValue then JoinAlertToggle:SetValue(State.JoinAlert.Enabled) end
		if JoinAlertNotifyToggle and JoinAlertNotifyToggle.SetValue then JoinAlertNotifyToggle:SetValue(State.JoinAlert.NotifyChat) end
		if JoinSoundDropdown and JoinSoundDropdown.SetValue and SoundLibrary[State.JoinAlert.SelectedSound] then
			JoinSoundDropdown:SetValue(State.JoinAlert.SelectedSound)
		end
		if JoinVolumeSlider and JoinVolumeSlider.SetValue then JoinVolumeSlider:SetValue(State.JoinAlert.VolumeBoost) end
	end)
end

local SelectedConfigName = getAutoloadName() or "default"
local ConfigBox = Tabs.Config:AddLeftGroupbox("Config")
local AutoloadLabel = ConfigBox:AddLabel("Autoload: none")

local function refreshAutoloadStatus()
	local autoCfg = getAutoloadName()
	pcall(function() AutoloadLabel:SetText("Autoload: " .. (autoCfg or "none")) end)
end

local ConfigDropdown

local function refreshDropdown(sel)
	local vals = listConfigs()
	local target = sel and sanitizeCfgName(sel) or SelectedConfigName
	pcall(function()
		if ConfigDropdown and ConfigDropdown.SetValues then ConfigDropdown:SetValues(vals) end
		if ConfigDropdown and ConfigDropdown.SetValue and target then ConfigDropdown:SetValue(target) end
	end)
	refreshAutoloadStatus()
end

ConfigBox:AddInput("ConfigNameInput", {
	Default = SelectedConfigName,
	Numeric = false,
	Finished = false,
	Text = "Config name",
	Placeholder = "default",
	Callback = function(txt) SelectedConfigName = sanitizeCfgName(txt) end,
})

ConfigDropdown = ConfigBox:AddDropdown("ConfigListDropdown", {
	Values = listConfigs(),
	Default = 1,
	Multi = false,
	Text = "Config list",
	Callback = function(v)
		if v and tostring(v) ~= "" then
			local clean = sanitizeCfgName(v)
			SelectedConfigName = clean
			if loadConfig(clean) then
				syncUIWithState()
				if State.SilentAim.Enabled then ensureSilentAimHook() end
				notify("Loaded : " .. clean)
			end
		end
	end,
})

ConfigBox:AddButton({
	Text = "Create Config",
	Func = function()
		local target = sanitizeCfgName(SelectedConfigName)
		SelectedConfigName = target
		local ok, msg = saveConfig(target, true)
		refreshDropdown(target)
		notify(ok and ("Created : " .. target) or msg)
	end,
})

ConfigBox:AddButton({
	Text = "Overwrite",
	Func = function()
		local target = sanitizeCfgName(SelectedConfigName)
		SelectedConfigName = target
		local ok, msg = saveConfig(target, false)
		refreshDropdown(target)
		notify(ok and ("Overwritten : " .. target) or msg)
	end,
})

ConfigBox:AddButton({
	Text = "Refresh",
	Func = function()
		refreshDropdown(SelectedConfigName)
		notify("Configs refreshed")
	end,
})

ConfigBox:AddButton({
	Text = "Auto Load",
	Func = function()
		local target = sanitizeCfgName(SelectedConfigName)
		SelectedConfigName = target
		local ok = setAutoloadName(target)
		refreshDropdown(target)
		notify(ok and ("Autoload set : " .. target) or "Erreur Autoload")
	end,
})

-- Objets Drawing (FOV + ESP)
fovCircle = Drawing.new("Circle")
fovCircle.Thickness = 1.5
fovCircle.Filled = false
fovCircle.NumSides = 64
fovCircle.Visible = false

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

local function unloadThisInstance()
	if isUnloaded then return end
	isUnloaded = true
	State.SilentAim.Enabled = false
	State.SilentAim.ShowFOV = false
	State.ESP.Enabled = false
	State.JoinAlert.Enabled = false

	for _, c in ipairs(Connections) do
		pcall(function() c:Disconnect() end)
	end
	table.clear(Connections)

	clearAlertSounds()

	for plr in pairs(ESP_Objects) do
		removeESP(plr)
	end
	table.clear(ESP_Objects)

	destroyDrawingObj(fovCircle)
	fovCircle = nil

	pcall(function()
		if type(Library.Unload) == "function" then
			Library:Unload()
		end
	end)
end

local function UnloadAllVersions()
	if isUnloadingAll then return end
	isUnloadingAll = true

	unloadThisInstance()
	cleanupLegacyGlobals()
	clearAlertSounds()

	if g and type(g.lpl_AllCleanups) == "table" then
		local listCopy = {}
		for _, fn in ipairs(g.lpl_AllCleanups) do
			if type(fn) == "function" and fn ~= UnloadAllVersions then
				table.insert(listCopy, fn)
			end
		end
		for _, fn in ipairs(listCopy) do
			pcall(fn)
		end
		table.clear(g.lpl_AllCleanups)
	end

	destroyHubGuis()

	if g then
		g.lpl_IsUnloaded = true
		g.lpl_ESPIsUnloaded = true
		g.lpl_SilentState = nil
		g.lpl_GetSilentTarget = nil
		g.lpl_ActiveESPObjects = nil
		g.lpl_ESPObjects = nil
		g.lpl_ActiveConnections = nil
		g.lpl_ESPConnections = nil
		g.lpl_ActiveFOVCircle = nil
	end

	isUnloadingAll = false
end

if g then
	if type(g.lpl_AllCleanups) == "table" then
		local oldList = {}
		for _, fn in ipairs(g.lpl_AllCleanups) do
			if type(fn) == "function" then
				table.insert(oldList, fn)
			end
		end
		for _, fn in ipairs(oldList) do
			pcall(fn)
		end
		table.clear(g.lpl_AllCleanups)
	else
		g.lpl_AllCleanups = {}
	end
	cleanupLegacyGlobals()
	g.lpl_IsUnloaded = false
	g.lpl_ESPIsUnloaded = false
	g.lpl_SilentState = State.SilentAim
	g.lpl_GetSilentTarget = GetClosestSilentTarget
	g.lpl_ActiveConnections = Connections
	g.lpl_ESPConnections = Connections
	g.lpl_ActiveESPObjects = ESP_Objects
	g.lpl_ESPObjects = ESP_Objects
	g.lpl_ActiveFOVCircle = fovCircle
	table.insert(g.lpl_AllCleanups, UnloadAllVersions)
	g.UniversalCombatCleanup = UnloadAllVersions
	g.lpl_FearlessCombatCleanup = UnloadAllVersions
	g.lpl_ESPCleanup = UnloadAllVersions
end

for _, p in ipairs(Players:GetPlayers()) do
	createESP(p)
end

-- Détection d'arrivée d'un joueur en cours de partie + alerte sonore
table.insert(Connections, Players.PlayerAdded:Connect(function(plr)
	if isUnloaded then return end
	createESP(plr)

	if plr == LocalPlayer then return end

	-- Ignore les joueurs déjà en train de charger dans les 3 premières secondes
	if (os.clock() - scriptStartTime) < 3 then
		return
	end

	if State.JoinAlert.Enabled then
		playJoinAlertSound(State.JoinAlert.SelectedSound)
		if State.JoinAlert.NotifyChat then
			notify("[ALERTE] " .. plr.DisplayName .. " (@" .. plr.Name .. ") a rejoint la partie !")
		end
	end
end))

table.insert(Connections, Players.PlayerRemoving:Connect(removeESP))

ConfigBox:AddButton({
	Text = "Unload",
	Func = UnloadAllVersions,
})

table.insert(Connections, RunService.RenderStepped:Connect(function()
	if isUnloaded then return end

	local cam = GetCamera()
	if not cam then
		if fovCircle then fovCircle.Visible = false end
		return
	end

	if fovCircle then
		fovCircle.Position = GetScreenCenter()
		fovCircle.Radius = State.SilentAim.FOVRadius
		fovCircle.Color = State.SilentAim.FOVColor
		fovCircle.Visible = State.SilentAim.Enabled and State.SilentAim.ShowFOV
	end

	local myChar = LocalPlayer.Character
	local myRoot = myChar and (myChar:FindFirstChild("HumanoidRootPart") or myChar:FindFirstChildWhichIsA("BasePart"))
	local originPos = cam.CFrame.Position

	for _, plr in ipairs(Players:GetPlayers()) do
		if plr == LocalPlayer then continue end
		local e = ESP_Objects[plr]
		if not e then continue end

		local char = plr.Character
		local root = char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso"))
		local head = char and (char:FindFirstChild("Head") or root)
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local alive = (root ~= nil) and (head ~= nil) and (not hum or hum.Health > 0)
		local mate = IsTeammate(plr)

		if State.ESP.Enabled and alive and not (State.ESP.TeamCheck and mate) then
			local visible = IsTargetVisible(originPos, head, char, State.ESP.WallCheck)
			local activeColor = visible and State.ESP.VisibleColor or State.ESP.HiddenColor

			if State.ESP.ShowBoxes then
				local topP, topOk = cam:WorldToViewportPoint(head.Position + Vector3.new(0, 0.8, 0))
				local botP, botOk = cam:WorldToViewportPoint(root.Position - Vector3.new(0, 3.0, 0))
				if topOk and botOk then
					local h = math.max(12, math.abs(botP.Y - topP.Y))
					local w = math.max(8, h * 0.55)
					e.Box.Size = Vector2.new(w, h)
					e.Box.Position = Vector2.new(((topP.X + botP.X) * 0.5) - (w * 0.5), math.min(topP.Y, botP.Y))
					e.Box.Color = activeColor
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
				if State.ESP.ShowNames then
					line = plr.DisplayName .. " (@" .. plr.Name .. ")"
				end
				if State.ESP.ShowDistance and myRoot then
					local dist = math.floor((myRoot.Position - root.Position).Magnitude)
					line = line .. (line ~= "" and "\n" or "") .. "[" .. dist .. " studs]"
				end
				e.Text.Text = line
				e.Text.Color = activeColor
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
end))

task.defer(function()
	local autoName = getAutoloadName()
	if autoName and loadConfig(autoName) then
		SelectedConfigName = autoName
		syncUIWithState()
		if State.SilentAim.Enabled then ensureSilentAimHook() end
	end
	refreshDropdown(SelectedConfigName)
end)

return {
	Unload = UnloadAllVersions,
	State = State,
}
