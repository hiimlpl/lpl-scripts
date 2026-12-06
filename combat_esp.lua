-- ============================================================================
-- ESP HUB : lpl | Fearless Contract (Wall Check + Team Check + Server Hop/Rejoin)
-- ============================================================================
local g = (type(getgenv) == "function") and getgenv() or nil
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")

local LocalPlayer = Players.LocalPlayer
local function GetCamera()
	return workspace.CurrentCamera
end

-- Nettoyage propre d'une instance précédente sans toucher aux métatables
if g then
	g.lpl_ESPIsUnloaded = true
	if type(g.lpl_ESPConnections) == "table" then
		for _, conn in ipairs(g.lpl_ESPConnections) do
			pcall(function() conn:Disconnect() end)
		end
		table.clear(g.lpl_ESPConnections)
	end
	if type(g.lpl_ESPObjects) == "table" then
		for plr, entry in pairs(g.lpl_ESPObjects) do
			if entry then
				pcall(function()
					if entry.Box then entry.Box.Visible = false; if entry.Box.Remove then entry.Box:Remove() end end
					if entry.Text then entry.Text.Visible = false; if entry.Text.Remove then entry.Text:Remove() end end
				end)
			end
			g.lpl_ESPObjects[plr] = nil
		end
	end
end

local isUnloaded = false
if g then g.lpl_ESPIsUnloaded = false end
local Connections = {}
if g then g.lpl_ESPConnections = Connections end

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
	SubTitle = "ESP Hub",
	TabWidth = 155,
	Size = UDim2.fromOffset(560, 420),
	Acrylic = false,
	Theme = "Dark",
	MinimizeKey = Enum.KeyCode.RightShift,
})

local Tabs = {
	ESP = Window:AddTab({ Title = "ESP", Icon = "" }),
	Server = Window:AddTab({ Title = "Server", Icon = "" }),
	Config = Window:AddTab({ Title = "Config", Icon = "" }),
}

local Options = Fluent.Options

local State = {
	ESP = {
		Enabled = true,
		ShowBoxes = true,
		ShowNames = true,
		ShowDistance = true,
		TeamCheck = true,
		WallCheck = true,
		VisibleColor = Color3.fromRGB(65, 255, 120),
		HiddenColor = Color3.fromRGB(255, 65, 65),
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

-- Logique Team Check & Wall Check
local function IsTeammate(player)
	if player == LocalPlayer then
		return true
	end
	if LocalPlayer.Team ~= nil and player.Team == LocalPlayer.Team then
		return true
	end
	if LocalPlayer.Team == nil and player.Team == nil then
		if not LocalPlayer.Neutral and not player.Neutral and LocalPlayer.TeamColor == player.TeamColor then
			return true
		end
	end
	return false
end

local function IsTargetVisible(originPos, targetPart, targetCharacter)
	if not State.ESP.WallCheck then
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

-- UI ESP
Tabs.ESP:AddToggle("ESPEnabled", {
	Title = "Enable ESP",
	Default = State.ESP.Enabled,
	Callback = function(v) State.ESP.Enabled = v end,
})
Tabs.ESP:AddToggle("ESPTeamCheck", {
	Title = "Team Check",
	Default = State.ESP.TeamCheck,
	Callback = function(v) State.ESP.TeamCheck = v end,
})
Tabs.ESP:AddToggle("ESPWallCheck", {
	Title = "Wall Check",
	Default = State.ESP.WallCheck,
	Callback = function(v) State.ESP.WallCheck = v end,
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

-- Server Hop & Rejoin
local function rejoinServer()
	notify("Rejoin en cours...")
	task.spawn(function()
		local ok, err = pcall(function()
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
			if err then
				notify("Erreur Rejoin : " .. tostring(err))
			end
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
			if not okGet or type(raw) ~= "string" then
				break
			end
			local okDec, data = pcall(HttpService.JSONDecode, HttpService, raw)
			if not okDec or type(data) ~= "table" or type(data.data) ~= "table" then
				break
			end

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

Tabs.Server:AddButton({
	Title = "Server Hop",
	Description = "Change vers un autre serveur public",
	Callback = serverHop,
	Func = serverHop,
})

Tabs.Server:AddButton({
	Title = "Rejoin",
	Description = "Reconnecte au serveur actuel",
	Callback = rejoinServer,
	Func = rejoinServer,
})

-- Sync UI & Configs locales
local function syncUIWithState()
	pcall(function()
		if Options.ESPEnabled then Options.ESPEnabled:SetValue(State.ESP.Enabled) end
		if Options.ESPTeamCheck then Options.ESPTeamCheck:SetValue(State.ESP.TeamCheck) end
		if Options.ESPWallCheck then Options.ESPWallCheck:SetValue(State.ESP.WallCheck) end
		if Options.ESPBoxes then Options.ESPBoxes:SetValue(State.ESP.ShowBoxes) end
		if Options.ESPNames then Options.ESPNames:SetValue(State.ESP.ShowNames) end
		if Options.ESPDistance then Options.ESPDistance:SetValue(State.ESP.ShowDistance) end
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

-- Objets ESP Drawing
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

local ESP_Objects = {}
if g then g.lpl_ESPObjects = ESP_Objects end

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

for _, p in ipairs(Players:GetPlayers()) do
	createESP(p)
end
table.insert(Connections, Players.PlayerAdded:Connect(createESP))
table.insert(Connections, Players.PlayerRemoving:Connect(removeESP))

local function UnloadScript()
	if isUnloaded then return end
	isUnloaded = true
	if g then g.lpl_ESPIsUnloaded = true end
	State.ESP.Enabled = false

	for _, c in ipairs(Connections) do
		pcall(function() c:Disconnect() end)
	end
	table.clear(Connections)

	for plr in pairs(ESP_Objects) do
		removeESP(plr)
	end
	table.clear(ESP_Objects)

	if g then
		g.lpl_ESPObjects = nil
		g.lpl_ESPConnections = nil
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
end

if g then
	g.lpl_ESPCleanup = UnloadScript
end

Tabs.Config:AddButton({
	Title = "Unload",
	Description = "Ferme l'UI et supprime l'ESP",
	Callback = UnloadScript,
	Func = UnloadScript,
})

-- Boucle ESP légère
table.insert(Connections, RunService.RenderStepped:Connect(function()
	if isUnloaded then return end

	local cam = GetCamera()
	if not cam then return end

	local myChar = LocalPlayer.Character
	local myRoot = myChar and myChar:FindFirstChild("HumanoidRootPart")
	local originPos = cam.CFrame.Position

	for _, plr in ipairs(Players:GetPlayers()) do
		if plr == LocalPlayer then continue end
		local e = ESP_Objects[plr]
		if not e then continue end

		local char = plr.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local head = char and char:FindFirstChild("Head")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local alive = root and head and hum and hum.Health > 0
		local mate = IsTeammate(plr)

		if State.ESP.Enabled and alive and not (State.ESP.TeamCheck and mate) then
			local visible = IsTargetVisible(originPos, head, char)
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
	end
	refreshDropdown(SelectedConfigName)
end)
