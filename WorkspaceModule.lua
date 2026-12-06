-- ============================================================================
-- WORKSPACE MODULE : lpl | Fearless Contract
-- ============================================================================
local HubContext = ...
local HttpService = game:GetService("HttpService")

local WorkspaceModule = {}

WorkspaceModule.Dirs = {
	Root = (type(HubContext) == "table" and HubContext.RootDir) or "lpl_combat_configs",
	Configs = (type(HubContext) == "table" and HubContext.ConfigsDir) or "lpl_combat_configs/combat_configs",
	Autoload = (type(HubContext) == "table" and HubContext.AutoloadFile) or "lpl_combat_configs/combat_autoload.json",
}

function WorkspaceModule.SanitizeName(n)
	local clean = tostring(n or "")
		:gsub("^%s+", "")
		:gsub("%s+$", "")
		:gsub("[^%w_%-]", "_")
	return clean ~= "" and clean or "default"
end

function WorkspaceModule.GetConfigPath(name)
	return WorkspaceModule.Dirs.Configs .. "/" .. WorkspaceModule.SanitizeName(name) .. ".json"
end

function WorkspaceModule.EnsureDirs()
	if type(makefolder) == "function" and type(isfolder) == "function" then
		pcall(function()
			if not isfolder(WorkspaceModule.Dirs.Root) then
				makefolder(WorkspaceModule.Dirs.Root)
			end
		end)
		pcall(function()
			if not isfolder(WorkspaceModule.Dirs.Configs) then
				makefolder(WorkspaceModule.Dirs.Configs)
			end
		end)
	end
end

function WorkspaceModule.ListConfigs()
	WorkspaceModule.EnsureDirs()
	local names, seen = {}, {}
	if type(listfiles) == "function" then
		local ok, files = pcall(listfiles, WorkspaceModule.Dirs.Configs)
		if ok and type(files) == "table" then
			for _, filePath in ipairs(files) do
				local base = tostring(filePath):match("([^/\\]+)%.json$")
				if base and base ~= "" and not seen[base] then
					seen[base] = true
					table.insert(names, base)
				end
			end
		end
	end
	table.sort(names)
	if #names == 0 then
		table.insert(names, "default")
	end
	return names
end

function WorkspaceModule.WriteJSON(path, dataTable)
	if type(writefile) ~= "function" then
		return false, "writefile indisponible"
	end
	WorkspaceModule.EnsureDirs()
	local okEnc, encoded = pcall(HttpService.JSONEncode, HttpService, dataTable)
	if not okEnc or type(encoded) ~= "string" then
		return false, "Erreur encodage JSON"
	end
	local okW, errW = pcall(writefile, path, encoded)
	if not okW then
		return false, tostring(errW)
	end
	return true
end

function WorkspaceModule.ReadJSON(path)
	if type(isfile) ~= "function" or type(readfile) ~= "function" then
		return nil
	end
	local okEx, exists = pcall(isfile, path)
	if not okEx or not exists then
		return nil
	end
	local okR, raw = pcall(readfile, path)
	if not okR or type(raw) ~= "string" or raw == "" then
		return nil
	end
	local okD, decoded = pcall(HttpService.JSONDecode, HttpService, raw)
	if not okD or type(decoded) ~= "table" then
		return nil
	end
	return decoded
end

return WorkspaceModule
