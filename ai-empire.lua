-- AI Empire Tycoon | made by lpl
-- Version 2.16 (Contracts failsafe reopen, Tech <-> Apex ~10s loop, Apex max all, keep rolling & Consortium guard)

local VERSION = "2.16"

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
	autoOpenUi = true,
	autoRoll = true,
	rollWhileActive = true,
	autoPick = true,
	pausePickOnConsortium = true,
	cancelB2BOnConsortium = true,
	smartConsortiumCalc = true,
	autoApexResearch = true,
	techApexLoop = true,
	interval = 8,
	mode = "rate",
	profileName = "default",
	selectedProfile = "default",
	lastReport = "",
	lastDecision = "init",
	lastApexStatus = "idle",
	lastApexAt = 0,
	apexFailUntil = {},
	lastTechLoopAt = 0,
	techLoopTab = "apex", -- alternates "tree" / "apex" every ~10s
	lastPickAt = 0,
	lastRollAt = 0,
	lastOpenAt = 0,
	lastClosedSeenAt = 0,
	lastRefreshAt = 0,
	lastCancelAt = 0,
	lastConsortiumEventAt = 0,
	consortiumAcceptedEvent = false,
	wasActiveContract = false,
	emptyOfferStreak = 0,
	failStreak = 0,
	connections = {},
	library = nil,
	window = nil,
	fallbackGui = nil,
	fallbackBox = nil,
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
	State.cancelB2BOnConsortium = false
	State.autoApexResearch = false
	State.techApexLoop = false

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
		pausePickOnConsortium = State.pausePickOnConsortium,
		cancelB2BOnConsortium = State.cancelB2BOnConsortium,
		smartConsortiumCalc = State.smartConsortiumCalc,
		autoApexResearch = State.autoApexResearch,
		techApexLoop = State.techApexLoop,
		interval = State.interval,
		mode = "rate",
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
	if type(data.pausePickOnConsortium) == "boolean" then State.pausePickOnConsortium = data.pausePickOnConsortium end
	if type(data.cancelB2BOnConsortium) == "boolean" then State.cancelB2BOnConsortium = data.cancelB2BOnConsortium end
	if type(data.smartConsortiumCalc) == "boolean" then State.smartConsortiumCalc = data.smartConsortiumCalc end
	if type(data.autoApexResearch) == "boolean" then State.autoApexResearch = data.autoApexResearch end
	if type(data.techApexLoop) == "boolean" then State.techApexLoop = data.techApexLoop end
	if tonumber(data.interval) then State.interval = math.clamp(tonumber(data.interval), 5, 20) end
	State.mode = "rate"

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

-- Remotes
local Remotes = ReplicatedStorage:FindFirstChild("Shared")
	and ReplicatedStorage.Shared:FindFirstChild("Remotes")
local RF_Roll = Remotes and Remotes:FindFirstChild("RollB2BOffers")
local RF_RefreshBoard = Remotes and Remotes:FindFirstChild("RefreshB2BBoard")
local RF_StartTech = Remotes and Remotes:FindFirstChild("StartTechResearch")
local RE_ConsortiumUpdated = Remotes and Remotes:FindFirstChild("ConsortiumUpdated")
local R_CancelActiveB2B = Remotes and Remotes:FindFirstChild("CancelActiveB2B")
local R_CancelB2BContract = Remotes and Remotes:FindFirstChild("CancelB2BContract")

if RE_ConsortiumUpdated and RE_ConsortiumUpdated:IsA("RemoteEvent") then
	table.insert(State.connections, RE_ConsortiumUpdated.OnClientEvent:Connect(function(...)
		if not State.running then return end
		State.lastConsortiumEventAt = os.clock()
		local payload = select(1, ...)
		if type(payload) == "table" then
			local status = string.lower(tostring(payload.status or payload.state or payload.action or ""))
			if status == "ended" or status == "completed" or status == "expired" or status == "cleared" or status == "empty" then
				State.consortiumAcceptedEvent = false
			elseif payload.accepted == true or payload.contributing == true or status == "active" or status == "working" then
				State.consortiumAcceptedEvent = true
			end
		end
	end))
end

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

-- Tech <-> Apex ~10s loop
local function cycleTechAndApex()
	if not State.techApexLoop or not State.autoApexResearch then return end
	if os.clock() - State.lastTechLoopAt < 10 then return end
	State.lastTechLoopAt = os.clock()

	local pg = LocalPlayer and LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local hud = pg and pg:FindFirstChild("MainHUD")
	local body = hud and hud:FindFirstChild("SafeAreaFrame") and hud.SafeAreaFrame:FindFirstChild("Body")
	local sidebar = body and body:FindFirstChild("LeftSidebar")
	local techBtn = sidebar and sidebar:FindFirstChild("Tech")
	local drawer = body and body:FindFirstChild("DrawerPanel")
	local contentTech = drawer and drawer:FindFirstChild("Content_Tech")

	if techBtn and (not contentTech or not contentTech.Visible) then
		clickButton(techBtn)
		task.wait(0.25)
		contentTech = drawer and drawer:FindFirstChild("Content_Tech")
	end

	if not contentTech then return end

	local header = contentTech:FindFirstChild("Header")
	local tabs = header and header:FindFirstChild("SegmentedTabs")
	local tabTree = tabs and tabs:FindFirstChild("Tab_tree")
	local tabApex = tabs and (tabs:FindFirstChild("Tab_apex") or tabs:FindFirstChild("Tab_Apex"))

	if State.techLoopTab == "apex" then
		if tabApex then clickButton(tabApex) end
		State.techLoopTab = "tree"
	else
		if tabTree then clickButton(tabTree) end
		State.techLoopTab = "apex"
	end
end

-- Auto Apex Research: max everything across all branches & levels
local APEX_BRANCH_PRIO = { compute = 1, subs = 2, grid = 3, cooling = 4, xp = 5 }

local function isNodeDoneOrBusy(node)
	local statusLbl = node:FindFirstChild("Status")
	local st = statusLbl and statusLbl:IsA("TextLabel") and string.lower(normalizeText(statusLbl.Text)) or ""
	if string.match(st, "%d+:%d+") then
		return true
	end
	if string.find(st, "max", 1, true)
		or string.find(st, "done", 1, true)
		or string.find(st, "owned", 1, true)
		or string.find(st, "unlocked", 1, true)
		or string.find(st, "completed", 1, true)
		or string.find(st, "100%%", 1, false) then
		return true
	end
	local attrState = string.lower(tostring(node:GetAttribute("State") or node:GetAttribute("Status") or ""))
	if attrState == "owned" or attrState == "unlocked" or attrState == "completed" or attrState == "max" then
		return true
	end
	return false
end

local function tryApexResearch()
	if not State.autoApexResearch or not RF_StartTech or not RF_StartTech:IsA("RemoteFunction") then
		return
	end
	if os.clock() - State.lastApexAt < 12 then return end
	State.lastApexAt = os.clock()

	cycleTechAndApex()

	local pg = LocalPlayer and LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local apexTree = pg and pg:FindFirstChild("ApexTree", true)
	local stage = apexTree and apexTree:FindFirstChild("Stage", true)
	if not stage then
		State.lastApexStatus = "stage_not_found"
		return
	end

	local now = os.clock()
	local queue = {}

	for _, child in ipairs(stage:GetChildren()) do
		local branch, lvlStr = string.match(child.Name, "^Node_apex:([%w_]+):(%d+)$")
		if branch and lvlStr and not isNodeDoneOrBusy(child) then
			local techId = "apex:" .. branch .. ":" .. lvlStr
			if not State.apexFailUntil[techId] or now >= State.apexFailUntil[techId] then
				table.insert(queue, {
					techId = techId,
					branch = branch,
					level = tonumber(lvlStr) or 999,
					prio = APEX_BRANCH_PRIO[branch] or 99,
				})
			end
		end
	end

	if #queue == 0 then
		State.lastApexStatus = "maxed_or_cooldown"
		return
	end

	table.sort(queue, function(a, b)
		if a.prio ~= b.prio then return a.prio < b.prio end
		return a.level < b.level
	end)

	local started = 0
	for _, cand in ipairs(queue) do
		local ok, res = pcall(function()
			return RF_StartTech:InvokeServer({ techId = cand.techId })
		end)
		if ok and res ~= false then
			started += 1
		else
			State.apexFailUntil[cand.techId] = os.clock() + 30
		end
		task.wait(0.15)
	end

	State.lastApexStatus = string.format("started:%d/%d", started, #queue)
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

local function parseConsortiumMetrics()
	local pg = LocalPlayer and LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local info = {
		active = false,
		queuedOnly = false,
		reason = "none",
		queueCount = 0,
		treasuryReward = 0,
		workPer1M = 0,
		taxPct = 0,
		totalTokens = 0,
		doneTokens = 0,
		contribRate = 0,
		slaLeftSec = nil,
	}

	if pg then
		for _, desc in ipairs(pg:GetDescendants()) do
			if desc:IsA("TextLabel") then
				local txt = normalizeText(desc.Text)
				local low = string.lower(txt)

				if desc.Name == "Summary" then
					local qCount = tonumber(string.match(low, "queue:%s*(%d+)"))
					if qCount then
						info.queueCount = qCount
						if qCount == 0 then
							State.consortiumAcceptedEvent = false
						end
					end
				end

				if string.find(low, "your contracts (queue):%s*empty", 1, true) then
					info.queuedOnly = false
					State.consortiumAcceptedEvent = false
				elseif string.find(low, "your contracts (queue)", 1, true) then
					info.queuedOnly = true
				end

				local earn1M, tax = string.match(low, "you earn while working:%s*%$?([0-9%.]+%s*[kmbqtа-я]*).-tax%s*([0-9%.]+)%%")
				if earn1M then
					info.workPer1M = parseScaled(earn1M)
					info.taxPct = tonumber(tax) or 0
				end

				local treasury = string.match(low, "to your treasury on completion:%s*%$?([0-9%.]+%s*[kmbqtа-я]*)")
				if treasury then
					info.treasuryReward = parseScaled(treasury)
				end

				local doneTok, totTok = string.match(low, "([0-9%.]+%s*[kmbqt]?)%s*/%s*([0-9%.]+%s*[kmbqt]?)%s*tokens")
				if doneTok and totTok then
					info.doneTokens = parseScaled(doneTok)
					info.totalTokens = parseScaled(totTok)
				end

				local contrib = string.match(low, "contribution speed:%s*yours%s*([0-9%.]+%s*[kmbqt]?)/s")
				if contrib then
					info.contribRate = parseScaled(contrib)
				end

				local slaClock = string.match(low, "sla.-(%d+:%d+:%d+)")
				if slaClock then
					info.slaLeftSec = parseClockSeconds(slaClock)
				end

				if string.find(low, "accepted", 1, true) and (string.find(low, "consortium", 1, true) or string.find(low, "queue", 1, true)) then
					info.active = true
					info.reason = "accepted_text"
				end
			end
		end
	end

	if info.contribRate > 0 then
		info.active = true
		info.reason = "contrib>0"
	elseif info.doneTokens > 0 and info.queueCount > 0 then
		info.active = true
		info.reason = "progress>0"
	elseif State.consortiumAcceptedEvent and (os.clock() - State.lastConsortiumEventAt < 90) and info.queueCount > 0 then
		info.active = true
		info.reason = "event_accepted"
	elseif info.queuedOnly or info.queueCount > 0 then
		info.reason = "queued_not_accepted"
	end

	local remTokens = math.max(0, info.totalTokens - info.doneTokens)
	local workGain = (remTokens / 1e6) * info.workPer1M * (1 - (info.taxPct / 100))
	info.estGain = info.treasuryReward + workGain
	info.remTokens = remTokens
	info.estFinishSec = (info.contribRate > 0 and remTokens > 0) and (remTokens / info.contribRate) or nil
	return info
end

local function getListArea()
	local modal = select(1, getContractsModal())
	return modal
		and modal:FindFirstChild("Window")
		and modal.Window:FindFirstChild("Body")
		and modal.Window.Body:FindFirstChild("Layout")
		and modal.Window.Body.Layout:FindFirstChild("ListArea")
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

local function findCancelB2BButton(modal)
	if not modal then return nil end
	for _, desc in ipairs(modal:GetDescendants()) do
		if desc:IsA("TextButton") then
			local txt = string.lower(normalizeText(desc.Text))
			if txt == "cancel contract" or string.find(txt, "cancel contract", 1, true) then
				return desc
			end
		end
	end
	return nil
end

local function cancelActiveB2B(modal)
	if os.clock() - State.lastCancelAt < 15 then return false end
	State.lastCancelAt = os.clock()

	local btn = findCancelB2BButton(modal)
	if btn and clickButton(btn) then
		return true
	end

	for _, remote in ipairs({ R_CancelActiveB2B, R_CancelB2BContract }) do
		if remote then
			local ok = false
			if remote:IsA("RemoteFunction") then
				ok = pcall(function() remote:InvokeServer() end)
			elseif remote:IsA("RemoteEvent") then
				ok = pcall(function() remote:FireServer() end)
			end
			if ok then return true end
		end
	end
	return false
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

local function openContractsUi(force)
	local cooldown = force and 0.8 or 3
	if os.clock() - State.lastOpenAt < cooldown then return false end
	State.lastOpenAt = os.clock()

	local modal, hud = getContractsModal()
	if not modal then return false end
	if isModalOpen(modal) and not force then return true end

	local btn = findContractsOpenButton(hud)
	if btn and clickButton(btn) then
		task.wait(0.35)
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

local function refreshBoardFallback()
	if os.clock() - State.lastRefreshAt < 5 then return false end
	State.lastRefreshAt = os.clock()
	if RF_RefreshBoard and RF_RefreshBoard:IsA("RemoteFunction") then
		local ok = pcall(function() RF_RefreshBoard:InvokeServer() end)
		return ok
	end
	return false
end

local function computeScore(reward, runMin, dueMin, needTps, capacity, rarityMult)
	local rate = (reward > 0 and runMin > 0) and (reward / runMin) or 0
	local score = rate * rarityMult
	if capacity > 0 and needTps > capacity then score *= 0.1 end
	if dueMin and runMin > 0 and runMin > dueMin then score *= 0.2 end
	return score, rate
end

local function shouldCancelForConsortium(consortium, ranked, timerSec, canFreeRoll)
	if not consortium.active then return false, "not_accepted" end
	if not State.smartConsortiumCalc then return true, "calc_off_force_cancel" end

	local bestB2BRate = (ranked[1] and ranked[1].rate) or 0
	local bestB2BRunMin = (ranked[1] and ranked[1].runMin) or 30
	local b2bEstValue = bestB2BRate * bestB2BRunMin

	local rollReadySoon = canFreeRoll or (timerSec ~= nil and timerSec <= 15)
	local finishSec = consortium.estFinishSec
	local consortiumTooShort = (finishSec ~= nil and finishSec > 0 and finishSec <= 45)

	if consortiumTooShort and not rollReadySoon then
		return false, string.format("skip_short_%.0fs", finishSec)
	end

	if consortium.estGain and consortium.estGain > 0 then
		local rollBonus = rollReadySoon and 1.25 or 0.85
		local effectiveConsortium = consortium.estGain * rollBonus
		if b2bEstValue > 0 and effectiveConsortium < (b2bEstValue * 0.9) then
			return false, string.format("skip_b2b_better_%.2e<%.2e", effectiveConsortium, b2bEstValue)
		end
	end

	if rollReadySoon or (finishSec == nil) or finishSec > 45 then
		return true, string.format("cancel_ok_rollReady=%s", tostring(rollReadySoon))
	end

	return false, "hold_b2b"
end

local function evaluateOffers()
	local modal = select(1, getContractsModal())
	local listArea = getListArea()
	local modalVisible = isModalOpen(modal)
	local consortium = parseConsortiumMetrics()
	local lines = { "=== AI EMPIRE B2B REPORT v" .. VERSION .. " (rate) ===" }

	if not modal then
		table.insert(lines, "ContractsModal not found.")
		return table.concat(lines, "\n"), {}, false, false, false, nil, consortium, nil, false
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
		or (findCancelB2BButton(modal) ~= nil)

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

	local doCancel, calcReason = shouldCancelForConsortium(consortium, ranked, timerSec, canFreeRoll)
	State.lastDecision = calcReason

	table.insert(lines, string.format(
		"v%s | UI=%s | Active=%s | ConsortiumAccepted=%s (%s) | Apex=%s (%s) | Roll=%ss (%s) | Calc=%s | Offers=%d",
		VERSION, tostring(modalVisible), tostring(hasActive), tostring(consortium.active), tostring(consortium.reason),
		State.lastApexStatus, State.techLoopTab, tostring(timerSec or -1), tostring(canFreeRoll), calcReason, #ranked
	))
	for i, item in ipairs(ranked) do
		table.insert(lines, string.format(
			"#%d %s (%s) | %dm | reward=%.3e | rate=%.3e/m | score=%.3e",
			i, item.name, item.title, item.runMin, item.reward, item.rate, item.score
		))
	end

	return table.concat(lines, "\n"), ranked, canFreeRoll, hasActive, modalVisible, rollBtn, consortium, modal, doCancel
end

local function pickBest(ranked)
	for _, cand in ipairs(ranked) do
		if cand.acceptBtn and cand.acceptBtn.Active and clickButton(cand.acceptBtn) then
			return true, "PICK OK: " .. cand.name .. " (" .. cand.title .. ")"
		end
	end
	return false, "AcceptButton not available"
end

local function tryFreeRoll(rollBtn)
	local minGap = math.max(5, State.interval)
	if os.clock() - State.lastRollAt < minGap then return false end
	State.lastRollAt = os.clock()

	if rollBtn and not isPaidRerollButton(rollBtn) and clickButton(rollBtn) then
		return true
	end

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
	mainTab:CreateLabel("Mode: rate (fixed) | Failsafe + Tech/Apex 10s loop")

	mainTab:CreateToggle({ Name = "Anti-AFK", CurrentValue = true, Callback = function(v) State.antiAfk = v end })
	mainTab:CreateToggle({ Name = "Auto-Open Contracts UI", CurrentValue = true, Callback = function(v) State.autoOpenUi = v end })
	mainTab:CreateToggle({ Name = "Roll Free Bids When Ready", CurrentValue = true, Callback = function(v) State.autoRoll = v end })
	mainTab:CreateToggle({ Name = "Roll While Active (30m+)", CurrentValue = true, Callback = function(v) State.rollWhileActive = v end })
	mainTab:CreateToggle({ Name = "Auto-Pick Best", CurrentValue = true, Callback = function(v) State.autoPick = v end })
	mainTab:CreateToggle({ Name = "Pause Pick On Consortium", CurrentValue = true, Callback = function(v) State.pausePickOnConsortium = v end })
	mainTab:CreateToggle({ Name = "Cancel B2B On Consortium", CurrentValue = true, Callback = function(v) State.cancelB2BOnConsortium = v end })
	mainTab:CreateToggle({ Name = "Smart Consortium Calc", CurrentValue = true, Callback = function(v) State.smartConsortiumCalc = v end })
	mainTab:CreateToggle({ Name = "Auto Apex Research", CurrentValue = true, Callback = function(v) State.autoApexResearch = v end })
	mainTab:CreateToggle({ Name = "Tech <-> Apex Loop (10s)", CurrentValue = true, Callback = function(v) State.techApexLoop = v end })
	mainTab:CreateSlider({ Name = "Interval", Range = { 5, 20 }, Increment = 1, Suffix = "s", CurrentValue = 8, Callback = function(v) State.interval = v end })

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
	cfgTab:CreateButton({ Name = "Save Profile", Callback = function() saveProfile(State.profileName, false) end })
	cfgTab:CreateButton({ Name = "Load Profile", Callback = function() loadProfile(State.selectedProfile, false) end })
	cfgTab:CreateButton({ Name = "Set Autoload Global", Callback = function() setAutoload(ConfigPaths.GlobalAutoload, "Global") end })
	cfgTab:CreateButton({ Name = "Set Autoload Place", Callback = function() setAutoload(ConfigPaths.PlaceAutoload, "Place") end })
	cfgTab:CreateButton({ Name = "Unload Script", Callback = unload })

	local creditsTab = win:CreateTab("Credits", 4483362458)
	creditsTab:CreateLabel("AI Empire Tycoon v" .. VERSION .. " | made by lpl")
	creditsTab:CreateLabel("Contracts failsafe + Tech/Apex 10s loop")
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

		tryApexResearch()

		local rep, ranked, canFreeRoll, hasActive, modalVisible, rollBtn, consortium, modal, doCancel = evaluateOffers()
		State.lastReport = rep
		if State.fallbackBox then State.fallbackBox.Text = rep end

		if not modalVisible then
			if State.lastClosedSeenAt == 0 then
				State.lastClosedSeenAt = os.clock()
			elseif State.autoOpenUi and not hasActive and (os.clock() - State.lastClosedSeenAt >= 12) then
				State.lastOpenAt = 0
				openContractsUi(true)
				refreshBoardFallback()
				State.lastClosedSeenAt = os.clock()
			end
		else
			State.lastClosedSeenAt = 0
		end

		if State.wasActiveContract and not hasActive and State.autoOpenUi then
			State.lastOpenAt = 0
			openContractsUi(true)
			refreshBoardFallback()
			task.wait(0.6)
			rep, ranked, canFreeRoll, hasActive, modalVisible, rollBtn, consortium, modal, doCancel = evaluateOffers()
		end
		State.wasActiveContract = hasActive

		if consortium.active and hasActive and State.cancelB2BOnConsortium and doCancel then
			if cancelActiveB2B(modal) then
				task.wait(0.8)
				rep, ranked, canFreeRoll, hasActive, modalVisible, rollBtn, consortium, modal, doCancel = evaluateOffers()
			end
		end

		if canFreeRoll and State.autoRoll and (not hasActive or State.rollWhileActive) then
			if tryFreeRoll(rollBtn) then
				task.wait(0.8)
				rep, ranked, canFreeRoll, hasActive, modalVisible, rollBtn, consortium, modal, doCancel = evaluateOffers()
			end
		end

		local blockPickForConsortium = State.pausePickOnConsortium and consortium.active
		if not hasActive and not blockPickForConsortium then
			if State.autoOpenUi and (#ranked == 0 or not modalVisible) then
				openContractsUi(#ranked == 0)
				if #ranked == 0 then
					refreshBoardFallback()
				end
				task.wait(0.45)
				rep, ranked, canFreeRoll, hasActive = evaluateOffers()
			end

			if State.autoPick and #ranked > 0 and (os.clock() - State.lastPickAt >= State.interval) then
				State.lastPickAt = os.clock()
				local ok, info = pickBest(ranked)
				if ok then
					State.failStreak = 0
					State.emptyOfferStreak = 0
					copyClipboard(rep .. "\n" .. info)
				else
					State.failStreak += 1
				end
			elseif #ranked == 0 then
				State.emptyOfferStreak += 1
				if State.emptyOfferStreak >= 5 then
					State.lastOpenAt = 0
					openContractsUi(true)
					refreshBoardFallback()
					State.emptyOfferStreak = 0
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
