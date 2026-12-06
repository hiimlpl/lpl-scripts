-- ============================================================================
-- LOADER : lpl | Fearless Contract
-- ============================================================================
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")

local g = (type(getgenv) == "function") and getgenv() or nil
local COMBAT_ESP_URL = "https://raw.githubusercontent.com/hiimlpl/lpl-scripts/refs/heads/main/combat_esp.lua"

local ConfigDirs = {
    Root = "lpl_combat_configs",
    Configs = "lpl_combat_configs/combat_configs",
    Autoload = "lpl_combat_configs/combat_autoload.json",
}

local function removeDrawingSafe(obj)
    if not obj then return end
    pcall(function()
        if typeof(obj) == "table" or type(obj) == "userdata" then
            pcall(function() obj.Visible = false end)
            if type(obj.Remove) == "function" then
                obj:Remove()
            elseif type(obj.Destroy) == "function" then
                obj:Destroy()
            end
        end
    end)
end

local function cleanupOldSession()
    if g then
        for _, key in ipairs({ "UniversalCombatCleanup", "lpl_FearlessCombatCleanup" }) do
            if type(g[key]) == "function" then
                pcall(g[key])
                g[key] = nil
            end
        end

        pcall(function()
            RunService:UnbindFromRenderStep("lpl_FluentCombatESP")
        end)

        if g.lpl_ActiveFOVCircle then
            removeDrawingSafe(g.lpl_ActiveFOVCircle)
            g.lpl_ActiveFOVCircle = nil
        end

        if type(g.lpl_ActiveESPObjects) == "table" then
            for plr, esp in pairs(g.lpl_ActiveESPObjects) do
                if type(esp) == "table" then
                    removeDrawingSafe(esp.Box)
                    removeDrawingSafe(esp.Text)
                end
                g.lpl_ActiveESPObjects[plr] = nil
            end
            g.lpl_ActiveESPObjects = nil
        end

        if type(g.lpl_ActiveConnections) == "table" then
            for _, conn in ipairs(g.lpl_ActiveConnections) do
                pcall(function()
                    if conn and conn.Disconnect then
                        conn:Disconnect()
                    end
                end)
            end
            g.lpl_ActiveConnections = nil
        end
    end

    local roots = {}
    pcall(function()
        table.insert(roots, game:GetService("CoreGui"))
    end)

    local lp = Players.LocalPlayer
    local pg = lp and lp:FindFirstChildOfClass("PlayerGui")
    if pg then
        table.insert(roots, pg)
    end

    if type(gethui) == "function" then
        pcall(function()
            local hui = gethui()
            if hui then
                table.insert(roots, hui)
            end
        end)
    end

    for _, root in ipairs(roots) do
        pcall(function()
            for _, child in ipairs(root:GetChildren()) do
                if child:IsA("ScreenGui") or child:IsA("Folder") or child:IsA("Frame") then
                    local nameLow = string.lower(child.Name)
                    local isTarget = string.find(nameLow, "fluent", 1, true)
                        or string.find(nameLow, "linoria", 1, true)
                        or string.find(nameLow, "fearless", 1, true)
                        or string.find(nameLow, "lpl", 1, true)

                    if not isTarget then
                        for _, desc in ipairs(child:GetDescendants()) do
                            if (desc:IsA("TextLabel") or desc:IsA("TextButton"))
                                and string.find(tostring(desc.Text), "lpl | Fearless Contract", 1, true) then
                                isTarget = true
                                break
                            end
                        end
                    end

                    if isTarget then
                        pcall(function()
                            child:Destroy()
                        end)
                    end
                end
            end
        end)
    end
end

local function loadAutoloadConfigName()
    if type(makefolder) == "function" and type(isfolder) == "function" then
        for _, dir in ipairs({ ConfigDirs.Root, ConfigDirs.Configs }) do
            pcall(function()
                if not isfolder(dir) then
                    makefolder(dir)
                end
            end)
        end
    end

    if type(isfile) ~= "function" or type(readfile) ~= "function" then
        return nil
    end

    local exists = false
    pcall(function()
        exists = isfile(ConfigDirs.Autoload)
    end)

    if exists then
        local okRead, raw = pcall(readfile, ConfigDirs.Autoload)
        if okRead and type(raw) == "string" and raw ~= "" then
            local okDecode, decoded = pcall(function()
                return HttpService:JSONDecode(raw)
            end)
            if okDecode and type(decoded) == "table" and type(decoded.name) == "string" and decoded.name ~= "" then
                return decoded.name
            end
        end
    end

    return nil
end

cleanupOldSession()

local autoloadName = loadAutoloadConfigName()
if g then
    g.lpl_FearlessCombatRunning = true
    g.lpl_ActiveAutoloadConfig = autoloadName
end

local sep = string.find(COMBAT_ESP_URL, "?", 1, true) and "&" or "?"
local requestUrl = COMBAT_ESP_URL .. sep .. "t=" .. tostring(os.time())

local okGet, source = pcall(function()
    return game:HttpGet(requestUrl)
end)

if not okGet or type(source) ~= "string" or #source == 0 then
    warn("[lpl | Fearless Contract] Échec téléchargement combat_esp.lua : " .. tostring(source))
    return
end

local compiledFn, syntaxErr = loadstring(source)
if type(compiledFn) ~= "function" then
    warn("[lpl | Fearless Contract] Erreur compilation combat_esp.lua : " .. tostring(syntaxErr))
    return
end

local okExec, execErr = pcall(compiledFn)
if not okExec then
    warn("[lpl | Fearless Contract] Erreur exécution combat_esp.lua : " .. tostring(execErr))
end
