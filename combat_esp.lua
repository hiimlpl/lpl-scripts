-- ============================================================================
-- COMBAT ESP : lpl | Fearless Contract (Linoria UI + ESP + Silent + Blatant)
-- ============================================================================
local g = (type(getgenv) == "function") and getgenv() or nil
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")

local LocalPlayer = Players.LocalPlayer
local function GetCamera()
	return workspace.CurrentCamera
end

-- Nettoyage d'une éventuelle instance précédente sans toucher aux métatables
if g then
	g.lpl_IsUnloaded = true
	pcall(function()
		RunService:UnbindFromRenderStep("lpl_LinoriaCombatESP")
	end)
	if type(g.lpl_ActiveConnections) == "table" then
		for _, conn in ipairs(g.lpl_ActiveConnections) do
			pcall(function() conn:Disconnect() end)
		end
		table.clear(g.lpl_ActiveConnections)
	end
	if type(g.lpl_ActiveESPObjects) == "table" then
		for plr, entry in pairs(g.lpl_ActiveESPObjects) do
			if entry then
				pcall(function()
					if entry.Box then entry.Box.Visible = false; if entry.Box.Remove then entry.Box:Remove() end end
					if entry.Text then entry.Text.Visible = false; if entry.Text.Remove then entry.Text:Remove() end end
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

local function loadLinoria()
	local repo = "https://raw.githubusercontent.com/violin-suzutsuki/LinoriaLib/main/"
	local okLib, Library = pcall(function()
		return loadstring(game:HttpGet(repo .. "Library.lua"))()
	end)
	if not okLib or type(Library) ~= "table" or type(Library.CreateWindow) ~= "function" then
		return nil
	end
	pcall(function()
		local ThemeManager = loadstring(game:HttpGet(repo .. "addons/ThemeManager.lua"))()
		local SaveManager = loadstring(game:HttpGet(repo .. "addons/SaveManager.lua"))()
		if ThemeManager and SaveManager then
			ThemeManager:SetLibrary(Library)
			SaveManager:SetLibrary(Library)
		end
	end)
	return Library
end

local Library = loadLinoria()
if not Library then
	warn("[lpl | Fearless Contract] Impossible de charger Linoria.")
	return
end

local Window = Library:CreateWindow({
	Title = "lpl | Fearless Contract",
	Center = true,
	AutoShow = true,
	TabPadding = 8,
	MenuFadeTime = 0.2,
})

local Tabs = {
	Aimbot = Window:AddTab("Aimbot"),
	SilentAim = Window:AddTab("Silent Aim"),
	Blatant = Window:AddTab("Blatant"),
	ESP = Window:AddTab("ESP"),
	Server = Window:AddTab("Server"),
	Config = Window:AddTab("Config"),
}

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
}

local function notify(msg)
	pcall(function()
		if type(Library.Notify) == "function" then
			Library:Notify(tostring(msg), 2.5)
		end
	end)
end

-- Aimbot UI
local AimbotBox = Tabs.Aimbot:AddLeftGroupbox("Aimbot")
local AimbotEnabledToggle = AimbotBox:AddToggle("AimbotEnabled", {
	Text = "Enable Aimbot",
	Default = State.Aimbot.Enabled,
	Callback = function(v) State.Aimbot.Enabled = v end,
})
local AimbotShowFOVToggle = AimbotBox:AddToggle("AimbotShowFOV", {
	Text = "Show FOV",
	Default = State.Aimbot.ShowFOV,
	Callback = function(v) State.Aimbot.ShowFOV = v end,
})
local AimbotFOVSlider = AimbotBox:AddSlider("AimbotFOV", {
	Text = "FOV Radius",
	Default = State.Aimbot.FOVRadius,
	Min = 20, Max = 400, Rounding = 0,
	Callback = function(v) State.Aimbot.FOVRadius = v end,
})
local AimbotSmoothSlider = AimbotBox:AddSlider("AimbotSmooth", {
	Text = "Smoothness",
	Default = State.Aimbot.Smoothness,
	Min = 0.05, Max = 1, Rounding = 2,
	Callback = function(v) State.Aimbot.Smoothness = v end,
})
local AimbotTeamToggle = AimbotBox:AddToggle("AimbotTeamCheck", {
	Text = "Team Check",
	Default = State.Aimbot.TeamCheck,
	Callback = function(v) State.Aimbot.TeamCheck = v end,
})

-- Silent Aim UI
local SilentBox = Tabs.SilentAim:AddLeftGroupbox("Silent Aim")
local SilentEnabledToggle = SilentBox:AddToggle("SilentAimEnabled", {
	Text = "Enable Silent Aim",
	Default = State.SilentAim.Enabled,
	Callback = function(v) State.SilentAim.Enabled = v end,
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

-- Blatant UI (Wall Check sous Blatant)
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

-- ESP UI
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
			pcall(function()
				TeleportService:Teleport(game.PlaceId, LocalPlayer)
			end)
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
			local okGet, raw = pcall(function()
				return game:HttpGet(url)
			end)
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
			pcall(function()
				TeleportService:TeleportToPlaceInstance(placeId, chosenId, LocalPlayer)
			end)
		else
			notify("Aucun autre serveur trouvé, essai Rejoin...")
			pcall(function()
				TeleportService:Teleport(placeId, LocalPlayer)
			end)
		end
	end)
end

local ServerBox = Tabs.Server:AddLeftGroupbox("Server Actions")
ServerBox:AddButton({
	Text = "Server Hop",
	Func = serverHop,
})
ServerBox:AddButton({
	Text = "Rejoin",
	Func = rejoinServer,
})

-- Sync UI & Configs locales
local function syncUIWithState()
	pcall(function()
		if AimbotEnabledToggle and AimbotEnabledToggle.SetValue then AimbotEnabledToggle:SetValue(State.Aimbot.Enabled) end
		if AimbotShowFOVToggle and AimbotShowFOVToggle.SetValue then AimbotShowFOVToggle:SetValue(State.Aimbot.ShowFOV) end
		if AimbotFOVSlider and AimbotFOVSlider.SetValue then AimbotFOVSlider:SetValue(State.Aimbot.FOVRadius) end
		if AimbotSmoothSlider and AimbotSmoothSlider.SetValue then AimbotSmoothSlider:SetValue(State.Aimbot.Smoothness) end
		if AimbotTeamToggle and AimbotTeamToggle.SetValue then AimbotTeamToggle:SetValue(State.Aimbot.TeamCheck) end

		if SilentEnabledToggle and SilentEnabledToggle.SetValue then SilentEnabledToggle:SetValue(State.SilentAim.Enabled) end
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

local SelectedConfigName = getAutoloadName() or "default"
local ConfigBox = Tabs.Config:AddLeftGroupbox("Config")
local AutoloadLabel = ConfigBox:AddLabel("Autoload: none")

local function refreshAutoloadStatus()
	local autoCfg = getAutoloadName()
	pcall(function()
		AutoloadLabel:SetText("Autoload: " .. (autoCfg or "none"))
	end)
end

local ConfigDropdown

local function refreshDropdown(sel)
	local vals = listConfigs()
	local target = sel and sanitizeCfgName(sel) or SelectedConfigName
	pcall(function()
		if ConfigDropdown and ConfigDropdown.SetValues then
			ConfigDropdown:SetValues(vals)
		end
		if ConfigDropdown and ConfigDropdown.SetValue and target then
			ConfigDropdown:SetValue(target)
		end
	end)
	refreshAutoloadStatus()
end

ConfigBox:AddInput("ConfigNameInput", {
	Default = SelectedConfigName,
	Numeric = false,
	Finished = false,
	Text = "Config name",
	Tooltip = "Nom de la configuration",
	Placeholder = "default",
	Callback = function(txt)
		SelectedConfigName = sanitizeCfgName(txt)
	end,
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

-- Combat / Wall Check / ESP / FOV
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
	if g then g.lpl_IsUnloaded = true end
	State.Aimbot.Enabled = false
	State.Aimbot.ShowFOV = false
	State.SilentAim.Enabled = false
	State.Blatant.BlatantFullMode = false

	pcall(function() RunService:UnbindFromRenderStep("lpl_LinoriaCombatESP") end)
	for _, c in ipairs(Connections) do pcall(function() c:Disconnect() end) end
	table.clear(Connections)

	for plr in pairs(ESP_Objects) do removeESP(plr) end
	table.clear(ESP_Objects)

	destroyDrawingObj(fovCircle)
	fovCircle = nil

	if g then
		g.lpl_ActiveFOVCircle = nil
		g.lpl_ActiveESPObjects = nil
		g.lpl_ActiveConnections = nil
	end

	pcall(function()
		if type(Library.Unload) == "function" then
			Library:Unload()
		end
	end)
end

if g then
	g.UniversalCombatCleanup = UnloadScript
	g.lpl_FearlessCombatCleanup = UnloadScript
end

ConfigBox:AddButton({
	Text = "Unload",
	Func = UnloadScript,
})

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
		or (State.Blatant.BlatantFullMode and State.Blatant.BlatantFOV or State.Aimbot.FOVRadius)
	fovCircle.Position = center
	fovCircle.Radius = activeFov
	fovCircle.Color = State.Aimbot.FOVColor
	fovCircle.Visible = State.Aimbot.ShowFOV and (State.Aimbot.Enabled or State.SilentAim.Enabled or State.Blatant.BlatantFullMode)

	local myChar = LocalPlayer.Character
	local myRoot = myChar and myChar:FindFirstChild("HumanoidRootPart")
	local closestPart = nil
	local shortest = activeFov
	local partName = State.SilentAim.Enabled and State.SilentAim.TargetPart or "Head"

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

		local teamOk = not ((State.SilentAim.Enabled and State.SilentAim.TeamCheck and mate) or (State.Aimbot.TeamCheck and mate))
		local canAim = State.Blatant.BlatantFullMode or State.Aimbot.Enabled
		if canAim and alive and teamOk then
			local aimPart = char:FindFirstChild(partName) or head
			if aimPart and IsVisible(cam.CFrame.Position, aimPart, char) then
				local sp, onScreen = cam:WorldToViewportPoint(aimPart.Position)
				if onScreen then
					local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
					if d < shortest then
						shortest = d
						closestPart = aimPart
					end
				end
			end
		end
	end

	local cursorFree = (UserInputService.MouseBehavior == Enum.MouseBehavior.Default)
	if closestPart and not cursorFree and (State.Blatant.BlatantFullMode or (State.Aimbot.Enabled and UserInputService:IsKeyDown(State.Aimbot.HoldKey))) then
		local targetCF = CFrame.lookAt(cam.CFrame.Position, closestPart.Position)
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
