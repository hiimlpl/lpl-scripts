-- lpl-scripts Unified Loader v2.1
-- Routes: AI Empire Tycoon | Calamity Basketball (Rayfield)

local VERSION = "2.1"

local g = (type(getgenv) == "function") and getgenv() or nil
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")

local BASE_RAW = "https://raw.githubusercontent.com/hiimlpl/lpl-scripts/refs/heads/main/"
local LOADER_URL = BASE_RAW .. "loader.lua"

local Scripts = {
	AI_Empire = BASE_RAW .. "ai-empire.lua",
	Calamity_Basketball = BASE_RAW .. "calamity%20basketball.lua",
}

-- Add your exact PlaceIds here when you want auto-routing; fallback still lets you pick
local PlaceRoutes = {
	-- [YOUR_AI_EMPIRE_PLACE_ID] = "AI_Empire",
	-- [YOUR_CALAMITY_PLACE_ID] = "Calamity_Basketball",
}

local ConfigDirs = {
	Root = "lpl_empire_configs",
	Profiles = "lpl_empire_configs/profiles",
	GlobalAutoload = "lpl_empire_configs/autoload_global.json",
	PlaceAutoload = "lpl_empire_configs/autoload_place.json",
}

local function hasFn(name)
	if g and type(g[name]) == "function" then
		return g[name]
	end
	local ok, fn = pcall(function()
		return getfenv()[name]
	end)
	return (ok and type(fn) == "function") and fn or nil
end

local function cleanupPrevious()
	if g then
		for _, key in ipairs({ "AI_EmpireCleanup", "HoopsReleaseCleanup", "CalamityCleanup" }) do
			if type(g[key]) == "function" then
				pcall(g[key])
				g[key] = nil
			end
		end
	end

	local roots = { game:GetService("CoreGui") }
	local lp = Players.LocalPlayer
	local pg = lp and lp:FindFirstChildOfClass("PlayerGui")
	if pg then table.insert(roots, pg) end

	local gethuiFn = hasFn("gethui")
	if gethuiFn then
		pcall(function()
			local hg = gethuiFn()
			if hg then table.insert(roots, hg) end
		end)
	end

	-- Only clean your own script containers (avoid wiping other users' Rayfield UIs)
	for _, root in ipairs(roots) do
		for _, child in ipairs(root:GetChildren()) do
			if child:IsA("ScreenGui") or child:IsA("Folder") or child:IsA("Frame") then
				local n = string.lower(child.Name)
				if string.find(n, "aiempire", 1, true)
					or string.find(n, "b2bnight", 1, true)
					or string.find(n, "lpl_calamity", 1, true)
				then
					pcall(function() child:Destroy() end)
				end
			end
		end
	end
end

local function ensureWorkspace()
	local makefolderFn = hasFn("makefolder")
	local isfolderFn = hasFn("isfolder")
	if makefolderFn and isfolderFn then
		for _, dir in ipairs({ ConfigDirs.Root, ConfigDirs.Profiles }) do
			pcall(function()
				if not isfolderFn(dir) then makefolderFn(dir) end
			end)
		end
	end

	local isfileFn = hasFn("isfile")
	local readfileFn = hasFn("readfile")
	if not isfileFn or not readfileFn then
		return nil
	end

	for _, path in ipairs({ ConfigDirs.PlaceAutoload, ConfigDirs.GlobalAutoload }) do
		if isfileFn(path) then
			local ok, raw = pcall(readfileFn, path)
			if ok and type(raw) == "string" then
				local okDec, dec = pcall(HttpService.JSONDecode, HttpService, raw)
				if okDec and type(dec) == "table" and type(dec.name) == "string" and dec.name ~= "" then
					return dec.name
				end
			end
		end
	end

	return nil
end

local function hookTeleportQueue()
	local queueTeleport = hasFn("queue_on_teleport")
		or (syn and type(syn.queue_on_teleport) == "function" and syn.queue_on_teleport)
		or (fluxus and type(fluxus.queue_on_teleport) == "function" and fluxus.queue_on_teleport)

	if type(queueTeleport) == "function" and not (g and g.LPL_TeleportHooked) then
		if g then g.LPL_TeleportHooked = true end
		local lp = Players.LocalPlayer
		if not lp then return end

		lp.OnTeleport:Connect(function(tpState)
			if tpState == Enum.TeleportState.Started or tpState == Enum.TeleportState.InProgress then
				local payload = ('loadstring(game:HttpGet("%s?t="..tostring(os.time()).."&r="..tostring(math.random(1000,9999)), true))()'):format(LOADER_URL)
				pcall(queueTeleport, payload)
			end
		end)
	end
end

local function fetchAndRunUrl(url)
	local sep = string.find(url, "?", 1, true) and "&" or "?"
	local cacheBust = "t=" .. tostring(os.time()) .. "&r=" .. tostring(math.random(1000, 9999))
	local src = game:HttpGet(url .. sep .. cacheBust, true)
	if type(src) ~= "string" or #src == 0 or src:sub(1, 1) == "<" then
		error("Invalid payload from " .. url)
	end
	local fn, loadErr = loadstring(src)
	if not fn then error(tostring(loadErr)) end
	fn()
end

local function resolveTarget()
	local routed = PlaceRoutes[game.PlaceId]
	if routed and Scripts[routed] then
		return routed, Scripts[routed]
	end
	-- Default to Calamity Basketball if you're testing from this loader; switch if needed
	return "Calamity_Basketball", Scripts.Calamity_Basketball
end

cleanupPrevious()
hookTeleportQueue()

if g then
	g.AI_EmpireLoaderVersion = VERSION
	g.AI_EmpireAutoload = ensureWorkspace()
	g.AI_EmpireRunning = true
	g.LoadScriptByKey = function(key)
		local url = Scripts[key]
		if not url then return warn("Unknown script key: " .. tostring(key)) end
		cleanupPrevious()
		fetchAndRunUrl(url)
	end
end

local targetKey, targetUrl = resolveTarget()
print(string.format("[lpl Loader v%s] Target: %s", VERSION, targetKey))

local ok, err = pcall(fetchAndRunUrl, targetUrl)
if not ok then
	task.wait(1.5)
	local okRetry, errRetry = pcall(fetchAndRunUrl, targetUrl)
	if not okRetry then
		warn(string.format("[lpl Loader v%s] Failed to load %s: %s", VERSION, targetKey, tostring(errRetry or err)))
	end
end
