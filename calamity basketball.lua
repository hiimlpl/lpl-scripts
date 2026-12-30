local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local env = (type(getgenv) == "function" and getgenv()) or _G

if env.HoopsReleaseCleanup then
	pcall(env.HoopsReleaseCleanup)
	env.HoopsReleaseCleanup = nil
end

local Rayfield = loadstring(game:HttpGet("https://sirius.menu/rayfield", true))()

local connections = {}
local active = true
local shotToken = 0
local armedForShot = false
local ePressCount = 0
local lastMoveTime = 0 -- 3s anti-spam timestamp for ankle-breaker / release moves

local enabled = true
local ignoreSink = true
local releaseDelay = 0.35
local moveCooldown = 3.0 -- 1 move per 3 seconds

local shotOffset = 0.01358220004010946
local shotFlag = 0
local defaultTarget = Vector3.new(-2.5349843502044678, 9.078751564025879, -3.118518352508545)
local defaultAccuracy = 0.7740176045056439

local Window = Rayfield:CreateWindow({
	Name = "Calamity Basketball | lpl",
	LoadingTitle = "Calamity Basketball",
	LoadingSubtitle = "Rayfield Edition",
	ConfigurationSaving = {
		Enabled = true,
		FolderName = "lpl_empire_configs",
		FileName = "calamity_basketball",
	},
})

local MainTab = Window:CreateTab("Main", 4483362458)
local UITab = Window:CreateTab("UI Settings", 4483362458)

local countLabel = MainTab:CreateLabel("E Presses Seen: 0 (sink: -)")
local statusLabel = MainTab:CreateLabel("Status: Waiting for your E press")

local function trackConn(conn)
	table.insert(connections, conn)
	return conn
end

local function cleanup()
	active = false
	shotToken += 1
	armedForShot = false

	for _, conn in ipairs(connections) do
		pcall(function() conn:Disconnect() end)
	end
	table.clear(connections)

	pcall(function() Rayfield:Destroy() end)
end

env.HoopsReleaseCleanup = cleanup
env.CalamityCleanup = cleanup

local function getHoopsRemote()
	local titan = ReplicatedStorage:FindFirstChild("Titan")
	local remotes = titan and titan:FindFirstChild("Remotes")
	return remotes and remotes:FindFirstChild("Hoops")
end

local function nowTimestamp()
	local ok, t = pcall(function() return workspace:GetServerTimeNow() end)
	return (ok and t) or os.clock()
end

local function fireRelease()
	local now = os.clock()
	if (now - lastMoveTime) < moveCooldown then
		local left = moveCooldown - (now - lastMoveTime)
		return false, string.format("Cooldown active (%.1fs left)", left)
	end

	local remote = getHoopsRemote()
	if not remote then
		return false, "Hoops remote not found"
	end

	lastMoveTime = now
	local ok, err = pcall(function()
		remote:FireServer("release", shotOffset, shotFlag, defaultTarget, nowTimestamp(), defaultAccuracy)
	end)

	if not ok then
		return false, tostring(err)
	end
	return true, "Released (3s cooldown started)"
end

MainTab:CreateToggle({
	Name = "E Timer Enabled",
	CurrentValue = true,
	Flag = "EnabledToggle",
	Callback = function(value)
		enabled = value
		if not value then
			shotToken += 1
			armedForShot = false
			statusLabel:Set("Status: Disabled")
		else
			statusLabel:Set("Status: Waiting for your E press")
		end
	end,
})

MainTab:CreateToggle({
	Name = "Ignore Game Sink (E)",
	CurrentValue = true,
	Flag = "IgnoreSinkToggle",
	Callback = function(value)
		ignoreSink = value
	end,
})

MainTab:CreateSlider({
	Name = "Release Delay (s)",
	Range = { 0.05, 1.5 },
	Increment = 0.05,
	Suffix = "s",
	CurrentValue = 0.35,
	Flag = "ReleaseDelaySlider",
	Callback = function(value)
		releaseDelay = value
	end,
})

MainTab:CreateSlider({
	Name = "Move Cooldown (s)",
	Range = { 1, 10 },
	Increment = 0.5,
	Suffix = "s",
	CurrentValue = 3.0,
	Flag = "MoveCooldownSlider",
	Callback = function(value)
		moveCooldown = value
	end,
})

MainTab:CreateButton({
	Name = "Test Release Now",
	Callback = function()
		local ok, msg = fireRelease()
		statusLabel:Set("Status: " .. msg)
		if not ok then
			Rayfield:Notify({ Title = "Calamity Basketball", Content = msg, Duration = 3 })
		end
	end,
})

UITab:CreateButton({
	Name = "Unload Script",
	Callback = function()
		cleanup()
		env.HoopsReleaseCleanup = nil
		env.CalamityCleanup = nil
	end,
})

trackConn(UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if not active or input.KeyCode ~= Enum.KeyCode.E then
		return
	end

	ePressCount += 1
	countLabel:Set(string.format("E Presses Seen: %d (sink: %s)", ePressCount, tostring(gameProcessed)))

	if not enabled or armedForShot then
		return
	end
	if gameProcessed and not ignoreSink then
		return
	end
	if (os.clock() - lastMoveTime) < moveCooldown then
		return
	end

	armedForShot = true
	shotToken += 1
	local currentToken = shotToken
	local delaySec = releaseDelay

	statusLabel:Set(string.format("Status: Timing %.2fs...", delaySec))

	task.delay(delaySec, function()
		if not active or currentToken ~= shotToken then
			return
		end
		local ok, msg = fireRelease()
		armedForShot = false
		statusLabel:Set("Status: " .. msg)
	end)
end))

local localPlayer = Players.LocalPlayer
if localPlayer then
	trackConn(localPlayer.AncestryChanged:Connect(function(_, parent)
		if not parent then
			cleanup()
		end
	end))
end
