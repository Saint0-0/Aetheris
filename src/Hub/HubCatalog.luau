--[[
	Aetheris/Hub/HubCatalog.luau

	Multi-source catalog for the Plugins & Scripts Hub. Sources are isolated,
	timeout guarded, cached on disk and extensible through named providers.
	Fetch, scheduling, JSON and clock adapters are injectable for Lune tests.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

--# selene: allow(undefined_variable)

local HubSchema = require("./HubSchema")

local HubCatalog = {}
HubCatalog.__index = HubCatalog

HubCatalog.DEFAULT_TIMEOUT = 10
HubCatalog.DEFAULT_MAX_CACHE_AGE = 24 * 60 * 60
HubCatalog.MAX_GITHUB_FILES = 20

-- Default adapters ----------------------------------------------------------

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

local function normalizeExecResponse(result)
	if type(result) == "string" then
		return result, { status = 200 }
	elseif type(result) == "table" then
		local status = result.StatusCode or result.statusCode or result.Status or result.status
		if type(result.Success) == "boolean" and not result.Success and status == nil then
			status = 0
		end
		local body = result.Body or result.body
		if body == nil then
			body = result
		end
		if type(body) ~= "string" then
			body = tostring(body)
		end
		return body,
			{
				status = type(status) == "number" and status or 200,
				headers = result.Headers or result.headers,
			}
	end
	return nil, { status = 0, error = "empty response" }
end

local function defaultFetch(url, opts)
	opts = opts or {}
	local headers = opts.Headers or {}
	local requestTable = {
		Url = url,
		Method = "GET",
		Headers = headers,
	}
	local executorFn = nil
	if type(request) == "function" then
		executorFn = request
	elseif type(http_request) == "function" then
		executorFn = http_request
	elseif type(syn) == "table" and type(syn.request) == "function" then
		executorFn = syn.request
	elseif type(http) == "table" and type(http.request) == "function" then
		executorFn = http.request
	end
	if executorFn then
		local ok, result = pcall(executorFn, requestTable)
		if not ok then
			return nil, "request failed: " .. tostring(result)
		end
		local body, meta = normalizeExecResponse(result)
		if body == nil then
			return nil, meta.error or "request failed"
		end
		if meta.status and meta.status >= 400 then
			return nil, "HTTP " .. tostring(meta.status)
		end
		return body, meta
	end
	local ok, service = pcall(function()
		return game:GetService("HttpService")
	end)
	if ok and service then
		local reqOk, response = pcall(function()
			return service:RequestAsync({
				Url = url,
				Method = "GET",
				Headers = headers,
			})
		end)
		if not reqOk then
			return nil, "request failed: " .. tostring(response)
		end
		if type(response) == "table" then
			if response.Success == false or (type(response.StatusCode) == "number" and response.StatusCode >= 400) then
				return nil, "HTTP " .. tostring(response.StatusCode or 0)
			end
			return response.Body or "", { status = response.StatusCode or 200, headers = response.Headers }
		end
		return tostring(response), { status = 200 }
	end
	return nil, "no HTTP API available"
end

local function defaultSpawn(fn)
	if type(task) == "table" and type(task.spawn) == "function" then
		return task.spawn(fn)
	end
	local ok, err = pcall(fn)
	if not ok then
		warn("[HubCatalog] source worker errored: " .. tostring(err))
	end
	return nil
end

local function defaultDelay(fn, seconds)
	if type(task) == "table" and type(task.delay) == "function" then
		return task.delay(seconds, fn)
	end
	return nil
end

local function urlEncodePath(path)
	path = tostring(path or ""):gsub("^/+", "")
	path = path:gsub(" ", "%%20")
	return path
end

local function decodeJson(adapter, text)
	if not adapter or type(adapter.decode) ~= "function" then
		return nil, "JSON decoder unavailable"
	end
	local ok, result = pcall(adapter.decode, text)
	if not ok then
		return nil, "invalid JSON: " .. tostring(result)
	end
	return result
end

local function copyWithKind(entries, kind)
	local out = {}
	for _, entry in ipairs(entries) do
		if type(entry) == "table" then
			local copy = table.clone(entry)
			if copy.Kind == nil then
				copy.Kind = kind
			end
			out[#out + 1] = copy
		else
			out[#out + 1] = entry
		end
	end
	return out
end

local function extractManifestEntries(manifest)
	if type(manifest) ~= "table" then
		return nil, "manifest must be a JSON object or list"
	end
	if next(manifest) == nil then
		return {}
	end
	local entries = {}
	local recognized = false

	local function appendList(list, kind)
		if type(list) ~= "table" then
			return false
		end
		recognized = true
		for _, item in ipairs(list) do
			if kind then
				entries[#entries + 1] = copyWithKind({ item }, kind)[1]
			else
				entries[#entries + 1] = item
			end
		end
		return true
	end

	local pluginList = manifest.plugins or manifest.Plugins
	local scriptList = manifest.scripts or manifest.Scripts
	local uiConfigList = manifest.uiconfigs
		or manifest.UIConfigs
		or manifest.UiConfigs
		or manifest["ui-configs"]
		or manifest["ui_configs"]
	if type(pluginList) == "table" then
		appendList(pluginList, HubSchema.KIND_PLUGIN)
	end
	if type(scriptList) == "table" then
		appendList(scriptList, HubSchema.KIND_SCRIPT)
	end
	if type(uiConfigList) == "table" then
		appendList(uiConfigList, HubSchema.KIND_UICONFIG)
	end
	local items = manifest.items or manifest.Items or manifest.entries or manifest.Entries
	if type(items) == "table" then
		appendList(items, nil)
	end

	local looksLikeEntry = (type(manifest.Name) == "string" or type(manifest.Title) == "string")
		and (
			manifest.Kind ~= nil
			or manifest.Code ~= nil
			or manifest.CodeUrl ~= nil
			or manifest.Config ~= nil
			or manifest.UIConfig ~= nil
		)
	if not recognized and looksLikeEntry then
		entries[1] = manifest
		recognized = true
	end
	if not recognized and #manifest > 0 then
		recognized = true
		for _, item in ipairs(manifest) do
			entries[#entries + 1] = item
		end
	end
	if not recognized then
		-- Empty manifest arrays are valid (an empty catalog).
		if
			type(pluginList) == "table"
			or type(scriptList) == "table"
			or type(uiConfigList) == "table"
			or type(items) == "table"
		then
			return entries
		end
		return nil, "manifest has no plugin, script or uiconfig list"
	end
	return entries
end

-- Built-in providers --------------------------------------------------------

local function runJsonProvider(catalog, source)
	local url = source.Url or source.URL
	if type(url) ~= "string" or url == "" then
		return nil, "Source URL is missing"
	end
	local body, err = catalog:_fetchText(url)
	if not body then
		return nil, err
	end
	local decoded, decodeErr = decodeJson(catalog.Json, body)
	if decoded == nil then
		return nil, decodeErr
	end
	if source.Type == "manifest" then
		return extractManifestEntries(decoded)
	end
	local entries, extractErr = extractManifestEntries(decoded)
	if entries then
		return entries
	end
	if type(decoded) == "table" then
		return decoded
	end
	return nil, extractErr
end

local function runInlineProvider(_, source)
	local data = source.Items or source.Entries or source.Data or source.Items
	if type(data) == "table" then
		local entries, err = extractManifestEntries(data)
		if entries then
			return entries
		end
		if #data > 0 then
			return data
		end
		return nil, err
	end
	return nil, "Inline source has no Items list"
end

local function runGithubProvider(catalog, source)
	local repo = source.Repo or source.Repository
	if type(repo) ~= "string" or not repo:match("^[%w%-_%.]+/[%w%-_%.]+$") then
		return nil, "GitHub Repo must be 'owner/name'"
	end
	local branch = tostring(source.Branch or source.Ref or "main"):gsub(" ", "%%20")
	local paths = source.Paths or source.Files
	if type(paths) == "string" then
		paths = { paths }
	end
	if type(paths) ~= "table" and type(source.Path) == "string" and source.Path ~= "" then
		paths = { source.Path }
	end

	local allEntries = {}
	local failures = {}
	local partialIssues = {}

	local function collectFromBody(body, label)
		local decoded, decodeErr = decodeJson(catalog.Json, body)
		if decoded == nil then
			failures[#failures + 1] = label .. ": " .. tostring(decodeErr)
			return
		end
		local entries, extractErr = extractManifestEntries(decoded)
		if not entries then
			failures[#failures + 1] = label .. ": " .. tostring(extractErr)
			return
		end
		for _, entry in ipairs(entries) do
			allEntries[#allEntries + 1] = entry
		end
	end

	if type(paths) == "table" and #paths > 0 then
		for _, path in ipairs(paths) do
			local url = string.format("https://raw.githubusercontent.com/%s/%s/%s", repo, branch, urlEncodePath(path))
			local body, err = catalog:_fetchText(url)
			if body then
				collectFromBody(body, tostring(path))
			else
				failures[#failures + 1] = tostring(path) .. ": " .. tostring(err)
			end
		end
	else
		local apiUrl = string.format("https://api.github.com/repos/%s/contents?ref=%s", repo, branch)
		local body, err = catalog:_fetchText(apiUrl, { Accept = "application/vnd.github+json" })
		if not body then
			return nil, err
		end
		local listing, decodeErr = decodeJson(catalog.Json, body)
		if type(listing) ~= "table" then
			return nil, "GitHub contents response was not a list" .. (decodeErr and (": " .. decodeErr) or "")
		end
		local count = 0
		for _, entry in ipairs(listing) do
			if type(entry) == "table" and entry.type == "file" and type(entry.name) == "string" then
				local lower = string.lower(entry.name)
				if lower:match("%.json$") and not lower:match("^%.") then
					count += 1
					if count <= HubCatalog.MAX_GITHUB_FILES then
						local download = entry.download_url
						if type(download) ~= "string" or download == "" then
							download = entry.url
						end
						if type(download) == "string" then
							local fileBody, fileErr = catalog:_fetchText(download)
							if fileBody then
								collectFromBody(fileBody, entry.name)
							else
								failures[#failures + 1] = entry.name .. ": " .. tostring(fileErr)
							end
						end
					end
				end
			end
		end
		if count == 0 then
			return {}, nil
		end
	end

	if #failures > 0 and #allEntries == 0 then
		return nil, table.concat(failures, "; ")
	end
	if #failures > 0 then
		partialIssues[#partialIssues + 1] = {
			code = "source-partial",
			source = source.Id,
			message = table.concat(failures, "; "),
		}
	end
	return allEntries, partialIssues
end

local function runCustomProvider(catalog, source)
	local fn = source.Fetch
	if type(fn) ~= "function" then
		fn = catalog.Providers[source.Type]
	end
	if type(fn) ~= "function" then
		return nil, "Unknown source provider '" .. tostring(source.Type) .. "'"
	end
	local ctx = {
		Source = source,
		Now = catalog.Now(),
		AppVersion = catalog.AppVersion,
		GameId = catalog.GameId,
		Json = catalog.Json,
		Fetch = function(url, headers)
			return catalog:_fetchText(url, headers)
		end,
	}
	local ok, entries, issues = pcall(fn, ctx, catalog)
	if not ok then
		return nil, tostring(entries)
	end
	if type(issues) == "table" then
		local cleanIssues = {}
		for _, issue in ipairs(issues) do
			if type(issue) == "table" then
				issue.source = issue.source or source.Id
				cleanIssues[#cleanIssues + 1] = issue
			end
		end
		issues = cleanIssues
	else
		issues = nil
	end
	if entries == nil then
		return nil, tostring(issues or "Provider returned no entries")
	end
	if type(entries) ~= "table" then
		return nil, "Provider entries must be a list"
	end
	return entries, issues
end

local providers = {
	json = runJsonProvider,
	raw = runJsonProvider,
	manifest = runJsonProvider,
	github = runGithubProvider,
	inline = runInlineProvider,
	static = runInlineProvider,
	["local"] = runInlineProvider,
	custom = runCustomProvider,
}

function HubCatalog.RegisterProvider(name, fn)
	if type(name) ~= "string" or name == "" or type(fn) ~= "function" then
		return false
	end
	providers[string.lower(name)] = fn
	return true
end

-- Construction and sources --------------------------------------------------

function HubCatalog.new(opts)
	opts = opts or {}
	local self = setmetatable({}, HubCatalog)
	self.Store = opts.Store
	self.Json = opts.Json or (self.Store and self.Store.Json) or defaultJson()
	self.Fetch = opts.Fetch or defaultFetch
	self.Spawn = opts.Spawn or defaultSpawn
	self.Delay = opts.Delay or defaultDelay
	self.Now = opts.Now or function()
		return os.time()
	end
	self.AppVersion = opts.AppVersion
	self.GameId = opts.GameId
	self.Timeout = opts.Timeout or HubCatalog.DEFAULT_TIMEOUT
	self.MaxCacheAge = opts.MaxCacheAge or HubCatalog.DEFAULT_MAX_CACHE_AGE
	self.Providers = {}
	if type(opts.Providers) == "table" then
		for name, fn in pairs(opts.Providers) do
			if type(name) == "string" and type(fn) == "function" then
				self.Providers[string.lower(name)] = fn
			end
		end
	end
	self.Sources = {}
	self._sourceById = {}
	self._states = {}
	self._invalidSources = {}
	self._issues = {}
	self._defs = {}
	self._status = "idle"
	self._lastUpdated = 0
	self._generation = 0
	self._pending = 0
	self._waiters = {}
	self._memoryCache = {}
	self._lastResult = nil
	self.OnChange = opts.OnChange
	if type(opts.Sources) == "table" then
		for _, sourceDef in ipairs(opts.Sources) do
			self:AddSource(sourceDef, true)
		end
	end
	return self
end

function HubCatalog:_fingerprint(source)
	if type(source.Fingerprint) == "string" and source.Fingerprint ~= "" then
		return source.Fingerprint
	end
	local parts = {
		tostring(source.Type or ""),
		tostring(source.Url or source.URL or ""),
		tostring(source.Repo or source.Repository or ""),
		tostring(source.Branch or source.Ref or ""),
		tostring(source.Path or ""),
	}
	if type(source.Paths) == "table" then
		local copy = {}
		for index, value in ipairs(source.Paths) do
			copy[index] = tostring(value)
		end
		table.insert(parts, table.concat(copy, ","))
	elseif type(source.Files) == "table" then
		local copy = {}
		for index, value in ipairs(source.Files) do
			copy[index] = tostring(value)
		end
		table.insert(parts, table.concat(copy, ","))
	end
	if type(source.Items) == "table" or type(source.Entries) == "table" or type(source.Data) == "table" then
		local inline = source.Items or source.Entries or source.Data
		local encoded
		if self.Json and type(self.Json.encode) == "function" then
			local ok, result = pcall(self.Json.encode, inline)
			if ok and type(result) == "string" then
				encoded = result
			end
		end
		table.insert(parts, encoded or ("inline:" .. tostring(#inline)))
	end
	if type(source.Fetch) == "function" then
		table.insert(parts, "fetch:" .. tostring(source.Name or source.Id))
	end
	return table.concat(parts, "|")
end

function HubCatalog:_normalizeSource(def)
	if type(def) ~= "table" then
		return nil, "Source definition must be a table"
	end
	local id = HubSchema.CleanText(def.Id or def.id or "", 80)
	if id == "" then
		return nil, "Source Id is required"
	end
	local source = table.clone(def)
	source.Id = id
	source.Name = HubSchema.CleanText(def.Name or id, 80)
	local kind = def.Type or def.Provider
	if type(kind) ~= "string" or kind == "" then
		if def.Repo or def.Repository then
			kind = "github"
		elseif def.Url or def.URL then
			kind = "json"
		elseif def.Fetch then
			kind = "custom"
		elseif def.Items or def.Entries or def.Data then
			kind = "inline"
		else
			return nil, "Source Type is required"
		end
	end
	kind = string.lower(HubSchema.Trim(kind))
	if kind == "github" and source.Repo and not source.Repository then
		source.Repository = source.Repo
	end
	if (kind == "json" or kind == "raw" or kind == "manifest") and not source.Url and not source.URL then
		return nil, "Source Url is required"
	end
	if not providers[kind] and not self.Providers[kind] and type(def.Fetch) ~= "function" then
		return nil, "Unknown source type '" .. kind .. "'"
	end
	source.Type = kind
	source.Fingerprint = self:_fingerprint(source)
	return source
end

function HubCatalog:AddSource(def, replace)
	local source, err = self:_normalizeSource(def)
	if not source then
		self._invalidSources[#self._invalidSources + 1] = {
			code = "invalid-source",
			message = tostring(err),
		}
		return nil, err
	end
	local existing = self._sourceById[source.Id]
	if existing and not replace then
		return nil, "duplicate-source"
	end
	if existing then
		for index, current in ipairs(self.Sources) do
			if current.Id == source.Id then
				self.Sources[index] = source
				break
			end
		end
		self._states[source.Id] = nil
	else
		self.Sources[#self.Sources + 1] = source
	end
	self._sourceById[source.Id] = source
	return source
end

function HubCatalog:RemoveSource(id)
	id = tostring(id or "")
	if not self._sourceById[id] then
		return false
	end
	self._sourceById[id] = nil
	self._states[id] = nil
	for index, source in ipairs(self.Sources) do
		if source.Id == id then
			table.remove(self.Sources, index)
			break
		end
	end
	return true
end

function HubCatalog:GetSources()
	return self.Sources
end

function HubCatalog:CacheKey(source)
	return HubSchema.SafeFileName(source.Id) .. "-" .. string.sub(HubSchema.Sha256(source.Fingerprint), 1, 12)
end

function HubCatalog:GetCacheKey(sourceId)
	local source = self._sourceById[sourceId]
	return source and self:CacheKey(source) or nil
end

function HubCatalog:ClearSourceCache(sourceId)
	local source = self._sourceById[sourceId]
	if not source then
		return false
	end
	local key = self:CacheKey(source)
	self._memoryCache[key] = nil
	if self.Store then
		return self.Store:ClearCache(key)
	end
	return true
end

-- Adapter helpers -----------------------------------------------------------

function HubCatalog:_fetchText(url, extraHeaders)
	local requestOpts = {
		Headers = extraHeaders or {},
		Timeout = self.Timeout,
	}
	local ok, body, meta = pcall(self.Fetch, url, requestOpts)
	if not ok then
		return nil, "request failed: " .. tostring(body)
	end
	if body == nil then
		return nil, type(meta) == "string" and meta or "request failed"
	end
	if type(body) == "table" then
		local normalizedBody, normalizedMeta = normalizeExecResponse(body)
		body = normalizedBody
		meta = normalizedMeta
		if not body then
			return nil, (meta and meta.error) or "request failed"
		end
	end
	if type(body) ~= "string" then
		body = tostring(body)
	end
	if type(meta) == "table" then
		local status = meta.status or meta.StatusCode or meta.statusCode or meta.Status
		if type(status) == "number" and status >= 400 then
			return nil, "HTTP " .. tostring(status)
		end
		if meta.ok == false then
			return nil, "request failed"
		end
	end
	return body
end

-- Public fetch bridge for code downloads and source management.
function HubCatalog:FetchText(url, headers)
	if type(url) ~= "string" or not url:match("^https?://") then
		return nil, "FetchText requires an http(s) URL"
	end
	return self:_fetchText(url, headers)
end

function HubCatalog:_readCache(source)
	local key = self:CacheKey(source)
	if self.Store then
		local entry = self.Store:ReadCache(key, source.Fingerprint)
		if type(entry) == "table" and type(entry.data) == "table" and type(entry.data.entries) == "table" then
			return {
				entries = entry.data.entries,
				savedAt = entry.savedAt or 0,
			}
		end
		return nil
	end
	local entry = self._memoryCache[key]
	if type(entry) == "table" and entry.fingerprint == source.Fingerprint and type(entry.entries) == "table" then
		return { entries = entry.entries, savedAt = entry.savedAt or 0 }
	end
	return nil
end

function HubCatalog:_writeCache(source, entries)
	local savedAt = math.floor(self.Now())
	local key = self:CacheKey(source)
	if self.Store then
		local _, err = self.Store:WriteCache(key, { entries = entries }, {
			Fingerprint = source.Fingerprint,
			Source = source.Id,
			SavedAt = savedAt,
		})
		if err then
			return "Could not cache source: " .. tostring(err)
		end
		return nil
	end
	self._memoryCache[key] = {
		fingerprint = source.Fingerprint,
		entries = entries,
		savedAt = savedAt,
	}
	return nil
end

function HubCatalog:_stateFor(source)
	local state = self._states[source.Id]
	if not state then
		state = {
			Id = source.Id,
			Name = source.Name,
			Type = source.Type,
			Status = "idle",
			Loading = false,
			Defs = {},
			Issues = {},
			Error = nil,
			FetchedAt = 0,
			FromCache = false,
			UsedStaleCache = false,
		}
		self._states[source.Id] = state
	end
	return state
end

-- Normalization and result assembly -----------------------------------------

function HubCatalog:_normalizeEntries(source, entries)
	local defs, issues = HubSchema.NormalizeList(entries, {
		SourceId = source.Id,
		Now = self.Now(),
		AppVersion = self.AppVersion,
	})
	for _, issue in ipairs(issues) do
		issue.source = issue.source or source.Id
	end
	return defs, issues
end

function HubCatalog:_mergeDefs()
	local defs = {}
	local issues = {}
	local seenIds = {}
	local seenNames = {}
	for _, issue in ipairs(self._invalidSources or {}) do
		issues[#issues + 1] = issue
	end
	for _, source in ipairs(self.Sources) do
		local state = self._states[source.Id]
		if state then
			for _, issue in ipairs(state.Issues or {}) do
				issues[#issues + 1] = issue
			end
			for _, def in ipairs(state.Defs or {}) do
				local existing = seenIds[def.Id]
				if not existing then
					seenIds[def.Id] = def
					defs[#defs + 1] = def
				else
					local winner = existing
					local newerTime = (def.UpdatedAt or 0) > (existing.UpdatedAt or 0)
					local sameTimeNewerVersion = (def.UpdatedAt or 0) == (existing.UpdatedAt or 0)
						and HubSchema.CompareVersions(def.Version, existing.Version) > 0
					if newerTime or sameTimeNewerVersion then
						winner = def
					end
					if winner ~= existing then
						for index, current in ipairs(defs) do
							if current == existing then
								defs[index] = winner
								break
							end
						end
						seenIds[def.Id] = winner
					end
					issues[#issues + 1] = {
						code = "duplicate-id",
						source = def.Source,
						message = "Duplicate id '" .. def.Id .. "' across sources; kept " .. winner.Name,
					}
				end
			end
		end
	end
	for _, def in ipairs(defs) do
		local key = string.lower(def.Name)
		seenNames[key] = (seenNames[key] or 0) + 1
	end
	for _, def in ipairs(defs) do
		if seenNames[string.lower(def.Name)] > 1 then
			def.DuplicateName = true
		end
	end
	return defs, issues
end

function HubCatalog:_snapshotSources()
	local list = {}
	for _, source in ipairs(self.Sources) do
		local state = self._states[source.Id]
		list[#list + 1] = {
			Id = source.Id,
			Name = source.Name,
			Type = source.Type,
			Status = state and state.Status or "idle",
			Loading = state and state.Loading == true or false,
			Error = state and state.Error or nil,
			FromCache = state and state.FromCache == true or false,
			UsedStaleCache = state and state.UsedStaleCache == true or false,
			FetchedAt = state and state.FetchedAt or 0,
			DefCount = state and #(state.Defs or {}) or 0,
		}
	end
	return list
end

function HubCatalog:_assembleResult(token, cancelled)
	local defs, issues = self:_mergeDefs()
	local sources = self:_snapshotSources()
	local anyError = false
	local anyLoading = false
	local anyCache = false
	local anyFresh = false
	local sourceCount = #self.Sources
	for _, info in ipairs(sources) do
		if info.Status == "error" or info.Status == "timeout" or info.Error ~= nil then
			anyError = true
		end
		if info.Loading then
			anyLoading = true
		end
		if info.FromCache then
			anyCache = true
		end
		if info.Status == "ready" and not info.FromCache then
			anyFresh = true
		end
	end
	local status
	if cancelled then
		status = "cancelled"
	elseif sourceCount == 0 then
		status = "empty"
	elseif anyLoading then
		status = "loading"
	elseif anyError and #defs == 0 and not anyCache then
		status = "error"
	elseif anyError or anyCache and not anyFresh then
		status = "partial"
	else
		status = "ready"
	end
	self._defs = defs
	self._issues = issues
	self._status = status
	local result = {
		generation = token,
		defs = defs,
		issues = issues,
		sources = sources,
		status = status,
		hasErrors = anyError,
		usedCache = anyCache,
		cancelled = cancelled == true,
		fetchedAt = self._lastUpdated,
	}
	self._lastResult = result
	return result
end

function HubCatalog:_flushWaiters(result)
	local waiters = self._waiters
	self._waiters = {}
	for _, fn in ipairs(waiters) do
		local ok, err = pcall(fn, result)
		if not ok then
			warn("[HubCatalog] Refresh callback errored: " .. tostring(err))
		end
	end
end

function HubCatalog:_notify(result)
	if type(self.OnChange) == "function" then
		local ok, err = pcall(self.OnChange, result)
		if not ok then
			warn("[HubCatalog] OnChange callback errored: " .. tostring(err))
		end
	end
end

function HubCatalog:_finalize(token, cancelled)
	if token ~= self._generation then
		return nil
	end
	self._pending = 0
	for _, state in pairs(self._states) do
		state.Loading = false
	end
	if not cancelled then
		self._lastUpdated = math.floor(self.Now())
	end
	local result = self:_assembleResult(token, cancelled)
	self:_flushWaiters(result)
	self:_notify(result)
	return result
end

function HubCatalog:_completeSource(token, state, kind, entries, issues, err)
	if token ~= self._generation or state._done then
		return
	end
	state._done = true
	state.Loading = false
	if kind == "success" then
		state.Status = "ready"
		state.Error = nil
		state.FromCache = false
		state.UsedStaleCache = false
		state.Defs = entries
		state.Issues = issues or {}
		state.FetchedAt = math.floor(self.Now())
	else
		-- Failure: fall back to stale cache when present.
		local cached = state._cacheFallback
		if cached then
			local defs, normIssues = self:_normalizeEntries(state._source, cached.entries)
			state.Status = "error"
			state.Error = err
			state.Defs = defs
			state.Issues = normIssues or {}
			state.FromCache = true
			state.UsedStaleCache = true
			state.FetchedAt = cached.savedAt or 0
		else
			state.Status = kind
			state.Error = err
			state.Defs = {}
			state.Issues = {}
			state.FetchedAt = 0
			state.FromCache = false
			state.UsedStaleCache = false
		end
	end
	self._pending = math.max(0, self._pending - 1)
	local progress = nil
	if type(self._progressCallback) == "function" then
		progress = self._progressCallback
	end
	if progress then
		local ok, perr = pcall(progress, state.Id, state.Status)
		if not ok then
			warn("[HubCatalog] progress callback errored: " .. tostring(perr))
		end
	end
	if self._pending <= 0 then
		self:_finalize(token, false)
	end
end

-- Refresh -------------------------------------------------------------------

function HubCatalog:Refresh(opts, callback)
	if type(opts) == "function" then
		callback = opts
		opts = nil
	end
	opts = opts or {}
	if type(callback) == "function" then
		self._waiters[#self._waiters + 1] = callback
	end
	self._generation += 1
	local token = self._generation
	self._progressCallback = opts.OnProgress
	self._pending = 0
	self._status = "loading"

	local selected = {}
	for _, source in ipairs(self.Sources) do
		if opts.SourceId == nil or opts.SourceId == source.Id then
			selected[#selected + 1] = source
		end
	end
	if #selected == 0 then
		self:_finalize(token, false)
		return token
	end

	local now = math.floor(self.Now())
	local timeoutSeconds = tonumber(opts.Timeout) or self.Timeout
	local maxCacheAge = tonumber(opts.MaxCacheAge) or self.MaxCacheAge

	-- Count every selected source up front so synchronous providers cannot
	-- finish the refresh before later sources have even been scheduled.
	self._pending = #selected

	for _, source in ipairs(selected) do
		local state = self:_stateFor(source)
		state._source = source
		state._done = false
		state._timedOut = false
		state.Loading = true
		state.Status = "loading"
		state.Error = nil
		state._cacheFallback = nil

		local cache = self:_readCache(source)
		state._cacheFallback = cache
		local cacheAge = cache and (now - (cache.savedAt or 0)) or math.huge
		local cacheFresh = cache ~= nil and (cache.savedAt or 0) > 0 and cacheAge <= maxCacheAge

		if cacheFresh and not opts.Force then
			local defs, issues = self:_normalizeEntries(source, cache.entries)
			state._done = true
			state.Status = "ready"
			state.Error = nil
			state.Defs = defs
			state.Issues = issues
			state.FetchedAt = cache.savedAt or 0
			state.FromCache = true
			state.UsedStaleCache = false
			state.Loading = false
			self._pending = math.max(0, self._pending - 1)
		else
			-- Schedule timeout guard first, then the fetch worker.
			local function onTimeout()
				if token ~= self._generation or state._done or state._timedOut then
					return
				end
				state._timedOut = true
				self:_completeSource(
					token,
					state,
					"timeout",
					nil,
					nil,
					"Timed out after " .. tostring(timeoutSeconds) .. "s"
				)
			end
			local delayOk, delayErr = pcall(self.Delay, onTimeout, timeoutSeconds)
			if not delayOk then
				warn("[HubCatalog] delay adapter errored: " .. tostring(delayErr))
			end

			local function worker()
				if token ~= self._generation or state._done or state._timedOut then
					return
				end
				local ok, result, providerIssues = pcall(function()
					local providerFn = providers[source.Type]
					if source.Type == "custom" or not providerFn or self.Providers[source.Type] then
						providerFn = runCustomProvider
					end
					local entries, issues = providerFn(self, source)
					if entries == nil then
						return nil, issues or "Source returned no entries"
					end
					if type(entries) ~= "table" then
						return nil, "Provider entries must be a list"
					end
					return entries, issues
				end)
				if token ~= self._generation or state._done or state._timedOut then
					return
				end
				if not ok then
					self:_completeSource(token, state, "error", nil, nil, tostring(result))
					return
				end
				local entries = result
				if entries == nil then
					self:_completeSource(token, state, "error", nil, nil, tostring(providerIssues or "Source failed"))
					return
				end
				local defs, issues = self:_normalizeEntries(source, entries)
				if type(providerIssues) == "table" then
					for _, issue in ipairs(providerIssues) do
						if type(issue) == "table" then
							issue.source = issue.source or source.Id
							issues[#issues + 1] = issue
						end
					end
				end
				if not opts.NoCache then
					local cacheErr = self:_writeCache(source, entries)
					if cacheErr then
						issues[#issues + 1] = { code = "cache-write", source = source.Id, message = cacheErr }
					end
				end
				if token ~= self._generation or state._done or state._timedOut then
					return
				end
				self:_completeSource(token, state, "success", defs, issues, nil)
			end

			local spawnOk, spawnErr = pcall(self.Spawn, worker)
			if not spawnOk then
				self:_completeSource(token, state, "error", nil, nil, "Spawn failed: " .. tostring(spawnErr))
			end
		end
	end

	if self._pending <= 0 then
		self:_finalize(token, false)
	end
	return token
end

function HubCatalog:HydrateFromCache()
	local changed = false
	for _, source in ipairs(self.Sources) do
		local state = self:_stateFor(source)
		if (not state.Defs or #state.Defs == 0) and state.Status ~= "loading" then
			local cache = self:_readCache(source)
			if cache then
				state._source = source
				local defs, issues = self:_normalizeEntries(source, cache.entries)
				state.Status = "ready"
				state.Error = nil
				state.Defs = defs
				state.Issues = issues
				state.FetchedAt = cache.savedAt or 0
				state.FromCache = true
				state.UsedStaleCache = false
				changed = true
			end
		end
	end
	if changed then
		local result = self:_assembleResult(self._generation, false)
		self:_notify(result)
		return result
	end
	return self._lastResult
end

function HubCatalog:Cancel()
	self._generation += 1
	self._pending = 0
	for _, state in pairs(self._states) do
		if state.Loading then
			state.Loading = false
			state._done = true
			if state.Status == "loading" then
				state.Status = #(state.Defs or {}) > 0 and "ready" or "idle"
			end
		end
	end
	local result = self:_assembleResult(self._generation, true)
	self:_flushWaiters(result)
	return result
end

function HubCatalog:IsLoading()
	return self._pending > 0
end

function HubCatalog:GetDefs()
	return self._defs
end

function HubCatalog:GetIssues()
	return self._issues
end

function HubCatalog:GetStatus()
	return self._status
end

function HubCatalog:GetLastResult()
	return self._lastResult
end

function HubCatalog:GetSourceStates()
	return self:_snapshotSources()
end

function HubCatalog:GetSourceState(id)
	local state = self._states[id]
	if not state then
		return nil
	end
	return {
		Id = state.Id,
		Name = state.Name,
		Type = state.Type,
		Status = state.Status,
		Loading = state.Loading == true,
		Error = state.Error,
		FromCache = state.FromCache == true,
		UsedStaleCache = state.UsedStaleCache == true,
		FetchedAt = state.FetchedAt or 0,
		DefCount = #(state.Defs or {}),
	}
end

return HubCatalog
