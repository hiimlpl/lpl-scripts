-- ============================================================================
-- LOADER PROPRE : lpl | 
-- ============================================================================
local g = (type(getgenv) == "function") and getgenv() or nil
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")

local BASE_RAW_URL = "https://raw.githubusercontent.com/hiimlpl/lpl-scripts/refs/heads/main/combat_esp.lua"

local ConfigDirs = {
    Root = "lpl_boost_configs",
    Configs = "lpl_boost_configs/combat_configs",
    GlobalAutoload = "lpl_boost_configs/combat_autoload_global.json",
    PlaceAutoload = "lpl_boost_configs/combat_autoload_place.json",
}

local function cleanupPreviousInstances()
    if g then
        for _, key in ipairs({ "UniversalCombatCleanup", "lpl_FearlessCombatCleanup" }) do
            if type(g[key]) == "function" then
                pcall(g[key])
                g[key] = nil
            end
        end
    end

    local roots = { game:GetService("CoreGui") }
    local lp = Players.LocalPlayer
    local pg = lp and lp:FindFirstChildOfClass("PlayerGui")
    if pg then
        table.insert(roots, pg)
    end
    if type(gethui) == "function" then
        pcall(function()
            local hg = gethui()
            if hg then
                table.insert(roots, hg)
            end
        end)
    end

    for _, root in ipairs(roots) do
        for _, child in ipairs(root:GetChildren()) do
            if child:IsA("ScreenGui") or child:IsA("Folder") or child:IsA("Frame") then
                local low = string.lower(child.Name)
                local match = string.find(low, "fluent", 1, true)
                    or string.find(low, "linoria", 1, true)
                    or string.find(low, "fearless", 1, true)
                    or string.find(low, "lpl", 1, true)

                if not match then
                    for _, desc in ipairs(child:GetDescendants()) do
                        if (desc:IsA("TextLabel") or desc:IsA("TextButton"))
                            and string.find(desc.Text, "lpl | Fearless Contract", 1, true) then
                            match = true
                            break
                        end
                    end
                end

                if match then
                    pcall(function()
                        child:Destroy()
                    end)
                end
            end
        end
    end
end

local function initWorkspaceAutoload()
    if typeof(makefolder) == "function" and typeof(isfolder) == "function" then
        for _, dir in ipairs({ ConfigDirs.Root, ConfigDirs.Configs }) do
            pcall(function()
                if not isfolder(dir) then
                    makefolder(dir)
                end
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

cleanupPreviousInstances()

local activeAutoloadConfig = initWorkspaceAutoload()
if g then
    g.lpl_FearlessCombatRunning = true
    g.lpl_ActiveAutoloadConfig = activeAutoloadConfig
end

local sep = string.find(BASE_RAW_URL, "?", 1, true) and "&" or "?"
local okHttp, source = pcall(function()
    return game:HttpGet(BASE_RAW_URL .. sep .. "t=" .. tostring(os.time()))
end)

if not okHttp or type(source) ~= "string" or #source == 0 then
    warn("[lpl | Fearless Contract] Échec HttpGet sur combat_esp.lua : " .. tostring(source))
    return
end

local fn, loadErr = loadstring(source)
if type(fn) ~= "function" then
    warn("[lpl | Fearless Contract] Erreur syntaxe combat_esp.lua : " .. tostring(loadErr))
    return
end

local okRun, runErr = pcall(fn)
if not okRun then
    warn("[lpl | Fearless Contract] Erreur exécution combat_esp.lua : " .. tostring(runErr))
end
