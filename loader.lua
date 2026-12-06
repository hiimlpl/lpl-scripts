-- ============================================================================
-- LOADER : lpl | Fearless Contract
-- ============================================================================
local g = (type(getgenv) == "function") and getgenv() or nil

-- Nettoie toute ancienne instance avant de lancer le script
if g and type(g.lpl_FearlessCombatCleanup) == "function" then
	pcall(g.lpl_FearlessCombatCleanup)
end

local LoaderConfig = {
	Title = "lpl | Fearless Contract",
	RootDir = "lpl_combat_configs",
	ConfigsDir = "lpl_combat_configs/combat_configs",
	AutoloadFile = "lpl_combat_configs/combat_autoload.json",
}

-- Si ton fichier principal est enregistré en local dans le workspace de l'exécuteur :
if type(isfile) == "function" and type(readfile) == "function" and isfile("combat_esp.lua") then
	local chunk, err = loadstring(readfile("combat_esp.lua"))
	if chunk then
		return chunk(LoaderConfig)
	else
		warn("[Loader] Erreur de syntaxe dans combat_esp.lua : " .. tostring(err))
	end
else
	warn("[Loader] Fichier combat_esp.lua introuvable dans le dossier workspace.")
end
