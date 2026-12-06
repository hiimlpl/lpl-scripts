-- ============================================================================
-- LOADER : lpl | Fearless Contract (Multi-Modules)
-- ============================================================================
local g = (type(getgenv) == "function") and getgenv() or nil

if g and type(g.lpl_FearlessCombatCleanup) == "function" then
	pcall(g.lpl_FearlessCombatCleanup)
end

-- Ajuste ici si tes fichiers sont chargés depuis GitHub/Raw ou en local
local BaseURL = "" -- ex: "https://raw.githubusercontent.com/<user>/<repo>/main/"

local function fetchFile(relPath)
	local clean = tostring(relPath or ""):gsub("^%./", "")
	if type(isfile) == "function" and type(readfile) == "function" then
		local okEx, exists = pcall(isfile, clean)
		if okEx and exists then
			local okRd, content = pcall(readfile, clean)
			if okRd and type(content) == "string" and content ~= "" then
				return content, "local:" .. clean
			end
		end
	end
	if BaseURL ~= "" then
		local okHttp, res = pcall(function()
			return game:HttpGet(BaseURL .. clean)
		end)
		if okHttp and type(res) == "string" and res ~= "" then
			return res, "remote:" .. clean
		end
	end
	return nil, nil
end

local function loadModule(relPath, ctx)
	local src, origin = fetchFile(relPath)
	if not src then
		warn("[Loader] Module introuvable : " .. tostring(relPath))
		return nil
	end
	local fn, err = loadstring(src)
	if not fn then
		warn("[Loader] Erreur de compilation (" .. tostring(origin) .. ") : " .. tostring(err))
		return nil
	end
	local ok, mod = pcall(fn, ctx)
	if not ok then
		warn("[Loader] Erreur d'exécution (" .. tostring(relPath) .. ") : " .. tostring(mod))
		return nil
	end
	return mod
end

local HubContext = {
	Title = "lpl | Fearless Contract",
	RootDir = "lpl_combat_configs",
	ConfigsDir = "lpl_combat_configs/combat_configs",
	AutoloadFile = "lpl_combat_configs/combat_autoload.json",
	FetchFile = fetchFile,
}

HubContext.Workspace = loadModule("WorkspaceModule.lua", HubContext)
HubContext.ConfigSystem = loadModule("ConfigSystem.lua", HubContext)
HubContext.CombatESP = loadModule("combat_esp.lua", HubContext)

return HubContext
