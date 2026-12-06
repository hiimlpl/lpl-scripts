-- ============================================================================
-- WORKSPACE MODULE : lpl | Fearless Contract
-- ============================================================================
local HttpService = game:GetService("HttpService")

local WorkspaceModule = {}
WorkspaceModule.__index = WorkspaceModule

local GLOBAL_IO = {
	writefile = writefile,
	readfile = readfile,
	isfile = isfile,
	makefolder = makefolder,
	isfolder = isfolder,
	listfiles = listfiles,
	delfile = delfile,
}

local function getIOFunc(name: string)
	if type(GLOBAL_IO[name]) == "function" then
		return GLOBAL_IO[name]
	end
	if type(_G) == "table" and type(_G[name]) == "function" then
		return _G[name]
	end
	if type(getgenv) == "function" then
		local ok, env = pcall(getgenv)
		if ok and type(env) == "table" and type(env[name]) == "function" then
			return env[name]
		end
	end
	return nil
end

local function ensureFolder(path: string)
	local fnMakeFolder = getIOFunc("makefolder")
	local fnIsFolder = getIOFunc("isfolder")
	if type(fnMakeFolder) == "function" and type(fnIsFolder) == "function" then
		pcall(function()
			if not fnIsFolder(path) then
				fnMakeFolder(path)
			end
		end)
	end
end

local function sanitizeName(name: any): string
	local clean = tostring(name or "")
		:gsub("^%s+", "")
		:gsub("%s+$", "")
		:gsub("[^%w_%-]", "_")
	return clean ~= "" and clean or "default"
end

local function serializeValue(val: any): any
	local t = typeof(val)
	if t == "Color3" then
		return { __type = "Color3", r = val.R, g = val.G, b = val.B }
	elseif t == "EnumItem" then
		return { __type = "EnumItem", enum = tostring(val.EnumType), name = val.Name }
	elseif type(val) == "table" then
		local copy = {}
		for k, v in pairs(val) do
			copy[k] = serializeValue(v)
		end
		return copy
	end
	return val
end

local function deserializeValue(val: any): any
	if type(val) == "table" then
		if val.__type == "Color3" then
			return Color3.new(tonumber(val.r) or 1, tonumber(val.g) or 1, tonumber(val.b) or 1)
		elseif val.__type == "EnumItem" then
			local enumObj = Enum[val.enum]
			if enumObj and enumObj[val.name] then
				return enumObj[val.name]
			end
		end
		local copy = {}
		for k, v in pairs(val) do
			copy[k] = deserializeValue(v)
		end
		return copy
	end
	return val
end

function WorkspaceModule.new(rootFolder: string?)
	local self = setmetatable({}, WorkspaceModule)
	self.Root = rootFolder or "lpl_combat_configs"
	self.ConfigsDir = self.Root .. "/combat_configs"
	self.AutoloadFile = self.Root .. "/combat_autoload.json"
	self.Providers = {}
	self:EnsureDirs()
	return self
end

function WorkspaceModule:EnsureDirs()
	ensureFolder(self.Root)
	ensureFolder(self.ConfigsDir)
end

function WorkspaceModule:GetConfigPath(name: string): string
	return self.ConfigsDir .. "/" .. sanitizeName(name) .. ".json"
end

function WorkspaceModule:Exists(name: string): boolean
	if not hasFileIO() then
		return false
	end
	local fnIsFile = getIOFunc("isfile")
	return type(fnIsFile) == "function" and pcall(fnIsFile, self:GetConfigPath(name)) and fnIsFile(self:GetConfigPath(name)) or false
end

function WorkspaceModule:Register(key: string, getter: () -> any, setter: (any) -> ())
	assert(type(key) == "string" and key ~= "", "Clé invalide pour WorkspaceModule:Register")
	self.Providers[key] = {
		Get = getter,
		Set = setter,
	}
end

function WorkspaceModule:List(): { string }
	self:EnsureDirs()
	local names = {}
	local seen = {}
	local fnListFiles = getIOFunc("listfiles")
	if type(fnListFiles) == "function" then
		local ok, files = pcall(fnListFiles, self.ConfigsDir)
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

-- Crée uniquement si la config n'existe pas déjà
function WorkspaceModule:Create(name: string, extraData: { [string]: any }?): (boolean, string)
	local target = sanitizeName(name)
	if self:Exists(target) then
		return false, "La config existe déjà : " .. target
	end
	return self:Overwrite(target, extraData)
end

-- Écrase (ou crée) la config avec les valeurs actuelles
function WorkspaceModule:Overwrite(name: string, extraData: { [string]: any }?): (boolean, string)
	if not hasFileIO() then
		return false, "Système de fichiers indisponible"
	end
	self:EnsureDirs()

	local fnWriteFile = getIOFunc("writefile")
	local target = sanitizeName(name)
	local payload = {}

	if type(extraData) == "table" then
		for k, v in pairs(extraData) do
			payload[k] = serializeValue(v)
		end
	end

	for key, item in pairs(self.Providers) do
		local ok, val = pcall(item.Get)
		if ok then
			payload[key] = serializeValue(val)
		end
	end

	local okEncode, encoded = pcall(HttpService.JSONEncode, HttpService, payload)
	if not okEncode or type(encoded) ~= "string" then
		return false, "Erreur d'encodage JSON"
	end

	local okWrite = pcall(fnWriteFile, self:GetConfigPath(target), encoded)
	if not okWrite then
		return false, "Échec de writefile dans workspace/"
	end

	return true, target
end

function WorkspaceModule:Load(name: string): (boolean, any)
	if not hasFileIO() then
		return false, nil
	end
	self:EnsureDirs()

	local fnIsFile = getIOFunc("isfile")
	local fnReadFile = getIOFunc("readfile")
	local target = sanitizeName(name)
	local path = self:GetConfigPath(target)
	if not fnIsFile(path) then
		return false, nil
	end

	local okRead, raw = pcall(fnReadFile, path)
	if not okRead or type(raw) ~= "string" or raw == "" then
		return false, nil
	end

	local okDecode, decoded = pcall(HttpService.JSONDecode, HttpService, raw)
	if not okDecode or type(decoded) ~= "table" then
		return false, nil
	end

	for key, rawVal in pairs(decoded) do
		local item = self.Providers[key]
		if item and type(item.Set) == "function" then
			pcall(item.Set, deserializeValue(rawVal))
		end
	end

	return true, decoded
end

function WorkspaceModule:ClearAutoload(): boolean
	if not hasFileIO() then
		return false
	end
	local fnIsFile = getIOFunc("isfile")
	local fnDelFile = getIOFunc("delfile")
	local fnWriteFile = getIOFunc("writefile")
	if fnIsFile(self.AutoloadFile) then
		pcall(function()
			if type(fnDelFile) == "function" then
				fnDelFile(self.AutoloadFile)
			else
				fnWriteFile(self.AutoloadFile, "{}")
			end
		end)
	end
	return true
end

function WorkspaceModule:GetAutoload(): string?
	if not hasFileIO() then
		return nil
	end
	local fnIsFile = getIOFunc("isfile")
	local fnReadFile = getIOFunc("readfile")
	if not fnIsFile(self.AutoloadFile) then
		return nil
	end
	local okRead, raw = pcall(fnReadFile, self.AutoloadFile)
	if not okRead or type(raw) ~= "string" then
		return nil
	end
	local okDecode, decoded = pcall(HttpService.JSONDecode, HttpService, raw)
	if okDecode and type(decoded) == "table" and type(decoded.name) == "string" and decoded.name ~= "" then
		return sanitizeName(decoded.name)
	end
	return nil
end

function WorkspaceModule:SetAutoload(name: string, extraData: { [string]: any }?): boolean
	if not hasFileIO() then
		return false
	end
	self:EnsureDirs()
	local fnWriteFile = getIOFunc("writefile")
	local target = sanitizeName(name)
	local okSave = self:Overwrite(target, extraData)
	if not okSave then
		return false
	end
	local okWrite = pcall(fnWriteFile, self.AutoloadFile, HttpService:JSONEncode({ name = target }))
	return okWrite
end

function WorkspaceModule:Delete(name: string): boolean
	if not hasFileIO() then
		return false
	end
	local fnIsFile = getIOFunc("isfile")
	local fnDelFile = getIOFunc("delfile")
	local fnWriteFile = getIOFunc("writefile")
	local target = sanitizeName(name)
	local path = self:GetConfigPath(target)
	if not fnIsFile(path) then
		return false
	end

	pcall(function()
		if type(fnDelFile) == "function" then
			fnDelFile(path)
		else
			fnWriteFile(path, "")
		end
	end)

	if self:GetAutoload() == target then
		self:ClearAutoload()
	end

	return true
end

function WorkspaceModule:RunAutoload(): (boolean, string?)
	local target = self:GetAutoload()
	if not target then
		return false, nil
	end
	local ok = self:Load(target)
	return ok, target
end

return WorkspaceModule
