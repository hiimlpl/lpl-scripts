-- B2B Night AFK (Rayfield + fallback UI, cleanup auto, clipboard)
-- Auto Roll gratuit + Hook UUID RollB2BOffers + Smart Pick + Accept UUID/UI + Anti-AFK

local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VirtualUser = game:GetService("VirtualUser")

local ENV_KEY = "__B2B_NIGHT_RAYFIELD__"
local FALLBACK_NAME = "B2BNightFallbackGui"

local function getEnv()
	return (getgenv and getgenv()) or shared
end

local function copyClip(txt)
	local fn = setclipboard or toclipboard or (Clipboard and Clipboard.set)
	if type(fn) == "function" then
		return pcall(fn, txt)
	end
	return false
end

local function getUiParent()
	local ok, g = pcall(function() return gethui and gethui() end)
	if ok and typeof(g) == "Instance" then return g end
	local okCore = pcall(function() return CoreGui:GetChildren() end)
	if okCore then return CoreGui end
	local lp = Players.LocalPlayer
	return lp and lp:FindFirstChildOfClass("PlayerGui")
end

local function cleanup()
	local env = getEnv()
	if env and env[ENV_KEY] then
		local st = env[ENV_KEY]
		st.running = false
		st.autoRoll = false
		st.autoAccept = false
		st.antiAfk = false
		for _, c in ipairs(st.conns or {}) do
			pcall(function() c:Disconnect() end)
		end
		if st.win and st.win.Destroy then pcall(function() st.win:Destroy() end) end
		if st.lib and st.lib.Destroy then pcall(function() st.lib:Destroy() end) end
		if st.fallback then pcall(function() st.fallback:Destroy() end) end
		env[ENV_KEY] = nil
	end
	local lp = Players.LocalPlayer
	local pg = lp and lp:FindFirstChildOfClass("PlayerGui")
	for _, parent in ipairs({CoreGui, pg}) do
		if parent then
			local old = parent:FindFirstChild(FALLBACK_NAME)
			if old then pcall(function() old:Destroy() end) end
		end
	end
end

cleanup()

local state = {
	running = true,
	autoRoll = true,
	autoAccept = true,
	antiAfk = true,
	mode = "rate", -- "rate" (Reward/min) ou "total" (Reward)
	conns = {},
	lib = nil,
	win = nil,
	fallback = nil,
	fallbackBox = nil,
	lastReport = "",
	lastAcceptedKey = nil,
	failStreak = 0,
	lastRollAt = 0,
	capturedUuids = {},
	capturedQueue = {},
}
local env = getEnv()
if env then env[ENV_KEY] = state end

local lp = Players.LocalPlayer
if lp then
	table.insert(state.conns, lp.Idled:Connect(function()
		if not state.running or not state.antiAfk then return end
		pcall(function()
			VirtualUser:CaptureController()
			VirtualUser:ClickButton2(Vector2.new())
		end)
	end))
end

local Remotes = ReplicatedStorage:FindFirstChild("Shared")
	and ReplicatedStorage.Shared:FindFirstChild("Remotes")
local RF_Roll = Remotes and Remotes:FindFirstChild("RollB2BOffers")
local RF_Accept = Remotes and Remotes:FindFirstChild("AcceptB2BOffer")

local UUID_PAT = "%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x"
local SUFFIX = { [""] = 1, K = 1e3, M = 1e6, B = 1e9, T = 1e12, QA = 1e15, QI = 1e18 }

local function parseScaled(str)
	if type(str) ~= "string" then return 0 end
	local clean = string.gsub(str, "\194\160", " ")
	local num, suf = string.match(string.upper(clean), "([0-9]+%.?[0-9]*)%s*(QA|QI|[KMBT])?")
	if not num then return 0 end
	return (tonumber(num) or 0) * (SUFFIX[suf or ""] or 1)
end

local function parseMinutes(str)
	if type(str) ~= "string" then return nil end
	local h = tonumber(string.match(str, "(%d+)%s*h"))
	local m = tonumber(string.match(str, "(%d+)%s*m"))
	if not h and not m then return nil end
	return (h or 0) * 60 + (m or 0)
end

local function parseClockSec(str)
	local h, m, s = string.match(tostring(str or ""), "(%d+):(%d+):(%d+)")
	if not h then return nil end
	return tonumber(h) * 3600 + tonumber(m) * 60 + tonumber(s)
end

local function recordUuid(id)
	local m = string.match(tostring(id or ""), UUID_PAT)
	if not m or state.capturedUuids[m] then return end
	state.capturedUuids[m] = true
	table.insert(state.capturedQueue, m)
	if #state.capturedQueue > 30 then
		local old = table.remove(state.capturedQueue, 1)
		state.capturedUuids[old] = nil
	end
end

local function harvestUuids(val, depth, seen)
	depth = depth or 0
	seen = seen or {}
	if depth > 4 then return end
	if type(val) == "string" then
		recordUuid(val)
		return
	end
	if type(val) ~= "table" or seen[val] then return end
	seen[val] = true
	for k, v in pairs(val) do
		recordUuid(k)
		harvestUuids(v, depth + 1, seen)
	end
end

local function extractUuidFromCard(card)
	local ok, attrs = pcall(function() return card:GetAttributes() end)
	if ok and type(attrs) == "table" then
		for _, v in pairs(attrs) do
			local m = string.match(tostring(v or ""), UUID_PAT)
			if m then return m end
		end
	end
	for _, d in ipairs(card:GetDescendants()) do
		if d:IsA("ValueBase") then
			local m = string.match(tostring(d.Value or ""), UUID_PAT)
			if m then return m end
		end
		local okD, aD = pcall(function() return d:GetAttributes() end)
		if okD and type(aD) == "table" then
			for _, v in pairs(aD) do
				local m = string.match(tostring(v or ""), UUID_PAT)
				if m then return m end
			end
		end
	end
	return string.match(card.Name, UUID_PAT)
end

-- Hook léger sur RollB2BOffers pour récupérer les UUID renvoyés par le serveur
if RF_Roll and RF_Roll:IsA("RemoteFunction") and type(hookfunction) == "function" then
	local oldInvoke
	oldInvoke = hookfunction(RF_Roll.InvokeServer, function(self, ...)
		local res = { oldInvoke(self, ...) }
		if state.running and self == RF_Roll then
			pcall(function() harvestUuids(res, 0) end)
		end
		return unpack(res)
	end)
end

local function getListArea()
	local pg = lp and lp:FindFirstChildOfClass("PlayerGui")
	local modal = pg
		and pg:FindFirstChild("MainHUD")
		and pg.MainHUD:FindFirstChild("SafeAreaFrame")
		and pg.MainHUD.SafeAreaFrame:FindFirstChild("ContractsModal")
	return modal
		and modal:FindFirstChild("Window")
		and modal.Window:FindFirstChild("Body")
		and modal.Window.Body:FindFirstChild("Layout")
		and modal.Window.Body.Layout:FindFirstChild("ListArea")
end

local RARITY_BONUS = {
	["обычный"] = 1.0,
	["приоритетный"] = 1.07,
	["срочный"] = 0.95,
	["крупный"] = 1.06,
	["энтерпрайз"] = 1.11,
}

local function evalOffers()
	local listArea = getListArea()
	local lines = { "=== B2B NIGHT SMART PICK (" .. state.mode .. ") ===" }
	if not listArea then
		table.insert(lines, "ContractsModal fermé/introuvable.")
		return table.concat(lines, "\n"), {}, false, false
	end

	local top = listArea:FindFirstChild("Top")
	local summary = top and top:FindFirstChild("Summary")
	local metrics = summary and summary:FindFirstChild("Metrics")

	local capVal = metrics and metrics:FindFirstChild("Capacity") and metrics.Capacity:FindFirstChild("Value")
	local capacity = capVal and parseScaled(capVal.Text) or 0

	local timerVal = metrics and metrics:FindFirstChild("RollTimer") and metrics.RollTimer:FindFirstChild("Value")
	local timerSec = timerVal and parseClockSec(timerVal.Text)

	local rollBtn = summary and summary:FindFirstChild("Buttons") and summary.Buttons:FindFirstChild("RollButton")
	local rollVariant = ""
	if rollBtn then
		pcall(function() rollVariant = tostring(rollBtn:GetAttribute("Variant") or "") end)
	end
	local canFreeRoll = (timerSec ~= nil and timerSec <= 0) or (string.lower(rollVariant) ~= "disabled" and timerSec == nil)

	local activeContract = listArea:FindFirstChild("ActiveContract")
	local hasActive = activeContract and activeContract.Visible or false

	local offersFolder = listArea:FindFirstChild("Offers")
	local ranked = {}

	if offersFolder then
		for _, card in ipairs(offersFolder:GetChildren()) do
			if card:IsA("GuiObject") then
				local reward, needTps = 0, 0
				local dueMin, runMin = nil, nil
				local rarityMult = 1.0
				local acceptBtn = nil
				local uuid = extractUuidFromCard(card)

				for _, d in ipairs(card:GetDescendants()) do
					if d:IsA("GuiButton") then
						local tl = string.lower(d.Name .. " " .. (d:IsA("TextButton") and d.Text or ""))
						if string.find(tl, "accept", 1, true) or string.find(tl, "принять", 1, true) or not acceptBtn then
							acceptBtn = d
						end
					elseif d:IsA("TextLabel") and d.Text ~= "" then
						local t = string.gsub(d.Text, "\194\160", " ")
						local low = string.lower(t)
						if RARITY_BONUS[low] then
							rarityMult = math.max(rarityMult, RARITY_BONUS[low])
						end
						if string.find(t, "%$") then
							reward = math.max(reward, parseScaled(t))
						elseif string.find(string.upper(t), "TPS", 1, true) then
							needTps = math.max(needTps, parseScaled(t))
							local dp = string.match(low, "срок%s*([0-9hm%s]+)") or string.match(low, "due%s*([0-9hm%s]+)")
							if dp then dueMin = parseMinutes(dp) end
						elseif string.find(low, "время", 1, true) or string.find(low, "run time", 1, true) then
							runMin = parseMinutes(t)
						end
					end
				end

				local fitsCap = (capacity <= 0) or (needTps <= capacity)
				local fitsDue = (not dueMin) or (not runMin) or (runMin <= dueMin)
				local rate = (reward > 0 and runMin and runMin > 0) and (reward / runMin) or 0
				local score = ((state.mode == "rate") and rate or reward) * rarityMult
				if not fitsCap then score = score * 0.1 end
				if not fitsDue then score = score * 0.2 end

				table.insert(ranked, {
					name = card.Name,
					uuid = uuid,
					reward = reward,
					rate = rate,
					score = score,
					fitsCap = fitsCap,
					fitsDue = fitsDue,
					acceptBtn = acceptBtn,
				})
			end
		end
	end

	table.sort(ranked, function(a, b) return a.score > b.score end)
	table.insert(lines, string.format("Active=%s | Timer=%ss | FreeRoll=%s | UUIDs=%d | Offers=%d",
		tostring(hasActive), tostring(timerSec or -1), tostring(canFreeRoll), #state.capturedQueue, #ranked))
	for i, r in ipairs(ranked) do
		table.insert(lines, string.format("#%d %s | uuid=%s | reward=%.2e | rate=%.2e/m | score=%.2e",
			i, r.name, tostring(r.uuid or "NONE"), r.reward, r.rate, r.score))
	end

	return table.concat(lines, "\n"), ranked, canFreeRoll, hasActive
end

local function tryAcceptRanked(ranked)
	for _, cand in ipairs(ranked) do
		local id = cand.uuid or state.capturedQueue[#state.capturedQueue]
		if id and id ~= "" and RF_Accept and RF_Accept:IsA("RemoteFunction") then
			local ok, res = pcall(function() return RF_Accept:InvokeServer(id) end)
			if ok and res ~= false then
				return true, "UUID OK (" .. cand.name .. "): " .. id
			end
		end
		if cand.acceptBtn and type(firesignal) == "function" then
			pcall(function() firesignal(cand.acceptBtn.MouseButton1Click) end)
			pcall(function() firesignal(cand.acceptBtn.Activated) end)
			return true, "UI firesignal: " .. cand.name
		end
	end
	return false, "Aucun accept validé"
end

local function tryFreeRoll()
	if os.clock() - state.lastRollAt < 10 then return false, "cooldown" end
	state.lastRollAt = os.clock()
	if RF_Roll and RF_Roll:IsA("RemoteFunction") then
		local ok, res = pcall(function() return RF_Roll:InvokeServer() end)
		if ok then harvestUuids(res, 0) end
		return ok, tostring(res)
	end
	return false, "RollB2BOffers KO"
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

local function notify(msg)
	if state.lib and state.lib.Notify then
		pcall(function() state.lib:Notify({ Title = "B2B Night AFK", Content = msg, Duration = 3 }) end)
	end
end

local lib = loadRayfield()
if lib then
	state.lib = lib
	local win = lib:CreateWindow({
		Name = "B2B Night AFK",
		LoadingTitle = "Smart Pick + Auto Roll",
		LoadingSubtitle = "Cleanup + Clipboard",
		ConfigurationSaving = { Enabled = false },
		KeySystem = false,
	})
	state.win = win

	local tab = win:CreateTab("Night AFK", 4483362458)
	tab:CreateToggle({
		Name = "Auto Roll Bids (gratuit)",
		CurrentValue = true,
		Callback = function(v) state.autoRoll = v end,
	})
	tab:CreateToggle({
		Name = "Smart Auto-Accept",
		CurrentValue = true,
		Callback = function(v) state.autoAccept = v end,
	})
	tab:CreateToggle({
		Name = "Anti-AFK léger",
		CurrentValue = true,
		Callback = function(v) state.antiAfk = v end,
	})
	tab:CreateDropdown({
		Name = "Critère Smart Pick",
		Options = { "rate", "total" },
		CurrentOption = { "rate" },
		Callback = function(opt)
			local val = type(opt) == "table" and opt[1] or opt
			if val == "total" or val == "rate" then state.mode = val end
		end,
	})
	tab:CreateButton({
		Name = "Scan & Copier Rapport",
		Callback = function()
			local rep = evalOffers()
			state.lastReport = rep
			local ok = copyClip(rep)
			notify(ok and "Rapport copié." or "Clipboard KO.")
		end,
	})
	tab:CreateButton({
		Name = "Fermer & Détruire",
		Callback = cleanup,
	})
else
	local gui = Instance.new("ScreenGui")
	gui.Name = FALLBACK_NAME
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 999999
	gui.Parent = getUiParent()
	state.fallback = gui

	local f = Instance.new("Frame")
	f.Size = UDim2.fromOffset(460, 180)
	f.Position = UDim2.new(0.5, -230, 0.5, -90)
	f.BackgroundColor3 = Color3.fromRGB(20, 22, 28)
	f.Active = true
	f.Draggable = true
	f.Parent = gui
	Instance.new("UICorner", f).CornerRadius = UDim.new(0, 8)

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -120, 0, 32)
	lbl.Position = UDim2.fromOffset(10, 6)
	lbl.BackgroundTransparency = 1
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.TextColor3 = Color3.new(1, 1, 1)
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 11
	lbl.Text = "Fallback Night AFK (Rayfield KO)"
	lbl.Parent = f

	local bClose = Instance.new("TextButton")
	bClose.Size = UDim2.fromOffset(32, 26)
	bClose.Position = UDim2.new(1, -42, 0, 8)
	bClose.BackgroundColor3 = Color3.fromRGB(165, 42, 42)
	bClose.TextColor3 = Color3.new(1, 1, 1)
	bClose.Text = "X"
	bClose.Parent = f
	bClose.MouseButton1Click:Connect(cleanup)

	local box = Instance.new("TextBox")
	box.Size = UDim2.new(1, -20, 1, -52)
	box.Position = UDim2.fromOffset(10, 44)
	box.BackgroundColor3 = Color3.fromRGB(12, 14, 18)
	box.TextColor3 = Color3.fromRGB(215, 225, 240)
	box.Font = Enum.Font.Code
	box.TextSize = 10
	box.MultiLine = true
	box.TextEditable = false
	box.Parent = f
	state.fallbackBox = box
end

task.spawn(function()
	while state.running do
		local rep, ranked, canFreeRoll, hasActive = evalOffers()
		state.lastReport = rep
		if state.fallbackBox then state.fallbackBox.Text = rep end

		if state.autoRoll and canFreeRoll and not hasActive then
			local ok = tryFreeRoll()
			state.failStreak = ok and 0 or (state.failStreak + 1)
			task.wait(0.8)
			rep, ranked = evalOffers()
		end

		local best = ranked[1]
		if state.autoAccept and best and not hasActive then
			local key = tostring(best.uuid or best.name) .. "_" .. tostring(best.reward)
			if key ~= state.lastAcceptedKey then
				local ok, info = tryAcceptRanked(ranked)
				if ok then
					state.lastAcceptedKey = key
					state.failStreak = 0
					copyClip(rep .. "\nACCEPTED: " .. info)
				else
					state.failStreak += 1
				end
			end
		end

		if state.failStreak >= 10 then
			state.autoRoll = false
			state.autoAccept = false
			copyClip(rep .. "\nSTOPPED: 10 erreurs consécutives.")
			notify("Night AFK coupé (10 erreurs). Rapport copié.")
			state.failStreak = 0
		end

		task.wait(6)
	end
end)
