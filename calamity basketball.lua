local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local VirtualInputManager = pcall(function() return game:GetService("VirtualInputManager") end) and game:GetService("VirtualInputManager") or nil

local env = (type(getgenv) == "function" and getgenv()) or _G

-- Close/unload any previous script instance before starting a new one
if env.HoopsReleaseCleanup then
	pcall(env.HoopsReleaseCleanup)
	env.HoopsReleaseCleanup = nil
end

local repo = "https://raw.githubusercontent.com/violin-suzutsuki/LinoriaLib/main/"
local Library = loadstring(game:HttpGet(repo .. "Library.lua"))()

local connections = {}
local active = true
local shotToken = 0
local armedForShot = false
local shotPressCount = 0

local ankleBusy = false
local lastAnkleTime = 0
local ankleCooldown = 3.0 -- 1 move per 3 seconds
local forcedDir = 0 -- -1 = left (A), 1 = right (D), 0 = none
local forcedSprint = false

local shotOffset = 0.01358220004010946
local shotFlag = 0
local defaultTarget = Vector3.new(-2.5349843502044678, 9.078751564025879, -3.118518352508545)
local defaultAccuracy = 0.7740176045056439

local function trackConn(conn)
	table.insert(connections, conn)
	return conn
end

local function sendKey(keyCode, down)
	local sent = false
	if VirtualInputManager then
		pcall(function()
			VirtualInputManager:SendKeyEvent(down, keyCode, false, game)
			sent = true
		end)
	end
	if not sent then
		if down and type(keypress) == "function" then
			pcall(keypress, keyCode)
		elseif (not down) and type(keyrelease) == "function" then
			pcall(keyrelease, keyCode)
		end
	end
end

local function tapKey(keyCode, hold)
	sendKey(keyCode, true)
	task.delay(hold or 0.05, function()
		sendKey(keyCode, false)
	end)
end

local function cleanup()
	active = false
	shotToken += 1
	armedForShot = false
	ankleBusy = false
	forcedDir = 0
	forcedSprint = false

	sendKey(Enum.KeyCode.A, false)
	sendKey(Enum.KeyCode.D, false)
	sendKey(Enum.KeyCode.LeftShift, false)

	for _, conn in ipairs(connections) do
		pcall(function()
			conn:Disconnect()
		end)
	end
	table.clear(connections)

	pcall(function()
		Library:Unload()
	end)
end

env.HoopsReleaseCleanup = cleanup

local function getHoopsRemote()
	local titan = ReplicatedStorage:FindFirstChild("Titan")
	local remotes = titan and titan:FindFirstChild("Remotes")
	return remotes and remotes:FindFirstChild("Hoops")
end

local function nowTimestamp()
	local ok, t = pcall(function()
		return workspace:GetServerTimeNow()
	end)
	return (ok and t) or os.clock()
end

local function fireRelease(sourceKey)
	local remote = getHoopsRemote()
	if not remote then
		return false, "Hoops remote not found"
	end

	local ok, err = pcall(function()
		remote:FireServer(
			"release",
			shotOffset,
			shotFlag,
			defaultTarget,
			nowTimestamp(),
			defaultAccuracy
		)
	end)

	if not ok then
		return false, tostring(err)
	end
	return true, "Released on your " .. (sourceKey or "E/Space")
end

local function getClosestDefender(maxRange)
	local lp = Players.LocalPlayer
	local char = lp and lp.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root then
		return nil, nil
	end

	local bestRoot, bestDist = nil, maxRange
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= lp and plr.Character then
			local oRoot = plr.Character:FindFirstChild("HumanoidRootPart")
			local oHum = plr.Character:FindFirstChildOfClass("Humanoid")
			if oRoot and oHum and oHum.Health > 0 then
				local d = (oRoot.Position - root.Position).Magnitude
				if d < bestDist then
					bestDist = d
					bestRoot = oRoot
				end
			end
		end
	end
	return bestRoot, bestDist
end

local Window = Library:CreateWindow({
	Title = "Hoops Release Timer",
	Center = true,
	AutoShow = true,
	TabPadding = 8,
	MenuFadeTime = 0.2,
})

local Tabs = {
	Main = Window:AddTab("Main"),
	UI = Window:AddTab("UI Settings"),
}

local TimerBox = Tabs.Main:AddLeftGroupbox("Release Timer")
local AnkleBox = Tabs.Main:AddRightGroupbox("Auto Ankle Breaker")
local MenuBox = Tabs.UI:AddLeftGroupbox("Menu")

TimerBox:AddToggle("EnabledToggle", {
	Text = "Timer Enabled (E / Space)",
	Default = true,
	Tooltip = "Arms release timer when you press E or Space",
})

TimerBox:AddToggle("IgnoreSinkToggle", {
	Text = "Ignore Game Sink",
	Default = true,
	Tooltip = "Still detects E/Space even if the game consumes it",
})

TimerBox:AddSlider("ReleaseDelaySlider", {
	Text = "Release Delay (s)",
	Default = 0.35,
	Min = 0.05,
	Max = 1.50,
	Rounding = 2,
	Compact = false,
})

local countLabel = TimerBox:AddLabel("Shot Presses Seen: 0 (sink: -)")
local statusLabel = TimerBox:AddLabel("Status: Waiting for E or Space")

TimerBox:AddButton("Test Release Now", function()
	local ok, msg = fireRelease("Test")
	statusLabel:SetText("Status: " .. msg)
	if not ok then
		Library:Notify(msg, 3)
	end
end)

AnkleBox:AddToggle("AnkleEnabledToggle", {
	Text = "Auto Ankle Breaker (R)",
	Default = true,
	Tooltip = "Counters defender cut direction with R + sprint + opposite strafe",
})

AnkleBox:AddSlider("AnkleRangeSlider", {
	Text = "Guard Range (studs)",
	Default = 14,
	Min = 5,
	Max = 25,
	Rounding = 0,
	Compact = false,
})

AnkleBox:AddSlider("AnkleCooldownSlider", {
	Text = "Cooldown (s)",
	Default = 3.0,
	Min = 3.0,
	Max = 8.0,
	Rounding = 1,
	Compact = false,
})

local ankleStatusLabel = AnkleBox:AddLabel("Ankle: Ready")

MenuBox:AddButton("Unload", function()
	cleanup()
	env.HoopsReleaseCleanup = nil
end)

Toggles.EnabledToggle:OnChanged(function(value)
	if not value then
		shotToken += 1
		armedForShot = false
		statusLabel:SetText("Status: Disabled")
	else
		statusLabel:SetText("Status: Waiting for E or Space")
	end
end)

trackConn(UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if not active then
		return
	end

	local isShotKey = (input.KeyCode == Enum.KeyCode.E) or (input.KeyCode == Enum.KeyCode.Space)
	if not isShotKey then
		return
	end

	local keyLabel = (input.KeyCode == Enum.KeyCode.Space) and "Space" or "E"
	shotPressCount += 1
	countLabel:SetText(string.format("Shot Presses Seen: %d (sink: %s)", shotPressCount, tostring(gameProcessed)))

	if not Toggles.EnabledToggle.Value then
		return
	end
	if gameProcessed and not Toggles.IgnoreSinkToggle.Value then
		return
	end
	if armedForShot then
		return
	end

	armedForShot = true
	shotToken += 1
	local currentToken = shotToken
	local delaySec = Options.ReleaseDelaySlider.Value

	statusLabel:SetText(string.format("Status: Timing %.2fs (%s)...", delaySec, keyLabel))

	task.delay(delaySec, function()
		if not active or currentToken ~= shotToken then
			return
		end
		local ok, msg = fireRelease(keyLabel)
		armedForShot = false
		statusLabel:SetText("Status: " .. msg)
	end)
end))

-- Auto Ankle Breaker: 1 move per 3s minimum, opposite strafe + sprint + R
trackConn(RunService.Heartbeat:Connect(function()
	if not active or ankleBusy or not Toggles.AnkleEnabledToggle.Value then
		return
	end

	local cd = math.max(3.0, Options.AnkleCooldownSlider.Value)
	local now = os.clock()
	if (now - lastAnkleTime) < cd then
		return
	end

	local cam = workspace.CurrentCamera
	local lp = Players.LocalPlayer
	local root = lp and lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
	if not cam or not root then
		return
	end

	local defRoot = getClosestDefender(Options.AnkleRangeSlider.Value)
	if not defRoot then
		return
	end

	local rightVec = Vector3.new(cam.CFrame.RightVector.X, 0, cam.CFrame.RightVector.Z)
	if rightVec.Magnitude < 1e-3 then
		return
	end
	rightVec = rightVec.Unit

	local vel = Vector3.new(defRoot.AssemblyLinearVelocity.X, 0, defRoot.AssemblyLinearVelocity.Z)
	local lateral = vel:Dot(rightVec)
	if math.abs(lateral) < 2.2 then
		return
	end

	-- Defender going right -> dribble left (-1); defender going left -> dribble right (1)
	local counterDir = (lateral > 0) and -1 or 1
	lastAnkleTime = now
	ankleBusy = true
	forcedDir = counterDir
	forcedSprint = true

	ankleStatusLabel:SetText(counterDir == -1 and "Ankle: R + Sprint LEFT" or "Ankle: R + Sprint RIGHT")

	sendKey(Enum.KeyCode.LeftShift, true)
	sendKey(counterDir == -1 and Enum.KeyCode.A or Enum.KeyCode.D, true)
	tapKey(Enum.KeyCode.R, 0.06)

	task.delay(0.28, function()
		sendKey(Enum.KeyCode.A, false)
		sendKey(Enum.KeyCode.D, false)
		sendKey(Enum.KeyCode.LeftShift, false)
		forcedDir = 0
		forcedSprint = false
		ankleBusy = false
		if active then
			ankleStatusLabel:SetText(string.format("Ankle: Cooldown (%.1fs)", cd))
		end
	end)
end))

-- Clean up if the local player leaves
local localPlayer = Players.LocalPlayer
if localPlayer then
	trackConn(localPlayer.AncestryChanged:Connect(function(_, parent)
		if not parent then
			cleanup()
		end
	end))
end
