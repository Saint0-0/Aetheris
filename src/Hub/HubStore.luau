--[[
	Aetheris/Hub/HubStore.luau

	Persistent storage for the Plugins & Scripts Hub: per-game plugin configs,
	script records, the personal library, source cache and archive. Every
	write is verified and recoverable; filesystem, JSON and clock adapters
	are injectable so the module runs under Lune tests.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

--# selene: allow(undefined_variable)

local HubSchema = require("./HubSchema")

local HubStore = {}
HubStore.__index = HubStore

local function basename(path)
	path = tostring(path or "")
	return path:match("[^/\\]+$") or path
end

local function dirname(path)
	path = tostring(path or "")
	return path:match("^(.*)[/\\][^/\\]+$") or ""
end

local function trimString(text)
	return (tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function ensureJsonName(name)
	name = tostring(name or "")
	name = basename(name)
	if not string.lower(name):match("%.json$") then
		name = name .. ".json"
	end
	name = name:gsub("%.json$", "")
	return HubSchema.SafeFileName(name) .. ".json"
end

local function defaultFs()
	return {
		exists = function(path)
			if type(isfile) == "function" then
				return isfile(path) == true
			end
			return false
		end,
		isFolder = function(path)
			if type(isfolder) == "function" then
				return isfolder(path) == true
			end
			return false
		end,
		read = function(path)
			if type(readfile) ~= "function" then
				return nil, "file API unavailable"
			end
			return readfile(path)
		end,
		write = function(path, content)
			if type(writefile) ~= "function" then
				return nil, "file API unavailable"
			end
			writefile(path, content)
			return true
		end,
		makeFolder = function(path)
			if type(makefolder) ~= "function" then
				return nil, "file API unavailable"
			end
			makefolder(path)
			return true
		end,
		remove = function(path)
			if type(delfile) ~= "function" then
				return nil, "file API unavailable"
			end
			delfile(path)
			return true
		end,
		list = function(path)
			if type(listfiles) ~= "function" then
				return nil
			end
			return listfiles(path)
		end,
		-- Executors rarely expose a working rename; replacement happens through
		-- the verified temp file plus direct path write fallback.
		rename = function()
			return false
		end,
	}
end

local function defaultJson()
	local ok, service = pcall(function()
		return game:GetService("HttpService")
	end)
	if not ok or not service then
		return nil
	end
	return {
		encode = function(value)
			return service:JSONEncode(value)
		end,
		decode = function(text)
			return service:JSONDecode(text)
		end,
	}
end

local function cloneLibrary(library)
	local copy = { SchemaVersion = HubSchema.SCHEMA_VERSION, Items = {} }
	for id, item in pairs(library.Items or {}) do
		local nextItem = {}
		for key, value in pairs(item) do
			if key == "Plugins" then
				local plugins = {}
				for gameId, record in pairs(value) do
					plugins[gameId] = {
						FileName = record.FileName,
						Version = record.Version,
						SavedAt = record.SavedAt,
						UpdatedAt = record.UpdatedAt,
					}
				end
				nextItem.Plugins = plugins
			else
				nextItem[key] = value
			end
		end
		copy.Items[id] = nextItem
	end
	return copy
end

local function ensureItem(library, id, def)
	id = string.lower(tostring(id or ""))
	local item = library.Items[id]
	if not item then
		item = HubSchema.NormalizeLibraryItem(id, { Id = id })
		library.Items[id] = item
	end
	if def then
		if type(def.Name) == "string" and def.Name ~= "" then
			item.Name = def.Name
		end
		if
			def.Kind == HubSchema.KIND_SCRIPT
			or def.Kind == HubSchema.KIND_PLUGIN
			or def.Kind == HubSchema.KIND_UICONFIG
		then
			item.Kind = def.Kind
		end
		if def.Version then
			item.Version = def.Version
		end
	end
	return item
end

local function serializableRecord(record)
	local copy = {}
	for key, value in pairs(record) do
		if key ~= "Def" then
			copy[key] = value
		end
	end
	return copy
end

local function metaFromDef(def)
	return {
		Kind = def.Kind,
		Description = def.Description,
		Author = def.Author,
		Icon = def.Icon,
		Category = def.Category,
		Tags = def.Tags,
		GameIds = def.GameIds,
		Universal = def.Universal,
		AddedAt = def.AddedAt,
		UpdatedAt = def.UpdatedAt,
		MinAppVersion = def.MinAppVersion,
		Changelog = def.Changelog,
		Dependencies = def.Dependencies,
		Aliases = def.Aliases,
		Source = def.Source,
	}
end

local function metadataDef(meta, fields)
	local raw = {}
	if type(meta) == "table" then
		for key, value in pairs(meta) do
			raw[key] = value
		end
	end
	for key, value in pairs(fields) do
		raw[key] = value
	end
	return raw
end

function HubStore.new(opts)
	opts = opts or {}
	local self = setmetatable({}, HubStore)
	self.Root = tostring(opts.Root or "aetheris"):gsub("[/\\]+$", "")
	self.Fs = opts.Fs or defaultFs()
	self.Json = opts.Json or defaultJson()
	self.Now = opts.Now or function()
		return os.time()
	end
	self.GameId = opts.GameId
	self.AppVersion = opts.AppVersion
	self.MaxFileName = opts.MaxFileName or HubSchema.MAX_FILE_NAME
	self._library = nil
	self._writing = {}
	self._debug = {
		Writes = 0,
		AtomicWrites = 0,
		Recoveries = 0,
		Quarantined = 0,
		Errors = 0,
		Removed = 0,
	}
	return self
end

-- Adapter bridges -----------------------------------------------------------

function HubStore:_encode(value)
	if not self.Json or type(self.Json.encode) ~= "function" then
		return nil, "JSON encoder unavailable"
	end
	local ok, result = pcall(self.Json.encode, value)
	if not ok then
		self._debug.Errors += 1
		return nil, "encode-failed: " .. tostring(result)
	end
	if type(result) ~= "string" then
		return nil, "encode-failed"
	end
	return result
end

function HubStore:_decode(text)
	if not self.Json or type(self.Json.decode) ~= "function" then
		return nil, "JSON decoder unavailable"
	end
	local ok, result = pcall(self.Json.decode, text)
	if not ok then
		return nil, tostring(result)
	end
	return result
end

function HubStore:_ensureFolder(path)
	if path == nil or path == "" then
		return true
	end
	if type(self.Fs.isFolder) == "function" then
		local ok, exists = pcall(self.Fs.isFolder, path)
		if ok and exists then
			return true
		end
	end
	if type(self.Fs.makeFolder) ~= "function" then
		return false, "folder API unavailable"
	end
	local ok, result, err = pcall(self.Fs.makeFolder, path)
	if not ok then
		return false, tostring(result)
	end
	if result == false or result == nil and err ~= nil then
		return false, tostring(err or "make-folder-failed")
	end
	return true
end

function HubStore:_readRaw(path)
	local exists = true
	if type(self.Fs.exists) == "function" then
		local ok, present = pcall(self.Fs.exists, path)
		if ok then
			exists = present == true
		end
	end
	if not exists then
		return nil, "missing"
	end
	if type(self.Fs.read) ~= "function" then
		return nil, "read API unavailable"
	end
	local ok, content = pcall(self.Fs.read, path)
	if not ok then
		self._debug.Errors += 1
		return nil, tostring(content)
	end
	if content == nil then
		return nil, "missing"
	end
	if type(content) ~= "string" then
		content = tostring(content)
	end
	return content
end

function HubStore:_writeRaw(path, content)
	if type(self.Fs.write) ~= "function" then
		return nil, "write API unavailable"
	end
	local ok, result, err = pcall(self.Fs.write, path, content)
	if not ok then
		self._debug.Errors += 1
		return nil, tostring(result)
	end
	if result == false or (result == nil and err ~= nil) then
		self._debug.Errors += 1
		return nil, tostring(err or "write-failed")
	end
	return true
end

function HubStore:_remove(path)
	if type(self.Fs.remove) ~= "function" then
		return false, "remove API unavailable"
	end
	local ok, result, err = pcall(self.Fs.remove, path)
	if not ok then
		return false, tostring(result)
	end
	if result == false or (result == nil and err ~= nil) then
		return false, tostring(err or "remove-failed")
	end
	if type(self.Fs.exists) == "function" then
		local eok, present = pcall(self.Fs.exists, path)
		if eok and present == true then
			return false, "remove-failed"
		end
	end
	self._debug.Removed += 1
	return true
end

function HubStore:_listDir(folder)
	if type(self.Fs.list) ~= "function" then
		return nil
	end
	local ok, result = pcall(self.Fs.list, folder)
	if not ok or type(result) ~= "table" then
		return nil
	end
	local names = {}
	for _, entry in ipairs(result) do
		local name = basename(entry)
		if name ~= "" then
			names[#names + 1] = name
		end
	end
	table.sort(names)
	return names
end

function HubStore:_listJsonFiles(folder)
	local names = self:_listDir(folder)
	if not names then
		return nil
	end
	local out = {}
	for _, name in ipairs(names) do
		local lower = string.lower(name)
		if lower:match("%.json$") then
			out[#out + 1] = name
		end
	end
	return out
end

-- Atomic file primitives ----------------------------------------------------

function HubStore:WriteAtomic(path, content)
	if type(path) ~= "string" or path == "" then
		return nil, "invalid path"
	end
	if type(content) ~= "string" then
		return nil, "content must be a string"
	end
	if self._writing[path] then
		return nil, "busy: " .. path
	end
	self._writing[path] = true
	self._debug.Writes += 1

	local function attempt()
		local existing, existingErr = self:_readRaw(path)
		if existing == content then
			return path
		end
		local folder = dirname(path)
		local folderOk, folderErr = self:_ensureFolder(folder)
		if not folderOk then
			return nil, "folder-failed: " .. tostring(folderErr)
		end

		local tmp = path .. ".tmp"
		local bak = path .. ".bak"
		local hadExisting = existing ~= nil
		if hadExisting then
			local bakOk, bakErr = self:_writeRaw(bak, existing)
			if not bakOk then
				return nil, "backup-failed: " .. tostring(bakErr)
			end
		elseif existingErr ~= "missing" and existingErr ~= nil then
			-- Unreadable existing file: keep trying; treating it as missing could
			-- overwrite a permission error silently, so surface it.
			if existingErr ~= "read API unavailable" then
				return nil, "read-failed: " .. tostring(existingErr)
			end
		end

		local writeOk, writeErr = self:_writeRaw(tmp, content)
		if not writeOk then
			return nil, "write-failed: " .. tostring(writeErr)
		end
		local verify, verifyErr = self:_readRaw(tmp)
		if verify ~= content then
			self:_remove(tmp)
			return nil, "verify-failed: " .. tostring(verifyErr or "mismatch")
		end

		local moved = false
		if type(self.Fs.rename) == "function" then
			local rok, result = pcall(self.Fs.rename, tmp, path)
			if rok and result then
				moved = true
			end
		end
		if not moved then
			local finalOk, finalErr = self:_writeRaw(path, content)
			if not finalOk then
				-- Leave the verified .tmp on disk so the next load can recover it.
				return nil, "write-failed: " .. tostring(finalErr)
			end
			self:_remove(tmp)
		end

		local finalRead, finalReadErr = self:_readRaw(path)
		if finalRead ~= content then
			if hadExisting then
				self:_writeRaw(path, existing)
			end
			return nil, "verify-failed: " .. tostring(finalReadErr or "mismatch")
		end

		self:_remove(tmp)
		if hadExisting then
			self:_remove(bak)
		end
		self._debug.AtomicWrites += 1
		return path
	end

	local callOk, result, err = pcall(attempt)
	self._writing[path] = nil
	if not callOk then
		self._debug.Errors += 1
		return nil, tostring(result)
	end
	if result == nil then
		self._debug.Errors += 1
		return nil, err or "write-failed"
	end
	return result
end

function HubStore:Quarantine(path, content)
	if content == nil then
		local raw = self:_readRaw(path)
		content = raw or ""
	end
	local target = path .. ".corrupt"
	local ok, err = self:WriteAtomic(target, content)
	if not ok then
		return nil, "quarantine-failed: " .. tostring(err)
	end
	self:_remove(path .. ".tmp")
	self:_remove(path .. ".bak")
	self:_remove(path)
	self._debug.Quarantined += 1
	return target
end

function HubStore:ReadJson(path)
	if type(path) ~= "string" or path == "" then
		return nil, "invalid path"
	end
	local main, mainErr = self:_readRaw(path)
	local mainExists = main ~= nil or (mainErr ~= nil and mainErr ~= "missing")

	if main ~= nil then
		local decoded, decodeErr = self:_decode(main)
		if type(decoded) == "table" then
			self:_remove(path .. ".tmp")
			self:_remove(path .. ".bak")
			return decoded, { path = path, recovered = false }
		end
		-- Main is valid JSON but not a table, or malformed: try recovery copies.
		for _, suffix in ipairs({ ".tmp", ".bak" }) do
			local candidate = self:_readRaw(path .. suffix)
			if candidate ~= nil then
				local copyValue = self:_decode(candidate)
				if type(copyValue) == "table" then
					local restored = self:WriteAtomic(path, candidate)
					if restored then
						self:_remove(path .. ".tmp")
						self:_remove(path .. ".bak")
						self._debug.Recoveries += 1
						return copyValue,
							{
								path = path,
								recovered = true,
								from = suffix:sub(2),
							}
					end
				end
			end
		end
		local quarantineErr
		local target
		target, quarantineErr = self:Quarantine(path, main)
		self._debug.Errors += 1
		return nil,
			"corrupt",
			{
				path = path,
				quarantined = target,
				reason = tostring(decodeErr or quarantineErr or "invalid JSON"),
			}
	end

	-- Main missing: recover an interrupted first write if a copy exists.
	for _, suffix in ipairs({ ".tmp", ".bak" }) do
		local candidate = self:_readRaw(path .. suffix)
		if candidate ~= nil then
			local copyValue = self:_decode(candidate)
			if type(copyValue) == "table" then
				local restored = self:WriteAtomic(path, candidate)
				if restored then
					self:_remove(path .. ".tmp")
					self:_remove(path .. ".bak")
					self._debug.Recoveries += 1
					return copyValue, {
						path = path,
						recovered = true,
						from = suffix:sub(2),
					}
				end
			end
		end
	end

	if mainExists and mainErr ~= "missing" then
		return nil, mainErr or "read-failed"
	end
	return nil, "missing"
end

-- Paths ---------------------------------------------------------------------

function HubStore:PluginFolder(gameId)
	return self.Root .. "/games/" .. HubSchema.SafeFileName(tostring(gameId)) .. "/plugins"
end

function HubStore:ArchivePluginFolder(gameId)
	return self.Root .. "/archive/games/" .. HubSchema.SafeFileName(tostring(gameId)) .. "/plugins"
end

function HubStore:PluginPath(gameId, fileName)
	return self:PluginFolder(gameId) .. "/" .. ensureJsonName(fileName)
end

function HubStore:ScriptsFolder()
	return self.Root .. "/scripts"
end

function HubStore:ScriptPath(fileName)
	return self:ScriptsFolder() .. "/" .. ensureJsonName(fileName)
end

function HubStore:ArchiveScriptsFolder()
	return self.Root .. "/archive/scripts"
end

function HubStore:ArchiveScriptPath(fileName)
	return self:ArchiveScriptsFolder() .. "/" .. ensureJsonName(fileName)
end

function HubStore:ArchivePluginPath(gameId, fileName)
	return self:ArchivePluginFolder(gameId) .. "/" .. ensureJsonName(fileName)
end

function HubStore:LibraryPath()
	return self.Root .. "/library/library.json"
end

function HubStore:CacheFolder()
	return self.Root .. "/cache/sources"
end

function HubStore:CachePath(key)
	return self:CacheFolder() .. "/" .. HubSchema.SafeFileName(key) .. ".json"
end

function HubStore:PluginFileName(name)
	return HubSchema.SafeFileName(name) .. ".json"
end

-- Personal library ----------------------------------------------------------

function HubStore:LoadLibrary(force)
	if self._library and not force then
		return self._library
	end
	local data = self:ReadJson(self:LibraryPath())
	local library = HubSchema.NormalizeLibrary(data or {})
	self._library = library
	return library
end

function HubStore:GetLibrary()
	return self:LoadLibrary()
end

function HubStore:GetLibraryItem(id)
	if type(id) ~= "string" then
		return nil
	end
	local library = self:LoadLibrary()
	return library.Items[string.lower(id)]
end

function HubStore:_commitLibrary(mutator)
	local current = self:LoadLibrary()
	local pending = cloneLibrary(current)
	local ok, err = mutator(pending)
	if ok == false then
		return nil, err or "library-update-failed"
	end
	local encoded, encodeErr = self:_encode(pending)
	if not encoded then
		return nil, encodeErr
	end
	local writeOk, writeErr = self:WriteAtomic(self:LibraryPath(), encoded)
	if not writeOk then
		return nil, writeErr
	end
	self._library = pending
	return true
end

function HubStore:MarkUsed(id, def)
	id = string.lower(tostring(id or ""))
	if id == "" then
		return nil, "invalid-id"
	end
	local now = math.floor(self.Now())
	return self:_commitLibrary(function(library)
		local item = ensureItem(library, id, def)
		item.LastUsed = now
		if not item.Saved then
			item.Saved = true
			item.SavedAt = now
		end
		item.UpdatedAt = now
	end)
end

function HubStore:SetSaved(id, saved, def)
	id = string.lower(tostring(id or ""))
	if id == "" then
		return nil, "invalid-id"
	end
	saved = saved == true
	local now = math.floor(self.Now())
	return self:_commitLibrary(function(library)
		local existing = library.Items[id]
		if saved then
			local item = ensureItem(library, id, def)
			item.Saved = true
			if item.SavedAt == 0 then
				item.SavedAt = now
			end
			item.UpdatedAt = now
		elseif existing then
			existing.Saved = false
			existing.UpdatedAt = now
			local noPlugins = next(existing.Plugins) == nil
			if not existing.Favorite and existing.LastUsed == 0 and not existing.Installed and noPlugins then
				library.Items[id] = nil
			end
		end
	end)
end

function HubStore:ToggleFavorite(id, def)
	id = string.lower(tostring(id or ""))
	if id == "" then
		return nil, "invalid-id"
	end
	local now = math.floor(self.Now())
	local nextState = false
	local ok, err = self:_commitLibrary(function(library)
		local item = ensureItem(library, id, def)
		item.Favorite = not item.Favorite
		nextState = item.Favorite
		if item.Favorite then
			if not item.Saved then
				item.Saved = true
				item.SavedAt = now
			end
		end
		item.UpdatedAt = now
	end)
	if not ok then
		return nil, err
	end
	return true, nil, nextState
end

function HubStore:GetPluginInstall(id, gameId)
	local item = self:GetLibraryItem(id)
	if not item or gameId == nil then
		return nil
	end
	return item.Plugins[tostring(gameId)]
end

function HubStore:GetScriptInstall(id)
	local item = self:GetLibraryItem(id)
	if not item or not item.Installed then
		return nil
	end
	return item
end

-- Plugins -------------------------------------------------------------------

function HubStore:_findLibraryPluginFile(id, targetGameId)
	local wanted = string.lower(tostring(id or ""))
	for itemId, item in pairs(self:LoadLibrary().Items) do
		local record = item.Plugins[targetGameId]
		if record and (itemId == wanted or string.lower(item.Name or "") == wanted) then
			return record.FileName, itemId
		end
	end
	return nil
end

function HubStore:_allPluginFiles(targetGameId)
	local folder = self:PluginFolder(targetGameId)
	local set = {}
	local order = {}
	local listed = self:_listJsonFiles(folder)
	if listed then
		for _, name in ipairs(listed) do
			if not set[name] then
				set[name] = true
				order[#order + 1] = name
			end
		end
	end
	for _, item in pairs(self:LoadLibrary().Items) do
		local record = item.Plugins[targetGameId]
		if record and record.FileName then
			local name = ensureJsonName(record.FileName)
			if not set[name] then
				set[name] = true
				order[#order + 1] = name
			end
		end
	end
	return order
end

function HubStore:_validatePluginRecord(record, targetGameId)
	if type(record) ~= "table" then
		return nil, "invalid-record", "Plugin file is not a JSON object"
	end
	if type(record.Id) ~= "string" or record.Id == "" then
		return nil, "invalid-record", "Plugin record has no Id"
	end
	if type(record.Name) ~= "string" or record.Name == "" then
		return nil, "invalid-record", "Plugin record has no Name"
	end
	if type(record.Config) ~= "table" then
		return nil, "invalid-record", "Plugin record Config must be a JSON object"
	end
	if record.GameId == nil or tostring(record.GameId) ~= tostring(targetGameId) then
		return nil, "game-mismatch", "Plugin config belongs to another game"
	end
	local rawKind = record.Kind
	if rawKind == nil and type(record.Meta) == "table" then
		rawKind = record.Meta.Kind
	end
	if type(rawKind) ~= "string" then
		rawKind = HubSchema.KIND_PLUGIN
	end
	rawKind = string.lower(trimString(rawKind))
	local kind = HubSchema.KIND_PLUGIN
	if
		rawKind == HubSchema.KIND_UICONFIG
		or rawKind == "ui-config"
		or rawKind == "ui_config"
		or rawKind == "ui config"
	then
		kind = HubSchema.KIND_UICONFIG
	elseif rawKind ~= HubSchema.KIND_PLUGIN then
		return nil, "invalid-kind", "Record must be a plugin or UIConfig"
	end
	local raw = metadataDef(record.Meta, {
		Id = record.Id,
		Name = record.Name,
		Version = record.Version or "0.0.0",
		Kind = kind,
		Config = record.Config,
	})
	local def, err = HubSchema.NormalizeDef(raw, kind)
	if not def then
		return nil, "invalid-record", tostring(err)
	end
	if not HubSchema.GameAllowed(def, targetGameId) then
		return nil, "game-mismatch", "Plugin is not compatible with this game"
	end
	return def
end

function HubStore:InstallPlugin(def, gameId, configOverride)
	if gameId == nil or tostring(gameId) == "" then
		return nil, "missing-game", "A target game ID is required"
	end
	local target = tostring(gameId)
	local norm, normErr = HubSchema.NormalizeDef(def, HubSchema.KIND_PLUGIN)
	if not norm then
		return nil, "invalid-def", normErr or "Invalid plugin definition"
	end
	if norm.Kind ~= HubSchema.KIND_PLUGIN and norm.Kind ~= HubSchema.KIND_UICONFIG then
		return nil, "invalid-kind", "Expected a plugin or UIConfig definition"
	end
	if not HubSchema.GameAllowed(norm, target) then
		return nil, "game-mismatch", "This plugin is not compatible with this game"
	end
	local okCompat, compatReason = HubSchema.IsCompatible(norm, {
		GameId = target,
		AppVersion = self.AppVersion,
	})
	if not okCompat then
		return nil, "incompatible", compatReason or "Incompatible plugin"
	end
	if configOverride ~= nil and type(configOverride) ~= "table" then
		return nil, "invalid-config", "Plugin config must be a JSON object"
	end

	local fileName = self:PluginFileName(norm.Name)
	local path = self:PluginFolder(target) .. "/" .. fileName
	local existingRecord = self:ReadJson(path)
	local existingItem = self:GetLibraryItem(norm.Id)
	local previousFile = existingItem and existingItem.Plugins[target] and existingItem.Plugins[target].FileName

	-- Filename collision guard against other items tracked in the library.
	for otherId, item in pairs(self:LoadLibrary().Items) do
		if otherId ~= norm.Id then
			local otherRecord = item.Plugins[target]
			if otherRecord and ensureJsonName(otherRecord.FileName) == fileName then
				return nil, "duplicate-name", "Another plugin already uses this config filename"
			end
		end
	end
	if type(existingRecord) == "table" and existingRecord.Id ~= nil then
		if string.lower(tostring(existingRecord.Id)) ~= norm.Id then
			return nil, "duplicate-name", "Another plugin already uses this config filename"
		end
	end

	local now = math.floor(self.Now())
	local config
	if configOverride ~= nil then
		config = configOverride
	elseif type(existingRecord) == "table" and type(existingRecord.Config) == "table" then
		config = existingRecord.Config
	else
		config = norm.Config or {}
	end
	if norm.Kind == HubSchema.KIND_UICONFIG then
		local normalizedConfig, configErr = HubSchema.NormalizeUIConfigConfig(config)
		if not normalizedConfig then
			return nil, "invalid-config", configErr
		end
		config = normalizedConfig
	end

	local savedAt = (type(existingRecord) == "table" and type(existingRecord.SavedAt) == "number")
			and existingRecord.SavedAt
		or now
	local record = {
		SchemaVersion = HubSchema.SCHEMA_VERSION,
		Id = norm.Id,
		Name = norm.Name,
		Kind = norm.Kind,
		Version = norm.Version,
		GameId = target,
		SavedAt = savedAt,
		UpdatedAt = now,
		Config = config,
		Meta = metaFromDef(norm),
	}
	local encoded, encodeErr = self:_encode(record)
	if not encoded then
		return nil, "encode-failed", encodeErr
	end
	local written, writeErr = self:WriteAtomic(path, encoded)
	if not written then
		return nil, "write-failed", writeErr
	end

	local libOk, libErr = self:_commitLibrary(function(library)
		local item = ensureItem(library, norm.Id, norm)
		item.Plugins[target] = {
			FileName = fileName,
			Version = norm.Version,
			SavedAt = savedAt,
			UpdatedAt = now,
		}
		item.Saved = true
		if item.SavedAt == 0 then
			item.SavedAt = now
		end
		item.UpdatedAt = now
	end)
	if not libOk then
		return nil, "library-failed", libErr
	end

	if previousFile then
		local oldName = ensureJsonName(previousFile)
		if oldName ~= fileName then
			self:_remove(self:PluginFolder(target) .. "/" .. oldName)
		end
	end

	record.Def = norm
	return record, path
end

function HubStore:UpdatePlugin(def, gameId, configOverride)
	return self:InstallPlugin(def, gameId, configOverride)
end

HubStore.SavePlugin = HubStore.InstallPlugin

function HubStore:LoadPlugin(gameId, idOrName)
	if gameId == nil then
		return nil, "missing-game"
	end
	local target = tostring(gameId)
	local wanted = string.lower(tostring(idOrName or ""))
	if wanted == "" then
		return nil, "invalid-id"
	end

	local candidateNames = {}
	local seen = {}
	local function addCandidate(name)
		name = ensureJsonName(name)
		if name and not seen[name] then
			seen[name] = true
			candidateNames[#candidateNames + 1] = name
		end
	end
	if wanted:match("%.json$") then
		addCandidate(wanted)
	end
	local tracked = self:_findLibraryPluginFile(wanted, target)
	if tracked then
		addCandidate(tracked)
	end
	if not tracked and not wanted:match("%.json$") then
		addCandidate(self:PluginFileName(idOrName))
	end
	local listed = self:_listJsonFiles(self:PluginFolder(target))
	if listed then
		for _, name in ipairs(listed) do
			addCandidate(name)
		end
	end

	local folder = self:PluginFolder(target)
	for _, name in ipairs(candidateNames) do
		local path = folder .. "/" .. name
		local data = self:ReadJson(path)
		if type(data) == "table" then
			local def, code, reason = self:_validatePluginRecord(data, target)
			if def then
				if
					def.Id == wanted
					or string.lower(def.Name) == wanted
					or string.lower(data.Name) == wanted
					or (wanted:match("%.json$") and name == ensureJsonName(wanted))
				then
					data.Def = def
					return data, path
				end
			elseif code == "game-mismatch" then
				-- Only report a mismatch if this file is the one being requested.
				if wanted:match("%.json$") or (type(data.Id) == "string" and string.lower(data.Id) == wanted) then
					return nil, code, reason
				end
			end
		end
	end
	return nil, "not-found"
end

function HubStore:GetPlugin(gameId, idOrName)
	return self:LoadPlugin(gameId, idOrName)
end

function HubStore:SavePluginConfig(gameId, idOrName, config)
	if type(config) ~= "table" then
		return nil, "invalid-config", "Plugin config must be a JSON object"
	end
	local record, pathOrErr = self:LoadPlugin(gameId, idOrName)
	if not record then
		return nil, pathOrErr
	end
	local target = tostring(gameId)
	local now = math.floor(self.Now())
	local kind = (type(record.Def) == "table" and record.Def.Kind) or record.Kind or HubSchema.KIND_PLUGIN
	if kind == HubSchema.KIND_UICONFIG then
		local normalizedConfig, configErr = HubSchema.NormalizeUIConfigConfig(config)
		if not normalizedConfig then
			return nil, "invalid-config", configErr
		end
		config = normalizedConfig
	end
	record.Config = config
	if type(record.Kind) ~= "string" then
		record.Kind = kind
	end
	record.UpdatedAt = now
	local encoded, encodeErr = self:_encode(serializableRecord(record))
	if not encoded then
		return nil, "encode-failed", encodeErr
	end
	local written, writeErr = self:WriteAtomic(pathOrErr, encoded)
	if not written then
		return nil, "write-failed", writeErr
	end
	local libOk, libErr = self:_commitLibrary(function(library)
		local item = ensureItem(library, record.Id, record.Def)
		local install = item.Plugins[target]
		if install then
			install.Version = record.Version
			install.UpdatedAt = now
		end
		item.UpdatedAt = now
	end)
	if not libOk then
		return nil, "library-failed", libErr
	end
	return record, pathOrErr
end

function HubStore:_listPluginFolderRecords(gameId)
	if gameId == nil then
		return {}, { { code = "missing-game", message = "A game ID is required" } }
	end
	local target = tostring(gameId)
	local records = {}
	local issues = {}
	local folder = self:PluginFolder(target)
	for _, name in ipairs(self:_allPluginFiles(target)) do
		local data, meta = self:ReadJson(folder .. "/" .. name)
		if type(data) == "table" then
			local def, code, reason = self:_validatePluginRecord(data, target)
			if def then
				data.Def = def
				records[#records + 1] = data
			else
				issues[#issues + 1] = {
					code = code or "invalid-record",
					file = name,
					message = tostring(reason or "Invalid plugin file"),
				}
			end
		elseif meta == "corrupt" then
			issues[#issues + 1] = {
				code = "corrupt",
				file = name,
				message = "Plugin file was corrupted and quarantined",
			}
		end
	end
	table.sort(records, function(a, b)
		return string.lower(a.Name or "") < string.lower(b.Name or "")
	end)
	return records, issues
end

local function filterRecordsByKind(records, kind)
	local out = {}
	for _, record in ipairs(records) do
		local recordKind = record.Def and record.Def.Kind or record.Kind
		if recordKind == kind then
			out[#out + 1] = record
		end
	end
	return out
end

function HubStore:ListPlugins(gameId)
	local records, issues = self:_listPluginFolderRecords(gameId)
	return filterRecordsByKind(records, HubSchema.KIND_PLUGIN), issues
end

function HubStore:ListUIConfigs(gameId)
	local records, issues = self:_listPluginFolderRecords(gameId)
	return filterRecordsByKind(records, HubSchema.KIND_UICONFIG), issues
end

function HubStore:RemovePlugin(gameId, idOrName, opts)
	opts = opts or {}
	if gameId == nil then
		return nil, "missing-game"
	end
	local target = tostring(gameId)
	local record, pathOrErr = self:LoadPlugin(target, idOrName)
	if not record then
		return nil, pathOrErr
	end
	local path = pathOrErr
	local fileName = basename(path)
	if opts.Archive ~= false then
		local encoded, encodeErr = self:_encode(serializableRecord(record))
		if not encoded then
			return nil, "encode-failed", encodeErr
		end
		local archivePath = self:ArchivePluginPath(target, fileName)
		local archived, archiveErr = self:WriteAtomic(archivePath, encoded)
		if not archived then
			return nil, "archive-failed", archiveErr
		end
	end
	local removed, removeErr = self:_remove(path)
	if not removed then
		return nil, "remove-failed", removeErr
	end
	local libOk, libErr = self:_commitLibrary(function(library)
		local item = library.Items[record.Id]
		if item then
			item.Plugins[target] = nil
			item.UpdatedAt = math.floor(self.Now())
		end
	end)
	if not libOk then
		return nil, "library-failed", libErr
	end
	return true
end

function HubStore:RestorePlugin(gameId, fileName)
	if gameId == nil then
		return nil, "missing-game"
	end
	local target = tostring(gameId)
	local safeName = ensureJsonName(fileName)
	local archivePath = self:ArchivePluginPath(target, safeName)
	local data = self:ReadJson(archivePath)
	if type(data) ~= "table" then
		return nil, "not-found"
	end
	local def, code, reason = self:_validatePluginRecord(data, target)
	if not def then
		return nil, code or "invalid-record", reason
	end
	local encoded, encodeErr = self:_encode(data)
	if not encoded then
		return nil, "encode-failed", encodeErr
	end
	local activePath = self:PluginPath(target, safeName)
	local written, writeErr = self:WriteAtomic(activePath, encoded)
	if not written then
		return nil, "write-failed", writeErr
	end
	local now = math.floor(self.Now())
	data.Def = def
	local libOk, libErr = self:_commitLibrary(function(library)
		local item = ensureItem(library, def.Id, def)
		item.Plugins[target] = {
			FileName = safeName,
			Version = def.Version,
			SavedAt = type(data.SavedAt) == "number" and data.SavedAt or now,
			UpdatedAt = now,
		}
		item.Saved = true
		if item.SavedAt == 0 then
			item.SavedAt = now
		end
		item.UpdatedAt = now
	end)
	if not libOk then
		return nil, "library-failed", libErr
	end
	self:_remove(archivePath)
	return data, activePath
end

function HubStore:ListArchivedPlugins(gameId)
	if gameId == nil then
		return {}
	end
	local listed = self:_listJsonFiles(self:ArchivePluginFolder(gameId))
	return listed or {}
end

function HubStore:ListInstalledPlugins(gameId)
	local records = self:ListPlugins(gameId)
	return records
end

-- Scripts -------------------------------------------------------------------

function HubStore:_scriptPathFor(idOrName)
	local wanted = string.lower(tostring(idOrName or ""))
	if wanted == "" then
		return nil
	end
	local names = {}
	local seen = {}
	local function add(name)
		name = ensureJsonName(name)
		if name and not seen[name] then
			seen[name] = true
			names[#names + 1] = name
		end
	end
	if wanted:match("%.json$") then
		add(wanted)
	end
	for itemId, item in pairs(self:LoadLibrary().Items) do
		if item.Kind == HubSchema.KIND_SCRIPT and item.FileName then
			if itemId == wanted or string.lower(item.Name or "") == wanted then
				add(item.FileName)
			end
		end
	end
	add(self:ScriptPath(idOrName))
	local listed = self:_listJsonFiles(self:ScriptsFolder())
	if listed then
		for _, name in ipairs(listed) do
			add(name)
		end
	end
	return names
end

function HubStore:_validateScriptRecord(record, opts)
	opts = opts or {}
	if type(record) ~= "table" then
		return nil, nil, "invalid-record", "Script file is not a JSON object"
	end
	if type(record.Id) ~= "string" or record.Id == "" then
		return nil, nil, "invalid-record", "Script record has no Id"
	end
	if type(record.Name) ~= "string" or record.Name == "" then
		return nil, nil, "invalid-record", "Script record has no Name"
	end
	if type(record.Code) ~= "string" or record.Code == "" then
		return nil, nil, "invalid-record", "Script record has no Code"
	end
	if type(record.Checksum) ~= "string" then
		return nil, nil, "integrity-mismatch", "Script record has no checksum"
	end
	local computed = HubSchema.Sha256(record.Code)
	if string.lower(record.Checksum) ~= computed then
		return nil, nil, "integrity-mismatch", "Script code does not match its stored checksum"
	end
	local raw = metadataDef(record.Meta, {
		Id = record.Id,
		Name = record.Name,
		Version = record.Version or "0.0.0",
		Kind = HubSchema.KIND_SCRIPT,
		Code = record.Code,
		Checksum = computed,
	})
	local def, err = HubSchema.NormalizeDef(raw, HubSchema.KIND_SCRIPT)
	if not def then
		return nil, nil, "invalid-record", tostring(err)
	end
	if def.Kind ~= HubSchema.KIND_SCRIPT then
		return nil, nil, "invalid-record", "Expected a script record"
	end
	if opts.GameId ~= nil or opts.AppVersion ~= nil then
		local compatible, reason = HubSchema.IsCompatible(def, opts)
		if not compatible then
			return nil, nil, "incompatible", reason or "Incompatible script"
		end
	end
	return def, computed
end

function HubStore:InstallScript(def, opts)
	opts = opts or {}
	local raw = def
	if opts.Code ~= nil and type(def) == "table" then
		raw = {}
		for key, value in pairs(def) do
			raw[key] = value
		end
		raw.Code = opts.Code
		raw.CodeUrl = nil
	end
	local norm, normErr = HubSchema.NormalizeDef(raw, HubSchema.KIND_SCRIPT)
	if not norm then
		return nil, "invalid-def", normErr or "Invalid script definition"
	end
	if norm.Kind ~= HubSchema.KIND_SCRIPT then
		return nil, "invalid-kind", "Expected a script definition"
	end
	if type(norm.Code) ~= "string" or norm.Code == "" then
		return nil, "code-required", "Script code has not been downloaded"
	end
	local ctxGame = opts.GameId
	if ctxGame == nil then
		ctxGame = self.GameId
	end
	local ctxVersion = opts.AppVersion
	if ctxVersion == nil then
		ctxVersion = self.AppVersion
	end
	if ctxGame ~= nil or ctxVersion ~= nil then
		local compatible, reason = HubSchema.IsCompatible(norm, {
			GameId = ctxGame,
			AppVersion = ctxVersion,
		})
		if not compatible then
			return nil, "incompatible", reason or "Incompatible script"
		end
	end
	local checksum = HubSchema.Sha256(norm.Code)
	if norm.Checksum and norm.Checksum ~= checksum then
		return nil, "checksum-mismatch", "Script checksum does not match the manifest"
	end

	local fileName = self:PluginFileName(norm.Name)
	local path = self:ScriptsFolder() .. "/" .. fileName
	local existingData = self:ReadJson(path)
	if type(existingData) == "table" and existingData.Id ~= nil then
		if string.lower(tostring(existingData.Id)) ~= norm.Id then
			return nil, "duplicate-name", "Another script already uses this filename"
		end
	end
	for otherId, item in pairs(self:LoadLibrary().Items) do
		if otherId ~= norm.Id and item.Kind == HubSchema.KIND_SCRIPT and item.FileName then
			if ensureJsonName(item.FileName) == fileName then
				return nil, "duplicate-name", "Another script already uses this filename"
			end
		end
	end

	local install = self:GetLibraryItem(norm.Id)
	local installedVersion = install and install.Installed and (install.InstalledVersion or install.Version) or nil
	local installedHash = install and install.Installed and install.CodeHash or nil
	if installedVersion and not opts.AllowDowngrade and not opts.Force then
		local cmp = HubSchema.CompareVersions(norm.Version, installedVersion)
		if cmp < 0 then
			return nil, "downgrade", "A newer version is already installed"
		elseif cmp == 0 and installedHash and installedHash ~= checksum then
			return nil, "version-conflict", "Same version is installed with different code"
		end
	end
	-- Also guard a stale/orphan file with the same ID but a newer version.
	if type(existingData) == "table" and string.lower(tostring(existingData.Id)) == norm.Id then
		local fileVersion = type(existingData.Version) == "string" and existingData.Version or nil
		if fileVersion and not opts.AllowDowngrade and not opts.Force then
			local cmp = HubSchema.CompareVersions(norm.Version, fileVersion)
			if cmp < 0 then
				return nil, "downgrade", "A newer version is already installed"
			elseif cmp == 0 and type(existingData.Checksum) == "string" and existingData.Checksum ~= checksum then
				return nil, "version-conflict", "Same version is installed with different code"
			end
		end
	end

	local now = math.floor(self.Now())
	local previousFile = install and install.FileName
	local record = {
		SchemaVersion = HubSchema.SCHEMA_VERSION,
		Id = norm.Id,
		Name = norm.Name,
		Version = norm.Version,
		InstalledAt = now,
		UpdatedAt = now,
		Checksum = checksum,
		Code = norm.Code,
		Meta = metaFromDef(norm),
	}
	local encoded, encodeErr = self:_encode(record)
	if not encoded then
		return nil, "encode-failed", encodeErr
	end
	local written, writeErr = self:WriteAtomic(path, encoded)
	if not written then
		return nil, "write-failed", writeErr
	end
	local libOk, libErr = self:_commitLibrary(function(library)
		local item = ensureItem(library, norm.Id, norm)
		item.Installed = true
		item.FileName = fileName
		item.CodeHash = checksum
		item.InstalledVersion = norm.Version
		item.InstalledAt = now
		item.Version = norm.Version
		item.Saved = true
		if item.SavedAt == 0 then
			item.SavedAt = now
		end
		item.UpdatedAt = now
	end)
	if not libOk then
		return nil, "library-failed", libErr
	end
	if previousFile then
		local oldName = ensureJsonName(previousFile)
		if oldName ~= fileName then
			self:_remove(self:ScriptsFolder() .. "/" .. oldName)
		end
	end
	record.Def = norm
	return record, path
end

function HubStore:UpdateScript(def, opts)
	return self:InstallScript(def, opts)
end

function HubStore:LoadScript(idOrName)
	local wanted = string.lower(tostring(idOrName or ""))
	if wanted == "" then
		return nil, "invalid-id"
	end
	local candidates = self:_scriptPathFor(wanted)
	if not candidates then
		return nil, "not-found"
	end
	for _, name in ipairs(candidates) do
		local path = self:ScriptsFolder() .. "/" .. name
		local data = self:ReadJson(path)
		if type(data) == "table" then
			local def, checksum, code, reason = self:_validateScriptRecord(data, {})
			if def then
				if
					def.Id == wanted
					or string.lower(def.Name) == wanted
					or string.lower(data.Name or "") == wanted
					or (wanted:match("%.json$") and name == ensureJsonName(wanted))
				then
					data.Checksum = checksum
					data.Def = def
					return data, path
				end
			elseif code == "integrity-mismatch" then
				if
					type(data.Id) == "string"
					and (string.lower(data.Id) == wanted or string.lower(tostring(data.Name or "")) == wanted)
				then
					return nil, code, reason
				end
			end
		end
	end
	return nil, "not-found"
end

function HubStore:GetScript(idOrName)
	return self:LoadScript(idOrName)
end

function HubStore:ListScripts()
	local records = {}
	local issues = {}
	local folder = self:ScriptsFolder()
	local names = {}
	local seen = {}
	local listed = self:_listJsonFiles(folder)
	if listed then
		for _, name in ipairs(listed) do
			if not seen[name] then
				seen[name] = true
				names[#names + 1] = name
			end
		end
	end
	for _, item in pairs(self:LoadLibrary().Items) do
		if item.Kind == HubSchema.KIND_SCRIPT and item.FileName then
			local name = ensureJsonName(item.FileName)
			if not seen[name] then
				seen[name] = true
				names[#names + 1] = name
			end
		end
	end
	for _, name in ipairs(names) do
		local data, meta = self:ReadJson(folder .. "/" .. name)
		if type(data) == "table" then
			local def, checksum, code, reason = self:_validateScriptRecord(data, {})
			if def then
				data.Checksum = checksum
				data.Def = def
				records[#records + 1] = data
			else
				issues[#issues + 1] = {
					code = code or "invalid-record",
					file = name,
					message = tostring(reason or "Invalid script file"),
				}
			end
		elseif meta == "corrupt" then
			issues[#issues + 1] = {
				code = "corrupt",
				file = name,
				message = "Script file was corrupted and quarantined",
			}
		end
	end
	table.sort(records, function(a, b)
		return string.lower(a.Name or "") < string.lower(b.Name or "")
	end)
	return records, issues
end

function HubStore:RemoveScript(idOrName, opts)
	opts = opts or {}
	local record, pathOrErr = self:LoadScript(idOrName)
	if not record then
		return nil, pathOrErr
	end
	local path = pathOrErr
	local fileName = basename(path)
	if opts.Archive ~= false then
		local encoded, encodeErr = self:_encode(serializableRecord(record))
		if not encoded then
			return nil, "encode-failed", encodeErr
		end
		local archived, archiveErr = self:WriteAtomic(self:ArchiveScriptPath(fileName), encoded)
		if not archived then
			return nil, "archive-failed", archiveErr
		end
	end
	local removed, removeErr = self:_remove(path)
	if not removed then
		return nil, "remove-failed", removeErr
	end
	local libOk, libErr = self:_commitLibrary(function(library)
		local item = library.Items[record.Id]
		if item then
			item.Installed = false
			item.FileName = nil
			item.InstalledVersion = nil
			item.CodeHash = nil
			item.UpdatedAt = math.floor(self.Now())
		end
	end)
	if not libOk then
		return nil, "library-failed", libErr
	end
	return true
end

function HubStore:RestoreScript(fileName)
	local safeName = ensureJsonName(fileName)
	local archivePath = self:ArchiveScriptPath(safeName)
	local data = self:ReadJson(archivePath)
	if type(data) ~= "table" then
		return nil, "not-found"
	end
	local def, checksum, code, reason = self:_validateScriptRecord(data, {})
	if not def then
		return nil, code or "invalid-record", reason
	end
	local encoded, encodeErr = self:_encode(data)
	if not encoded then
		return nil, "encode-failed", encodeErr
	end
	local activePath = self:ScriptsFolder() .. "/" .. safeName
	local written, writeErr = self:WriteAtomic(activePath, encoded)
	if not written then
		return nil, "write-failed", writeErr
	end
	local now = math.floor(self.Now())
	data.Checksum = checksum
	data.Def = def
	local libOk, libErr = self:_commitLibrary(function(library)
		local item = ensureItem(library, def.Id, def)
		item.Installed = true
		item.FileName = safeName
		item.InstalledVersion = def.Version
		item.CodeHash = checksum
		item.InstalledAt = now
		item.Saved = true
		if item.SavedAt == 0 then
			item.SavedAt = now
		end
		item.UpdatedAt = now
	end)
	if not libOk then
		return nil, "library-failed", libErr
	end
	self:_remove(archivePath)
	return data, activePath
end

function HubStore:ListArchivedScripts()
	local listed = self:_listJsonFiles(self:ArchiveScriptsFolder())
	return listed or {}
end

-- Source cache --------------------------------------------------------------

function HubStore:WriteCache(key, payload, meta)
	meta = meta or {}
	local record = {
		SchemaVersion = HubSchema.SCHEMA_VERSION,
		Key = tostring(key),
		Fingerprint = meta.Fingerprint,
		Source = meta.Source,
		SavedAt = type(meta.SavedAt) == "number" and meta.SavedAt or math.floor(self.Now()),
		Data = payload,
	}
	local encoded, encodeErr = self:_encode(record)
	if not encoded then
		return nil, encodeErr
	end
	local path = self:CachePath(key)
	local written, writeErr = self:WriteAtomic(path, encoded)
	if not written then
		return nil, writeErr
	end
	return path
end

function HubStore:ReadCache(key, fingerprint)
	local path = self:CachePath(key)
	local data = self:ReadJson(path)
	if type(data) ~= "table" then
		return nil, "missing"
	end
	if data.Key ~= nil and tostring(data.Key) ~= tostring(key) then
		return nil, "key-mismatch"
	end
	if fingerprint ~= nil and data.Fingerprint ~= fingerprint then
		return nil, "stale"
	end
	if type(data.Data) ~= "table" then
		return nil, "invalid-cache"
	end
	return {
		data = data.Data,
		savedAt = type(data.SavedAt) == "number" and data.SavedAt or 0,
		fingerprint = data.Fingerprint,
		source = data.Source,
	},
		path
end

function HubStore:ClearCache(key)
	if key then
		local ok, err = self:_remove(self:CachePath(key))
		return ok, err
	end
	local listed = self:_listJsonFiles(self:CacheFolder())
	if not listed then
		return false, "list API unavailable"
	end
	for _, name in ipairs(listed) do
		self:_remove(self:CacheFolder() .. "/" .. name)
	end
	return true
end

function HubStore:GetDebugStats()
	local library = self:LoadLibrary()
	local itemCount = 0
	for _ in pairs(library.Items) do
		itemCount += 1
	end
	return {
		Writes = self._debug.Writes,
		AtomicWrites = self._debug.AtomicWrites,
		Recoveries = self._debug.Recoveries,
		Quarantined = self._debug.Quarantined,
		Errors = self._debug.Errors,
		Removed = self._debug.Removed,
		LibraryItems = itemCount,
		Root = self.Root,
	}
end

return HubStore
