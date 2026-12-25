-- AI Empire Tycoon | made by lpl
-- Loader with cleanup, teleport queue, config workspace, and retry

local g = (type(getgenv) == "function") and getgenv() or nil
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")

local LOADER_URL = "https://raw.githubusercontent.com/hiimlpl/lpl-scripts/refs/heads/main/loader.lua"
local SCRIPT_URL = "https://raw.githubusercontent.com/hiimlpl/lpl-scripts/refs/heads/main/ai-empire.lua"

local ConfigDirs = {
    Root = "lpl_empire_configs",
    Profiles = "lpl_empire_configs/profiles",
    GlobalAutoload = "lpl_empire_configs/autoload_global.json",
    PlaceAutoload = "lpl_empire_configs/autoload_place.json",
}

local function cleanupPrevious()
    if g and type(g.AI_EmpireCleanup) == "function" then
        pcall(g.AI_EmpireCleanup)
        g.AI_EmpireCleanup = nil
    end

    local roots = { game:GetService("CoreGui") }
    local lp = Players.LocalPlayer
    local pg = lp and lp:FindFirstChildOfClass("PlayerGui")
    if pg then table.insert(roots, pg) end
    if type(gethui) == "function" then
        pcall(function()
            local hg = gethui()
            if hg then table.insert(roots, hg) end
        end)
    end

    for _, root in ipairs(roots) do
        for _, child in ipairs(root:GetChildren()) do
            if child:IsA("ScreenGui") or child:IsA("Folder") or child:IsA("Frame") then
                local n = string.lower(child.Name)
                if string.find(n, "aiempire", 1, true) or string.find(n, "b2bnight", 1, true) or string.find(n, "lpl_empire", 1, true) then
                    pcall(function() child:Destroy() end)
                end
            end
        end
    end
end

local function ensureWorkspace()
    if typeof(makefolder) == "function" and typeof(isfolder) == "function" then
        for _, dir in ipairs({ ConfigDirs.Root, ConfigDirs.Profiles }) do
            pcall(function()
                if not isfolder(dir) then makefolder(dir) end
            end)
        end
    end

    if typeof(isfile) ~= "function" or typeof(readfile) ~= "function" then
        return nil
    end

    for _, path in ipairs({ ConfigDirs.PlaceAutoload, ConfigDirs.GlobalAutoload }) do
        if isfile(path) then
            local ok, raw = pcall(readfile, path)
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
    local queueTeleport = queue_on_teleport
        or (syn and syn.queue_on_teleport)
        or (fluxus and fluxus.queue_on_teleport)

    if type(queueTeleport) == "function" and not (g and g.AI_EmpireTeleportHooked) then
        if g then g.AI_EmpireTeleportHooked = true end
        local queued = false
        local lp = Players.LocalPlayer or Players.PlayerAdded:Wait()
        lp.OnTeleport:Connect(function(tpState)
            if not queued and (
                tpState == Enum.TeleportState.Started
                or tpState == Enum.TeleportState.InProgress
                or tpState == Enum.TeleportState.WaitingForServer
            ) then
                queued = true
                pcall(function()
                    queueTeleport(('loadstring(game:HttpGet("%s?t=" .. tostring(os.time())))()'):format(LOADER_URL))
                end)
            end
        end)
    end
end

local function fetchAndRun()
    local sep = string.find(SCRIPT_URL, "?", 1, true) and "&" or "?"
    local src = game:HttpGet(SCRIPT_URL .. sep .. "t=" .. tostring(os.time()))
    local fn, loadErr = loadstring(src)
    if not fn then error(tostring(loadErr)) end
    fn()
end

cleanupPrevious()
hookTeleportQueue()

if g then
    g.AI_EmpireAutoload = ensureWorkspace()
    g.AI_EmpireRunning = true
end

local ok, err = pcall(fetchAndRun)
if not ok then
    task.wait(1.5)
    local okRetry, errRetry = pcall(fetchAndRun)
    if not okRetry then
        warn("[AI Empire Tycoon | made by lpl] Failed to load main script: " .. tostring(errRetry or err))
    end
end
