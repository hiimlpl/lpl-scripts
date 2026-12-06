-- ============================================================================
-- COMBAT ESP : lpl | Fearless Contract (Linoria + Silent Aim Sans Hook Bloquant)
-- ============================================================================
local HubContext = ...
local g = (type(getgenv) == "function") and getgenv() or nil

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")
local CoreGui = game:GetService("CoreGui")

local LocalPlayer = Players.LocalPlayer
local function GetCamera()
	return workspace.CurrentCamera
end

local Workspace = type(HubContext) == "table" and HubContext.Workspace or nil

local isUnloadingAll = false
local isUnloaded = false
local Connections = {}
local ESP_Objects = {}
local fovCircle = nil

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

-- Objets Drawing (FOV + ESP) sans toucher à la caméra ni aux clics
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
	State.Blatant.BlatantFullMode = false
	State.ESP.Enabled = false

	pcall(function() RunService:UnbindFromRenderStep("lpl_LinoriaCombatESP") end)
	for _, c in ipairs(Connections) do pcall(function() c:Disconnect() end) end
	table.clear(Connections)

	for plr in pairs(ESP_Objects) do removeESP(plr) end
	table.clear(ESP_Objects)

	destroyDrawingObj(fovCircle)
	fovCircle = nil

	pcall(function()
		if type(Library.Unload) == "function" then Library:Unload() end
	end)
end

local function UnloadAllVersions()
	if isUnloadingAll then return end
	isUnloadingAll = true

	unloadThisInstance()
	cleanupLegacyGlobals()

	if g and type(g.lpl_AllCleanups) == "table" then
		local listCopy = {}
		for _, fn in ipairs(g.lpl_AllCleanups) do
			if type(fn) == "function" and fn ~= UnloadAllVersions then
				table.insert(listCopy, fn)
			end
		end
		for _, fn in ipairs(listCopy) do pcall(fn) end
		table.clear(g.lpl_AllCleanups)
	end

	destroyHubGuis()

	if g then
		g.lpl_IsUnloaded = true
		g.lpl_ESPIsUnloaded = true
		g.lpl_ActiveSilentState = nil
		g.lpl_GetSilentTargetFn = nil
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
			if type(fn) == "function" then table.insert(oldList, fn) end
		end
		for _, fn in ipairs(oldList) do pcall(fn) end
		table.clear(g.lpl_AllCleanups)
	else
		g.lpl_AllCleanups = {}
	end
	cleanupLegacyGlobals()
	g.lpl_IsUnloaded = false
	g.lpl_ESPIsUnloaded = false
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

for _, p in ipairs(Players:GetPlayers()) do createESP(p) end
table.insert(Connections, Players.PlayerAdded:Connect(createESP))
table.insert(Connections, Players.PlayerRemoving:Connect(removeESP))

ConfigBox:AddButton({ Text = "Unload", Func = UnloadAllVersions })

RunService:BindToRenderStep("lpl_LinoriaCombatESP", Enum.RenderPriority.Camera.Value + 1, function()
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
		or (State.Blatant.BlatantFullMode and State.Blatant.BlatantFOV or State.SilentAim.FOVRadius)
	fovCircle.Position = center
	fovCircle.Radius = activeFov
	fovCircle.Color = State.SilentAim.FOVColor
	fovCircle.Visible = State.SilentAim.ShowFOV and (State.SilentAim.Enabled or State.Blatant.BlatantFullMode)

	local myChar = LocalPlayer.Character
	local myRoot = myChar and (myChar:FindFirstChild("HumanoidRootPart") or myChar:FindFirstChildWhichIsA("BasePart"))

	for _, plr in ipairs(Players:GetPlayers()) do
		if plr == LocalPlayer then continue end
		local e = ESP_Objects[plr]
		local char = plr.Character
		local root = char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso"))
		local head = char and (char:FindFirstChild("Head") or root)
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local alive = (root ~= nil) and (head ~= nil) and (not hum or hum.Health > 0)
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

return {
	Unload = UnloadAllVersions,
	State = State,
}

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
	Blatant = Window:AddTab("Blatant"),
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
		FOVColor = Color3.fromRGB(255, 255, 255),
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
}

local function notify(msg)
	pcall(function()
		if type(Library.Notify) == "function" then
			Library:Notify(tostring(msg), 2.5)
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

local function GetAimPoint()
	local cam = GetCamera()
	return cam and Vector2.new(cam.ViewportSize.X * 0.5, cam.ViewportSize.Y * 0.5) or Vector2.new(0, 0)
end

-- UI Silent Aim
local SilentBox = Tabs.SilentAim:AddLeftGroupbox("Silent Aim")
local SilentEnabledToggle = SilentBox:AddToggle("SilentAimEnabled", {
	Text = "Enable Silent Aim",
	Default = State.SilentAim.Enabled,
	Callback = function(v)
		State.SilentAim.Enabled = v
	end,
})
local SilentFOVToggle = SilentBox:AddToggle("SilentAimShowFOV", {
	Text = "Show FOV",
	Default = State.SilentAim.ShowFOV,
	Callback = function(v) State.SilentAim.ShowFOV = v end,
})
local SilentFOVSlider = SilentBox:AddSlider("SilentAimFOV", {
	Text = "Silent FOV Radius",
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

-- UI Blatant (Wall Check sous Blatant)
local BlatantBox = Tabs.Blatant:AddLeftGroupbox("Blatant")
local BlatantModeToggle = BlatantBox:AddToggle("BlatantFullMode", {
	Text = "Blatant Mode (Head Lock)",
	Default = State.Blatant.BlatantFullMode,
	Callback = function(v) State.Blatant.BlatantFullMode = v end,
})
local BlatantWallToggle = BlatantBox:AddToggle("BlatantWallCheck", {
	Text = "Wall Check",
	Default = State.Blatant.WallCheck,
	Callback = function(v) State.Blatant.WallCheck = v end,
})
local BlatantFOVSlider = BlatantBox:AddSlider("BlatantFOV", {
	Text = "Blatant FOV",
	Default = State.Blatant.BlatantFOV,
	Min = 20, Max = 600, Rounding = 0,
	Callback = function(v) State.Blatant.BlatantFOV = v end,
})

-- UI ESP
local ESPBoxGroup = Tabs.ESP:AddLeftGroupbox("ESP")
local ESPEnabledToggle = ESPBoxGroup:AddToggle("ESPEnabled", {
	Text = "Enable ESP",
	Default = State.ESP.Enabled,
	Callback = function(v) State.ESP.Enabled = v end,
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
local ESPTeamToggle = ESPBoxGroup:AddToggle("ESPTeamCheck", {
	Text = "Team Check",
	Default = State.ESP.TeamCheck,
	Callback = function(v) State.ESP.TeamCheck = v end,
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

		if BlatantModeToggle and BlatantModeToggle.SetValue then BlatantModeToggle:SetValue(State.Blatant.BlatantFullMode) end
		if BlatantWallToggle and BlatantWallToggle.SetValue then BlatantWallToggle:SetValue(State.Blatant.WallCheck) end
		if BlatantFOVSlider and BlatantFOVSlider.SetValue then BlatantFOVSlider:SetValue(State.Blatant.BlatantFOV) end

		if ESPEnabledToggle and ESPEnabledToggle.SetValue then ESPEnabledToggle:SetValue(State.ESP.Enabled) end
		if ESPBoxesToggle and ESPBoxesToggle.SetValue then ESPBoxesToggle:SetValue(State.ESP.ShowBoxes) end
		if ESPNamesToggle and ESPNamesToggle.SetValue then ESPNamesToggle:SetValue(State.ESP.ShowNames) end
		if ESPDistToggle and ESPDistToggle.SetValue then ESPDistToggle:SetValue(State.ESP.ShowDistance) end
		if ESPTeamToggle and ESPTeamToggle.SetValue then ESPTeamToggle:SetValue(State.ESP.TeamCheck) end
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
	State.Blatant.BlatantFullMode = false
	State.ESP.Enabled = false

	pcall(function() RunService:UnbindFromRenderStep("lpl_LinoriaCombatESP") end)
	for _, c in ipairs(Connections) do pcall(function() c:Disconnect() end) end
	table.clear(Connections)

	for plr in pairs(ESP_Objects) do removeESP(plr) end
	table.clear(ESP_Objects)

	destroyDrawingObj(fovCircle)
	fovCircle = nil

	pcall(function()
		if type(Library.Unload) == "function" then Library:Unload() end
	end)
end

local function UnloadAllVersions()
	if isUnloadingAll then return end
	isUnloadingAll = true

	unloadThisInstance()
	cleanupLegacyGlobals()

	if g and type(g.lpl_AllCleanups) == "table" then
		local listCopy = {}
		for _, fn in ipairs(g.lpl_AllCleanups) do
			if type(fn) == "function" and fn ~= UnloadAllVersions then
				table.insert(listCopy, fn)
			end
		end
		for _, fn in ipairs(listCopy) do pcall(fn) end
		table.clear(g.lpl_AllCleanups)
	end

	destroyHubGuis()

	if g then
		g.lpl_IsUnloaded = true
		g.lpl_ESPIsUnloaded = true
		g.lpl_ActiveSilentState = nil
		g.lpl_GetSilentTargetFn = nil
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
			if type(fn) == "function" then table.insert(oldList, fn) end
		end
		for _, fn in ipairs(oldList) do pcall(fn) end
		table.clear(g.lpl_AllCleanups)
	else
		g.lpl_AllCleanups = {}
	end
	cleanupLegacyGlobals()
	g.lpl_IsUnloaded = false
	g.lpl_ESPIsUnloaded = false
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

for _, p in ipairs(Players:GetPlayers()) do createESP(p) end
table.insert(Connections, Players.PlayerAdded:Connect(createESP))
table.insert(Connections, Players.PlayerRemoving:Connect(removeESP))

ConfigBox:AddButton({ Text = "Unload", Func = UnloadAllVersions })

RunService:BindToRenderStep("lpl_LinoriaCombatESP", Enum.RenderPriority.Camera.Value + 1, function()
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
		or (State.Blatant.BlatantFullMode and State.Blatant.BlatantFOV or State.SilentAim.FOVRadius)
	fovCircle.Position = center
	fovCircle.Radius = activeFov
	fovCircle.Color = State.SilentAim.FOVColor
	fovCircle.Visible = State.SilentAim.ShowFOV and (State.SilentAim.Enabled or State.Blatant.BlatantFullMode)

	local myChar = LocalPlayer.Character
	local myRoot = myChar and (myChar:FindFirstChild("HumanoidRootPart") or myChar:FindFirstChildWhichIsA("BasePart"))
	local closestSilentPart = nil
	local closestBlatantHead = nil
	local shortestSilent = State.SilentAim.FOVRadius
	local shortestBlatant = State.Blatant.BlatantFOV

	for _, plr in ipairs(Players:GetPlayers()) do
		if plr == LocalPlayer then continue end
		local e = ESP_Objects[plr]
		local char = plr.Character
		local root = char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso"))
		local head = char and (char:FindFirstChild("Head") or root)
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local alive = (root ~= nil) and (head ~= nil) and (not hum or hum.Health > 0)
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

		if alive then
			if State.SilentAim.Enabled and not (State.SilentAim.TeamCheck and mate) then
				local sPart = char:FindFirstChild(State.SilentAim.TargetPart) or head
				if sPart and IsVisible(cam.CFrame.Position, sPart, char) then
					local sp, onScreen = cam:WorldToViewportPoint(sPart.Position)
					if onScreen then
						local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
						if d < shortestSilent then
							shortestSilent = d
							closestSilentPart = sPart
						end
					end
				end
			end

			if State.Blatant.BlatantFullMode and not mate then
				if IsVisible(cam.CFrame.Position, head, char) then
					local sp, onScreen = cam:WorldToViewportPoint(head.Position)
					if onScreen then
						local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
						if d < shortestBlatant then
							shortestBlatant = d
							closestBlatantHead = head
						end
					end
				end
			end
		end
	end

	local cursorFree = (UserInputService.MouseBehavior == Enum.MouseBehavior.Default)
	local firing = UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)

	if closestBlatantHead and not cursorFree and State.Blatant.BlatantFullMode then
		cam.CFrame = CFrame.lookAt(cam.CFrame.Position, closestBlatantHead.Position)
	elseif closestSilentPart and not cursorFree and firing and State.SilentAim.Enabled then
		local chance = math.clamp(tonumber(State.SilentAim.HitChance) or 100, 0, 100)
		if math.random(1, 100) <= chance then
			local targetCF = CFrame.lookAt(cam.CFrame.Position, closestSilentPart.Position)
			cam.CFrame = cam.CFrame:Lerp(targetCF, 0.35)
		end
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

return {
	Unload = UnloadAllVersions,
	State = State,
}
