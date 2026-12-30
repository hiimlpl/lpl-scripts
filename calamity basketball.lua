local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local env = (type(getgenv) == "function" and getgenv()) or _G

-- Close/unload any previous script instance before starting a new one
if env.HoopsReleaseCleanup then
	pcall(env.HoopsReleaseCleanup)
	env.HoopsReleaseCleanup = nil
end

local repo = "https://raw.githubusercontent.com/violin-suzutsuki/LinoriaLib/main/" --
local Library = loadstring(game:HttpGet(repo .. "Library.lua"))() --

local connections = {}
local active = true
local shotToken = 0
local armedForShot = false
local ePressCount = 0

local shotOffset = 0.01358220004010946
local shotFlag = 0
local defaultTarget = Vector3.new(-2.5349843502044678, 9.078751564025879, -3.118518352508545)
local defaultAccuracy = 0.7740176045056439

local function trackConn(conn)
	table.insert(connections, conn)
	return conn
end

local function cleanup()
	active = false
	shotToken += 1
	armedForShot = false

	for _, conn in ipairs(connections) do
		pcall(function()
			conn:Disconnect()
		end)
	end
	table.clear(connections)

	pcall(function()
		Library:Unload() --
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

local function fireRelease()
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
	return true, "Released on your E"
end

local Window = Library:CreateWindow({ --
	Title = "Hoops E Release Timer",
	Center = true,
	AutoShow = true,
	TabPadding = 8,
	MenuFadeTime = 0.2,
})

local Tabs = {
	Main = Window:AddTab("Main"),
	UI = Window:AddTab("UI Settings"),
}

local TimerBox = Tabs.Main:AddLeftGroupbox("E Release Timer") --
local MenuBox = Tabs.UI:AddLeftGroupbox("Menu") --

TimerBox:AddToggle("EnabledToggle", {
	Text = "E Timer Enabled",
	Default = true,
	Tooltip = "Only arms a release timer when you press E",
})

TimerBox:AddToggle("IgnoreSinkToggle", {
	Text = "Ignore Game Sink (E)",
	Default = true,
	Tooltip = "Still detects E even if the game consumes it",
})

TimerBox:AddSlider("ReleaseDelaySlider", {
	Text = "Release Delay (s)",
	Default = 0.35,
	Min = 0.05,
	Max = 1.50,
	Rounding = 2,
	Compact = false,
})

local countLabel = TimerBox:AddLabel("E Presses Seen: 0 (sink: -)")
local statusLabel = TimerBox:AddLabel("Status: Waiting for your E press")

TimerBox:AddButton("Test Release Now", function()
	local ok, msg = fireRelease()
	statusLabel:SetText("Status: " .. msg)
	if not ok then
		Library:Notify(msg, 3)
	end
end)

MenuBox:AddButton("Unload", function() --
	cleanup()
	env.HoopsReleaseCleanup = nil
end)

Toggles.EnabledToggle:OnChanged(function(value) --
	if not value then
		shotToken += 1
		armedForShot = false
		statusLabel:SetText("Status: Disabled")
	else
		statusLabel:SetText("Status: Waiting for your E press")
	end
end)

trackConn(UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if not active then
		return
	end
	if input.KeyCode ~= Enum.KeyCode.E then
		return
	end

	ePressCount += 1
	countLabel:SetText(string.format("E Presses Seen: %d (sink: %s)", ePressCount, tostring(gameProcessed)))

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

	statusLabel:SetText(string.format("Status: Timing %.2fs...", delaySec))

	task.delay(delaySec, function()
		if not active or currentToken ~= shotToken then
			return
		end
		local ok, msg = fireRelease()
		armedForShot = false
		statusLabel:SetText("Status: " .. msg)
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
