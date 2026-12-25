-- AI Empire Tycoon | made by lpl
-- Version 2.1 (UI Request Bids + RollB2BOffers fallback, balanced scoring, live option hints, config persistence)

local VERSION = "2.1"

local g = (type(getgenv) == "function") and getgenv() or nil

local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local VirtualUser = game:GetService("VirtualUser")

local LocalPlayer = Players.LocalPlayer
local FALLBACK_GUI_NAME = "AI_EmpireFallbackGui"

local ConfigPaths = {
	Root = "lpl_empire_configs",
	Profiles = "lpl_empire_configs/profiles",
	GlobalAutoload = "lpl_empire_configs/autoload_global.json",
	PlaceAutoload = "lpl_empire_configs/autoload_place.json",
}

local State = {
	version = VERSION,
	running = true,
	antiAfk = true,
	autoOpenUi = false,
	autoRoll = false,
	rollWhileActive = false,
	autoPick = false,
	interval = 8,
	durationWeight = 0.4,
	mode = "balanced",
	profileName = "default",
	selectedProfile = "default",
	lastReport = "",
	lastPickAt = 0,
	lastRollAt = 0,
	lastOpenAt = 0,
	failStreak = 0,
	readyAt = os.clock() + 1.2,
	connections = {},
	library = nil,
	window = nil,
	fallbackGui = nil,
	fallbackBox = nil,
}

local OPTION_HELP = {
	antiAfk = "Prevents idle disconnect while you stay AFK. Enabled by default.",
	autoOpenUi = "Opens the Contracts window when a free roll is ready. Never spends Robux.",
	autoRoll = "Uses Request Bids / RollButton first, then falls back to RollB2BOffers.",
	rollWhileActive = "Attempts a free roll during an active contract to prep the next one.",
	autoPick = "Loops Pick Best on the failsafe timer when no contract is active.",
	mode_balanced = "Balanced: blends profit/min with longer runs for 30m+ AFK gaps.",
	mode_rate = "Rate: prioritizes the highest payout per minute.",
	mode_total = "Total: prioritizes the largest raw contract reward.",
	bias = "0% = pure speed, 40% = balanced long/fast, 100% = strong long-run bias.",
	interval = "Seconds between automatic failsafe checks and pick retries.",
}

local function copyClipboard(text)
	local fn = setclipboard or toclipboard or (Clipboard and Clipboard.set)
	if type(fn) == "function" then
		return pcall(fn, tostring(text or ""))
	end
	return false
end

local function getUiRoot()
	local ok, hui = pcall(function() return gethui and gethui() end)
	if ok and typeof(hui) == "Instance" then return hui end
	local okCore = pcall(function() return CoreGui:GetChildren() end)
	if okCore then return CoreGui end
	return LocalPlayer and LocalPlayer:FindFirstChildOfClass("PlayerGui")
end

local function destroyPrevious()
	if g and type(g.AI_EmpireCleanup) == "function" then
		pcall(g.AI_EmpireCleanup)
		g.AI_EmpireCleanup = nil
	end

	local roots = { CoreGui }
	local pg = LocalPlayer and LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if pg then table.insert(roots, pg) end
	local hui = getUiRoot()
	if hui and not table.find(roots, hui) then table.insert(roots, hui) end

	for _, root in ipairs(roots) do
		for _, child in ipairs(root:GetChildren()) do
			if child:IsA("ScreenGui") or child:IsA("Folder") or child:IsA("Frame") then
				local n = string.lower(child.Name)
				if string.find(n, "aiempire", 1, true) or string.find(n, "b2bnight", 1, true) or string.find(n, "rayfield", 1, true) then
					pcall(function() child:Destroy() end)
				end
			end
		end
	end
end

destroyPrevious()

local function unload()
	if not State.running then return end
	State.running = false
	State.autoRoll = false
	State.rollWhileActive = false
	State.autoPick = false
	State.autoOpenUi = false
	State.antiAfk = false

	for _, conn in ipairs(State.connections) do
		pcall(function() conn:Disconnect() end)
	end
	table.clear(State.connections)

	if State.window and type(State.window.Destroy) == "function" then
		pcall(function() State.window:Destroy() end)
	end
	if State.library and type(State.library.Destroy) == "function" then
		pcall(function() State.library:Destroy() end)
	end
	if State.fallbackGui then
		pcall(function() State.fallbackGui:Destroy() end)
	end

	if g then
		g.AI_EmpireRunning = false
		g.AI_EmpireCleanup = nil
	end
end

if g then
	g.AI_EmpireCleanup = unload
	g.AI_EmpireRunning = true
	g.AI_EmpireVersion = VERSION
end

local function notify(msg)
	if State.library and type(State.library.Notify) == "function" then
		pcall(function()
			State.library:Notify({
				Title = "AI Empire Tycoon v" .. VERSION .. " | made by lpl",
				Content = tostring(msg),
				Duration = 3,
			})
		end)
	end
end

-- File persistence
local function hasFileIO()
	return typeof(writefile) == "function" and typeof(readfile) == "function" and typeof(isfile) == "function"
end

local function ensureDirs()
	if typeof(makefolder) == "function" and typeof(isfolder) == "function" then
		for _, dir in ipairs({ ConfigPaths.Root, ConfigPaths.Profiles }) do
			pcall(function()
				if not isfolder(dir) then makefolder(dir) end
			end)
		end
	end
end

local function sanitizeName(name)
	local clean = tostring(name or ""):gsub("^%s+", ""):gsub("%s+$", ""):gsub("[^%w_%-]", "_")
	return clean ~= "" and clean or "default"
end

local function getProfilePath(name)
	return ConfigPaths.Profiles .. "/" .. sanitizeName(name) .. ".json"
end

local function saveProfile(name, onlyIfNew)
	if not hasFileIO() then
		notify("File system API unavailable.")
		return false
	end
	ensureDirs()
	local target = sanitizeName(name)
	local path = getProfilePath(target)
	if onlyIfNew and isfile(path) then
		notify("Profile already exists: " .. target)
		return false
	end
	local payload = {
		version = VERSION,
		antiAfk = State.antiAfk,
		autoOpenUi = State.autoOpenUi,
		autoRoll = State.autoRoll,
		rollWhileActive = State.rollWhileActive,
		autoPick = State.autoPick,
		interval = State.interval,
		durationWeight = State.durationWeight,
		mode = State.mode,
	}
	local ok = pcall(function()
		writefile(path, HttpService:JSONEncode(payload))
	end)
	if ok then
		State.profileName = target
		State.selectedProfile = target
		notify("Saved profile: " .. target)
		return true
	end
	notify("Failed to save profile: " .. target)
	return false
end

local function loadProfile(name, silent)
	if not hasFileIO() then
		if not silent then notify("File system API unavailable.") end
		return false
	end
	local target = sanitizeName(name)
	local path = getProfilePath(target)
	if not isfile(path) then
		if not silent then notify("Profile not found: " .. target) end
		return false
	end
	local okRead, raw = pcall(readfile, path)
	if not okRead or type(raw) ~= "string" then return false end
	local okDec, data = pcall(HttpService.JSONDecode, HttpService, raw)
	if not okDec or type(data) ~= "table" then return false end

	if type(data.antiAfk) == "boolean" then State.antiAfk = data.antiAfk end
	if type(data.autoOpenUi) == "boolean" then State.autoOpenUi = data.autoOpenUi end
	if type(data.autoRoll) == "boolean" then State.autoRoll = data.autoRoll end
	if type(data.rollWhileActive) == "boolean" then State.rollWhileActive = data.rollWhileActive end
	if type(data.autoPick) == "boolean" then State.autoPick = data.autoPick end
	if tonumber(data.interval) then State.interval = math.clamp(tonumber(data.interval), 5, 20) end
	if tonumber(data.durationWeight) then State.durationWeight = math.clamp(tonumber(data.durationWeight), 0, 1) end
	if data.mode == "balanced" or data.mode == "rate" or data.mode == "total" then State.mode = data.mode end

	State.profileName = target
	State.selectedProfile = target
	if not silent then notify("Loaded profile: " .. target) end
	return true
end

local function setAutoload(filePath, label)
	if not hasFileIO() then return end
	ensureDirs()
	local target = sanitizeName(State.selectedProfile or State.profileName)
	saveProfile(target, false)
	pcall(function()
		writefile(filePath, HttpService:JSONEncode({ name = target }))
	end)
	notify("Autoload set (" .. label .. "): " .. target)
end

-- Anti-AFK
local function sendAntiAfk()
	if not State.running or not State.antiAfk then return end
	pcall(function()
		VirtualUser:CaptureController()
		VirtualUser:ClickButton2(Vector2.new())
	end)
end

if LocalPlayer then
	table.insert(State.connections, LocalPlayer.Idled:Connect(sendAntiAfk))
end

-- B2B Contracts automation
local Remotes = ReplicatedStorage:FindFirstChild("Shared")
	and ReplicatedStorage.Shared:FindFirstChild("Remotes")
local RF_Roll = Remotes and Remotes:FindFirstChild("RollB2BOffers")

local SUFFIX = { [""] = 1, K = 1e3, M = 1e6, B = 1e9, T = 1e12, QA = 1e15, QI = 1e18 }
local RARITY_BONUS = {
	["обычный"] = 1.0,
	["приоритетный"] = 1.06,
	["срочный"] = 0.96,
	["крупный"] = 1.05,
	["энтерпрайз"] = 1.10,
}

local function normalizeText(value)
	return string.gsub(tostring(value or ""), "\194\160", " ")
end

local function parseScaled(text)
	local clean = string.upper(normalizeText(text))
	local num, suf = string.match(clean, "([0-9]+%.?[0-9]*)%s*(QA|QI|[KMBT])?")
	if not num then return 0 end
	return (tonumber(num) or 0) * (SUFFIX[suf or ""] or 1)
end

local function parseMinutes(text)
	local low = string.lower(normalizeText(text))
	local h = tonumber(string.match(low, "(%d+)%s*h"))
	local m = tonumber(string.match(low, "(%d+)%s*m"))
	if not h and not m then return nil end
	return (h or 0) * 60 + (m or 0)
end

local function parseClockSeconds(text)
	local h, m, s = string.match(tostring(text or ""), "(%d+):(%d+):(%d+)")
	if not h then return nil end
	return tonumber(h) * 3600 + tonumber(m) * 60 + tonumber(s)
end

local function getContractsModal()
	local pg = LocalPlayer and LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if not pg then return nil, nil end
	local hud = pg:FindFirstChild("MainHUD")
	local safe = hud and hud:FindFirstChild("SafeAreaFrame")
	local modal = safe and safe:FindFirstChild("ContractsModal")
	if not modal then
		modal = pg:FindFirstChild("ContractsModal", true)
	end
	return modal, hud
end

local function isModalOpen(modal)
	if not modal then return false end
	local cur = modal
	while cur and cur ~= LocalPlayer do
		if cur:IsA("ScreenGui") and not cur.Enabled then return false end
		if cur:IsA("GuiObject") and not cur.Visible then return false end
		cur = cur.Parent
	end
	return true
end

local function getListArea()
	local modal = select(1, getContractsModal())
	return modal
		and modal:FindFirstChild("Window")
		and modal.Window:FindFirstChild("Body")
		and modal.Window.Body:FindFirstChild("Layout")
		and modal.Window.Body.Layout:FindFirstChild("ListArea")
end

local function clickButton(btn)
	if not btn or not btn:IsA("GuiButton") then return false end
	local fired = false
	if type(firesignal) == "function" then
		fired = pcall(function() firesignal(btn.MouseButton1Down) end) or fired
		fired = pcall(function() firesignal(btn.MouseButton1Click) end) or fired
		fired = pcall(function() firesignal(btn.Activated) end) or fired
	end
	if not fired and type(getconnections) == "function" then
		for _, sigName in ipairs({ "MouseButton1Click", "Activated" }) do
			local ok, conns = pcall(getconnections, btn[sigName])
			if ok and type(conns) == "table" then
				for _, conn in ipairs(conns) do
					if conn.Function then
						pcall(conn.Function)
						fired = true
					end
				end
			end
		end
	end
	return fired
end

local function isPaidRerollButton(btn)
	if not btn then return true end
	local nameLow = string.lower(btn.Name)
	if string.find(nameLow, "reroll", 1, true) or string.find(nameLow, "robux", 1, true) then
		return true
	end
	local txt = btn:IsA("TextButton") and string.lower(normalizeText(btn.Text)) or ""
	if string.find(txt, "reroll", 1, true) or string.find(txt, "r$", 1, true) or string.find(txt, "robux", 1, true) then
		return true
	end
	local variant = string.lower(tostring(btn:GetAttribute("Variant") or ""))
	if string.find(variant, "paid", 1, true) or string.find(variant, "robux", 1, true) then
		return true
	end
	return false
end

local function findFreeRollButton(listArea)
	local modal = select(1, getContractsModal())
	local roots = {}
	if listArea then table.insert(roots, listArea) end
	if modal and not table.find(roots, modal) then table.insert(roots, modal) end

	for _, root in ipairs(roots) do
		for _, desc in ipairs(root:GetDescendants()) do
			if desc:IsA("GuiButton") and not isPaidRerollButton(desc) then
				local n = string.lower(desc.Name)
				local txt = desc:IsA("TextButton") and string.lower(normalizeText(desc.Text)) or ""
				local isFreeRoll = n == "rollbutton"
					or string.find(txt, "request bids", 1, true)
					or string.find(txt, "free roll", 1, true)
				if isFreeRoll then
					return desc
				end
			end
		end
	end
	return nil
end

local function findContractsOpenButton(hud)
	local pg = LocalPlayer and LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local roots = {}
	if hud then table.insert(roots, hud) end
	if pg and not table.find(roots, pg) then table.insert(roots, pg) end

	for _, root in ipairs(roots) do
		for _, desc in ipairs(root:GetDescendants()) do
			if desc:IsA("GuiButton") then
				if desc.Name == "AcceptButton" or desc.Name == "RollButton" then
					continue
				end
				local n = string.lower(desc.Name)
				local txt = desc:IsA("TextButton") and string.lower(normalizeText(desc.Text)) or ""
				local isToggle = string.find(n, "contract", 1, true)
					or string.find(n, "b2b", 1, true)
					or string.find(txt, "contracts", 1, true)
					or string.find(txt, "контракт", 1, true)
				if isToggle and not string.find(n, "close", 1, true) then
					return desc
				end
			end
		end
	end
	return nil
end

local function openContractsUi()
	if os.clock() - State.lastOpenAt < 4 then return false end
	State.lastOpenAt = os.clock()

	local modal, hud = getContractsModal()
	if not modal then return false end
	if isModalOpen(modal) then return true end

	local btn = findContractsOpenButton(hud)
	if btn and clickButton(btn) then
		task.wait(0.25)
		if isModalOpen(modal) then return true end
	end

	pcall(function()
		local cur = modal
		while cur and cur:IsA("GuiObject") do
			cur.Visible = true
			cur = cur.Parent
		end
		if cur and cur:IsA("ScreenGui") then
			cur.Enabled = true
		end
	end)
	return isModalOpen(modal)
end

local function computeScore(reward, runMin, dueMin, needTps, capacity, rarityMult)
	local rate = (reward > 0 and runMin > 0) and (reward / runMin) or 0
	local score = 0

	if State.mode == "total" then
		score = reward
	elseif State.mode == "rate" then
		score = rate
	else
		local safeMin = math.max(runMin, 1)
		local durationFactor = (safeMin / 30) ^ State.durationWeight
		score = (rate > 0 and rate or reward) * durationFactor
	end

	score *= rarityMult
	if capacity > 0 and needTps > capacity then score *= 0.1 end
	if dueMin and runMin > 0 and runMin > dueMin then score *= 0.2 end
	return score, rate
end

local function evaluateOffers()
	local modal = select(1, getContractsModal())
	local listArea = getListArea()
	local modalVisible = isModalOpen(modal)
	local lines = { "=== AI EMPIRE B2B REPORT v" .. VERSION .. " (" .. State.mode .. ") ===" }

	if not modal then
		table.insert(lines, "ContractsModal not found.")
		return table.concat(lines, "\n"), {}, false, false, false, nil
	end

	local summary = listArea and listArea:FindFirstChild("Top") and listArea.Top:FindFirstChild("Summary")
	local metrics = summary and summary:FindFirstChild("Metrics")
	local capVal = metrics and metrics:FindFirstChild("Capacity") and metrics.Capacity:FindFirstChild("Value")
	local capacity = capVal and parseScaled(capVal.Text) or 0

	local timerVal = metrics and metrics:FindFirstChild("RollTimer") and metrics.RollTimer:FindFirstChild("Value")
	local timerSec = timerVal and parseClockSeconds(timerVal.Text)

	local rollBtn = findFreeRollButton(listArea)
	local rollVariant = ""
	local btnDisabled = false
	if rollBtn then
		pcall(function() rollVariant = tostring(rollBtn:GetAttribute("Variant") or "") end)
		if rollBtn:IsA("GuiObject") and not rollBtn.Active then btnDisabled = true end
		if string.lower(rollVariant) == "disabled" then btnDisabled = true end
	end

	local canFreeRoll = (rollBtn ~= nil and not btnDisabled)
		or (timerSec ~= nil and timerSec <= 0)

	local activeContract = listArea and listArea:FindFirstChild("ActiveContract")
	local hasActive = (activeContract and activeContract.Visible)
		or (modal:FindFirstChild("Cancel contract", true) ~= nil)

	local offersFolder = listArea and listArea:FindFirstChild("Offers")
	local ranked = {}

	if offersFolder then
		for _, card in ipairs(offersFolder:GetChildren()) do
			if card:IsA("GuiObject") then
				local titleLbl = card:FindFirstChild("Title", true)
				local rewardLbl = card:FindFirstChild("Reward", true)
				local reqLbl = card:FindFirstChild("RequiredTps", true)
				local estLbl = card:FindFirstChild("Estimate", true)
				local acceptBtn = card:FindFirstChild("AcceptButton", true)

				local title = titleLbl and normalizeText(titleLbl.Text) or card.Name
				local reward = rewardLbl and parseScaled(rewardLbl.Text) or 0
				local reqText = reqLbl and string.lower(normalizeText(reqLbl.Text)) or ""
				local needTps = reqLbl and parseScaled(reqLbl.Text) or 0
				local dueMin = parseMinutes(string.match(reqText, "срок%s*([0-9hm%s]+)") or string.match(reqText, "due%s*([0-9hm%s]+)") or "")
				local runMin = estLbl and parseMinutes(estLbl.Text) or 0

				local rarityMult = 1.0
				for _, desc in ipairs(card:GetDescendants()) do
					if desc:IsA("TextLabel") and desc.Name == "Label" then
						local bonus = RARITY_BONUS[string.lower(normalizeText(desc.Text))]
						if bonus then rarityMult = math.max(rarityMult, bonus) end
					end
				end

				local score, rate = computeScore(reward, runMin, dueMin, needTps, capacity, rarityMult)

				table.insert(ranked, {
					name = card.Name,
					title = title,
					reward = reward,
					runMin = runMin,
					rate = rate,
					score = score,
					acceptBtn = acceptBtn,
				})
			end
		end
	end

	table.sort(ranked, function(a, b)
		if a.score ~= b.score then return a.score > b.score end
		return a.name < b.name
	end)

	table.insert(lines, string.format(
		"v%s | UI=%s | Active=%s | Timer=%ss | FreeRoll=%s | Offers=%d | Every=%ds",
		VERSION, tostring(modalVisible), tostring(hasActive), tostring(timerSec or -1), tostring(canFreeRoll), #ranked, State.interval
	))
	for i, item in ipairs(ranked) do
		table.insert(lines, string.format(
			"#%d %s (%s) | %dm | reward=%.3e | rate=%.3e/m | score=%.3e",
			i, item.name, item.title, item.runMin, item.reward, item.rate, item.score
		))
	end

	return table.concat(lines, "\n"), ranked, canFreeRoll, hasActive, modalVisible, rollBtn
end

local function pickBest(ranked)
	for _, cand in ipairs(ranked) do
		if cand.acceptBtn and clickButton(cand.acceptBtn) then
			return true, "PICK OK: " .. cand.name .. " (" .. cand.title .. ")"
		end
	end
	return false, "AcceptButton not available"
end

local function tryFreeRoll(rollBtn)
	local minGap = math.max(5, State.interval)
	if os.clock() - State.lastRollAt < minGap then return false end
	State.lastRollAt = os.clock()

	-- 1) UI free roll button first (Request Bids / RollButton)
	if rollBtn and not isPaidRerollButton(rollBtn) and clickButton(rollBtn) then
		return true
	end

	-- 2) Fallback remote if UI click is unavailable
	if RF_Roll and RF_Roll:IsA("RemoteFunction") then
		local ok = pcall(function() RF_Roll:InvokeServer() end)
		return ok
	end
	return false
end

local function loadRayfield()
	local ok, lib = pcall(function()
		return loadstring(game:HttpGet("https://sirius.menu/rayfield"))()
	end)
	if ok and type(lib) == "table" and type(lib.CreateWindow) == "function" then
		return lib
	end
	return nil
end

local helpLabel = nil
local function showOptionHelp(key, toast)
	local text = OPTION_HELP[key]
	if not text then return end
	if helpLabel then
		pcall(function()
			if type(helpLabel.Set) == "function" then
				helpLabel:Set(text)
			else
				helpLabel.Text = text
			end
		end)
	end
	if toast and os.clock() >= State.readyAt then
		notify(text)
	end
end

local lib = loadRayfield()
if lib then
	State.library = lib
	local win = lib:CreateWindow({
		Name = "AI Empire Tycoon v" .. VERSION .. " | made by lpl",
		LoadingTitle = "AI Empire Tycoon v" .. VERSION,
		LoadingSubtitle = "made by lpl",
		ConfigurationSaving = { Enabled = false },
		KeySystem = false,
	})
	State.window = win

	local mainTab = win:CreateTab("Contracts", 4483362458)
	helpLabel = mainTab:CreateLabel(OPTION_HELP.mode_balanced)

	mainTab:CreateToggle({
		Name = "Anti-AFK",
		CurrentValue = true,
		Callback = function(v)
			State.antiAfk = v
			showOptionHelp("antiAfk", false)
		end,
	})
	mainTab:CreateToggle({
		Name = "Auto-Open Contracts UI",
		CurrentValue = false,
		Callback = function(v)
			State.autoOpenUi = v
			showOptionHelp("autoOpenUi", false)
		end,
	})
	mainTab:CreateToggle({
		Name = "Roll Free Bids When Ready",
		CurrentValue = false,
		Callback = function(v)
			State.autoRoll = v
			showOptionHelp("autoRoll", false)
		end,
	})
	mainTab:CreateToggle({
		Name = "Roll While Active (30m+)",
		CurrentValue = false,
		Callback = function(v)
			State.rollWhileActive = v
			showOptionHelp("rollWhileActive", false)
		end,
	})
	mainTab:CreateToggle({
		Name = "Auto-Pick Best (Failsafe)",
		CurrentValue = false,
		Callback = function(v)
			State.autoPick = v
			showOptionHelp("autoPick", false)
		end,
	})
	mainTab:CreateDropdown({
		Name = "Scoring Mode",
		Options = { "balanced", "rate", "total" },
		CurrentOption = { "balanced" },
		Callback = function(opt)
			local val = type(opt) == "table" and opt[1] or opt
			if val == "balanced" or val == "rate" or val == "total" then
				State.mode = val
				showOptionHelp("mode_" .. val, true)
			end
		end,
	})
	mainTab:CreateSlider({
		Name = "Long Contract Bias",
		Range = { 0, 100 },
		Increment = 5,
		Suffix = "%",
		CurrentValue = 40,
		Callback = function(v)
			State.durationWeight = (tonumber(v) or 40) / 100
			showOptionHelp("bias", false)
		end,
	})
	mainTab:CreateSlider({
		Name = "Failsafe Interval",
		Range = { 5, 20 },
		Increment = 1,
		Suffix = "s",
		CurrentValue = 8,
		Callback = function(v)
			State.interval = v
			showOptionHelp("interval", false)
		end,
	})
	mainTab:CreateButton({
		Name = "Open Contracts Now",
		Callback = function()
			local opened = openContractsUi()
			notify(opened and "Contracts UI opened." or "Could not open Contracts UI.")
		end,
	})
	mainTab:CreateButton({
		Name = "Pick Best Now",
		Callback = function()
			local rep, ranked, _, hasActive = evaluateOffers()
			State.lastReport = rep
			if hasActive then
				notify("A contract is already active.")
				return
			end
			local ok, info = pickBest(ranked)
			copyClipboard(rep .. "\n" .. info)
			notify(info)
		end,
	})
	mainTab:CreateButton({
		Name = "Copy Report",
		Callback = function()
			local rep = evaluateOffers()
			State.lastReport = rep
			local ok = copyClipboard(rep)
			notify(ok and "Report copied." or "Clipboard unavailable.")
		end,
	})

	local cfgTab = win:CreateTab("Config", 4483362458)
	cfgTab:CreateInput({
		Name = "Profile Name",
		PlaceholderText = "default",
		RemoveTextAfterFocusLost = false,
		Callback = function(txt)
			State.profileName = sanitizeName(txt)
			State.selectedProfile = State.profileName
		end,
	})
	cfgTab:CreateButton({
		Name = "Save Profile",
		Callback = function() saveProfile(State.profileName, false) end,
	})
	cfgTab:CreateButton({
		Name = "Load Profile",
		Callback = function() loadProfile(State.selectedProfile, false) end,
	})
	cfgTab:CreateButton({
		Name = "Set Autoload Global",
		Callback = function() setAutoload(ConfigPaths.GlobalAutoload, "Global") end,
	})
	cfgTab:CreateButton({
		Name = "Set Autoload Place",
		Callback = function() setAutoload(ConfigPaths.PlaceAutoload, "Place") end,
	})
	cfgTab:CreateButton({
		Name = "Unload Script",
		Callback = unload,
	})

	local creditsTab = win:CreateTab("Credits", 4483362458)
	creditsTab:CreateLabel("AI Empire Tycoon v" .. VERSION .. " | made by lpl")
	creditsTab:CreateLabel("Scoring: balanced (profit/min + long contract bias)")
	creditsTab:CreateLabel("Roll: UI Request Bids + RollB2BOffers fallback")
	creditsTab:CreateLabel("UI: Rayfield with native fallback")
else
	local gui = Instance.new("ScreenGui")
	gui.Name = FALLBACK_GUI_NAME
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 999999
	gui.Parent = getUiRoot()
	State.fallbackGui = gui

	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromOffset(500, 210)
	frame.Position = UDim2.new(0.5, -250, 0.5, -105)
	frame.BackgroundColor3 = Color3.fromRGB(20, 22, 28)
	frame.Active = true
	frame.Draggable = true
	frame.Parent = gui
	Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 8)

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -60, 0, 30)
	title.Position = UDim2.fromOffset(12, 6)
	title.BackgroundTransparency = 1
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextColor3 = Color3.new(1, 1, 1)
	title.Font = Enum.Font.GothamBold
	title.TextSize = 12
	title.Text = "AI Empire Tycoon v" .. VERSION .. " | made by lpl"
	title.Parent = frame

	local closeBtn = Instance.new("TextButton")
	closeBtn.Size = UDim2.fromOffset(30, 24)
	closeBtn.Position = UDim2.new(1, -40, 0, 9)
	closeBtn.BackgroundColor3 = Color3.fromRGB(165, 42, 42)
	closeBtn.TextColor3 = Color3.new(1, 1, 1)
	closeBtn.Text = "X"
	closeBtn.Parent = frame
	closeBtn.MouseButton1Click:Connect(unload)

	local box = Instance.new("TextBox")
	box.Size = UDim2.new(1, -24, 1, -50)
	box.Position = UDim2.fromOffset(12, 40)
	box.BackgroundColor3 = Color3.fromRGB(12, 14, 18)
	box.TextColor3 = Color3.new(1, 1, 1)
	box.Font = Enum.Font.Code
	box.TextSize = 10
	box.MultiLine = true
	box.TextEditable = false
	box.Parent = frame
	State.fallbackBox = box
end

if g and type(g.AI_EmpireAutoload) == "string" and g.AI_EmpireAutoload ~= "" then
	loadProfile(g.AI_EmpireAutoload, true)
end

notify("Loaded v" .. VERSION)

local lastAfkTick = os.clock()

task.spawn(function()
	while State.running do
		if State.antiAfk and (os.clock() - lastAfkTick >= 240) then
			lastAfkTick = os.clock()
			sendAntiAfk()
		end

		local rep, ranked, canFreeRoll, hasActive, modalVisible, rollBtn = evaluateOffers()
		State.lastReport = rep
		if State.fallbackBox then State.fallbackBox.Text = rep end

		if canFreeRoll and State.autoRoll and (not hasActive or State.rollWhileActive) then
			if tryFreeRoll(rollBtn) then
				task.wait(0.8)
				rep, ranked, canFreeRoll, hasActive, modalVisible, rollBtn = evaluateOffers()
			end
		end

		if not hasActive then
			if canFreeRoll and State.autoOpenUi and not modalVisible then
				openContractsUi()
				task.wait(0.35)
				rep, ranked, canFreeRoll, hasActive = evaluateOffers()
			end

			if State.autoPick and #ranked > 0 and (os.clock() - State.lastPickAt >= State.interval) then
				State.lastPickAt = os.clock()
				local ok, info = pickBest(ranked)
				if ok then
					State.failStreak = 0
					copyClipboard(rep .. "\n" .. info)
				else
					State.failStreak += 1
				end
			end
		end

		if State.failStreak >= 12 then
			State.autoRoll = false
			State.autoPick = false
			copyClipboard(rep .. "\nSTOPPED: 12 consecutive failures.")
			notify("Stopped after 12 consecutive failures. Report copied.")
			State.failStreak = 0
		end

		task.wait(math.max(2, math.floor(State.interval / 2)))
	end
end)
