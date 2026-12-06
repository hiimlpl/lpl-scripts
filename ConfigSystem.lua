local HttpService = game:GetService("HttpService")

local ConfigSystem = {}
ConfigSystem.__index = ConfigSystem

local function cloneTable(tbl)
	local copy = {}
	for k, v in pairs(tbl) do
		copy[k] = type(v) == "table" and cloneTable(v) or v
	end
	return copy
end

local function ensureFolder(path)
	if not isfolder(path) then
		makefolder(path)
	end
end

local function getFilePath(workspacePath, name)
	return string.format("%s/%s.json", workspacePath, name)
end

-- Initialise sur un workspace (ex: "MonHub/Deepwoken" ou "MesScripts/Farm")
function ConfigSystem.new(workspaceName, defaults)
	local self = setmetatable({}, ConfigSystem)
	self.Root = "Configs"
	self.Workspace = ""
	self.Defaults = defaults or {}
	self.Data = cloneTable(self.Defaults)
	self.Configs = {}

	ensureFolder(self.Root)
	self:SetWorkspace(workspaceName or "Default")
	return self
end

-- Change ou crée le dossier workspace actif et rafraîchit la liste
function ConfigSystem:SetWorkspace(workspaceName)
	assert(type(workspaceName) == "string" and workspaceName ~= "", "Workspace invalide")
	self.Workspace = string.format("%s/%s", self.Root, workspaceName)
	self.AutoLoadPath = self.Workspace .. "/autoload.txt"
	ensureFolder(self.Workspace)
	self:Refresh()
end

-- Liste tous les workspaces existants sous "Configs"
function ConfigSystem:GetWorkspaces()
	local list = {}
	if not isfolder(self.Root) then
		return list
	end
	for _, item in ipairs(listfiles(self.Root)) do
		if isfolder(item) then
			local name = item:match("([^/\\]+)$")
			if name then
				table.insert(list, name)
			end
		end
	end
	return list
end

-- Rafraîchit la liste des configs présentes dans le workspace actif
function ConfigSystem:Refresh()
	self.Configs = {}
	if not isfolder(self.Workspace) then
		return self.Configs
	end

	for _, filePath in ipairs(listfiles(self.Workspace)) do
		local name = filePath:match("([^/\\]+)%.json$")
		if name then
			table.insert(self.Configs, name)
		end
	end

	table.sort(self.Configs)
	return self.Configs
end

-- Crée une nouvelle config uniquement si elle n'existe pas encore
function ConfigSystem:Create(name, customData)
	if not name or name == "" then
		return false, "Nom vide"
	end
	local path = getFilePath(self.Workspace, name)
	if isfile(path) then
		return false, "La config existe déjà (utilise Overwrite)"
	end

	local payload = customData and cloneTable(customData) or cloneTable(self.Data)
	writefile(path, HttpService:JSONEncode(payload))
	self:Refresh()
	return true
end

-- Écrase (overwrite) une config existante ou la crée si absente
function ConfigSystem:Overwrite(name, customData)
	if not name or name == "" then
		return false, "Nom vide"
	end
	local path = getFilePath(self.Workspace, name)
	local payload = customData and cloneTable(customData) or cloneTable(self.Data)
	writefile(path, HttpService:JSONEncode(payload))
	self:Refresh()
	return true
end

-- Charge une config et fusionne avec Defaults
function ConfigSystem:Load(name)
	local path = getFilePath(self.Workspace, name)
	if not isfile(path) then
		return false, "Config introuvable"
	end

	local ok, decoded = pcall(function()
		return HttpService:JSONDecode(readfile(path))
	end)
	if not ok or type(decoded) ~= "table" then
		return false, "JSON invalide"
	end

	local merged = cloneTable(self.Defaults)
	for k, v in pairs(decoded) do
		merged[k] = v
	end
	self.Data = merged
	return true
end

-- Supprime une config
function ConfigSystem:Delete(name)
	local path = getFilePath(self.Workspace, name)
	if isfile(path) then
		delfile(path)
		if self:GetAutoLoad() == name and isfile(self.AutoLoadPath) then
			delfile(self.AutoLoadPath)
		end
		self:Refresh()
		return true
	end
	return false
end

-- Définit ou retire la config en Auto Load pour le workspace actif
function ConfigSystem:SetAutoLoad(name)
	if name and name ~= "" then
		writefile(self.AutoLoadPath, name)
	elseif isfile(self.AutoLoadPath) then
		delfile(self.AutoLoadPath)
	end
end

function ConfigSystem:GetAutoLoad()
	if isfile(self.AutoLoadPath) then
		return readfile(self.AutoLoadPath)
	end
	return nil
end

-- Exécute l'Auto Load si défini
function ConfigSystem:AutoLoad()
	local target = self:GetAutoLoad()
	if target then
		return self:Load(target)
	end
	return false, "Aucun Auto Load défini"
end

function ConfigSystem:Set(key, value)
	self.Data[key] = value
end

function ConfigSystem:Get(key)
	return self.Data[key]
end

return ConfigSystem
