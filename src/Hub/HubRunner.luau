--[[
	Aetheris/Hub/HubRunner.luau

	Consent-gated script runner for the Plugins & Scripts Hub. Scripts only
	execute after an explicit per-id, per-code-hash grant; compatibility,
	minimum app version and checksum are verified before compile, and compile
	or runtime failures are captured with their phase, message and traceback.
	Loaders, scheduling and cancellation are injectable for Lune tests.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

--# selene: allow(undefined_variable)

local HubSchema = require("./HubSchema")

local HubRunner = {}
HubRunner.__index = HubRunner

local VALID_STATES = {
	idle = true,
	running = true,
	error = true,
	stopped = true,
	completed = true,
}

-- Default adapters ----------------------------------------------------------

local function defaultLoadString()
	if type(loadstring) == "function" then
		return function(code, chunkName)
			return loadstring(code, chunkName)
		end
	end
	if type(load) == "function" then
		return function(code, chunkName)
			return load(code, chunkName)
		end
	end
	return function()
		return nil, "loadstring is unavailable in this environment"
	end
end

local function defaultSpawn(fn)
	local thread = coroutine.create(fn)
	if type(task) == "table" and type(task.spawn) == "function" then
		local ok = pcall(task.spawn, thread)
		if not ok then
			-- Fall back to resuming directly; errors inside fn are xpcall'd.
			pcall(coroutine.resume, thread)
		end
		return thread
	end
	local ok, err = pcall(coroutine.resume, thread)
	if not ok then
		warn("[HubRunner] spawn failed: " .. tostring(err))
	end
	return thread
end

local function defaultCancel(token)
	if token == nil then
		return false
	end
	local cancelled = false
	if type(task) == "table" and type(task.cancel) == "function" then
		local ok, result = pcall(task.cancel, token)
		if ok and result ~= false then
			cancelled = true
		end
	end
	if type(coroutine) == "table" and type(coroutine.close) == "function" then
		local ok, result = pcall(coroutine.close, token)
		if ok and result ~= false then
			cancelled = true
		end
	end
	return cancelled
end

local function safeTraceback(message)
	if type(debug) == "table" and type(debug.traceback) == "function" then
		local ok, trace = pcall(debug.traceback, tostring(message))
		if ok and type(trace) == "string" then
			return trace
		end
	end
	return ""
end

local function cloneState(state)
	if type(state) ~= "table" then
		return nil
	end
	return table.clone(state)
end

local function defaultState(id)
	return {
		Id = id,
		Name = id,
		Status = "idle",
		Phase = nil,
		Message = nil,
		Trace = nil,
		StartedAt = 0,
		FinishedAt = 0,
		Version = nil,
		CodeHash = nil,
	}
end

-- Construction --------------------------------------------------------------

function HubRunner.new(opts)
	opts = opts or {}
	local self = setmetatable({}, HubRunner)
	self.LoadString = opts.LoadString or defaultLoadString()
	self.Spawn = opts.Spawn or defaultSpawn
	self.Cancel = opts.Cancel or defaultCancel
	self.Now = opts.Now or function()
		return os.time()
	end
	self.AppVersion = opts.AppVersion
	self.GameId = opts.GameId
	self.OnChange = opts.OnChange
	self._states = {}
	self._running = {}
	self._consents = {}
	self._runCounter = 0
	self._destroyed = false
	return self
end

-- Helpers -------------------------------------------------------------------

local function resolveDefAndCode(def, opts)
	opts = opts or {}
	local raw = def
	if type(def) == "table" and type(def.Def) == "table" then
		raw = def.Def
	end
	if type(raw) ~= "table" then
		return nil, nil, "invalid-def", "Script definition must be a table"
	end
	local code = opts.Code
	if type(code) ~= "string" or code == "" then
		code = raw.Code
	end
	if type(code) ~= "string" or code == "" then
		code = type(def) == "table" and def.Code or nil
	end
	if type(code) ~= "string" or code == "" then
		return nil, nil, "code-required", "Script code has not been downloaded"
	end
	local merged = table.clone(raw)
	merged.Kind = HubSchema.KIND_SCRIPT
	merged.Code = code
	if opts.Checksum ~= nil then
		merged.Checksum = opts.Checksum
	end
	local norm, err = HubSchema.NormalizeDef(merged, HubSchema.KIND_SCRIPT)
	if not norm then
		return nil, nil, "invalid-def", err or "Invalid script definition"
	end
	if norm.Kind ~= HubSchema.KIND_SCRIPT then
		return nil, nil, "invalid-kind", "Only script definitions can run"
	end
	return norm, code, nil, nil
end

function HubRunner:_notify(state, def)
	if type(self.OnChange) == "function" then
		local ok, err = pcall(self.OnChange, cloneState(state), def)
		if not ok then
			warn("[HubRunner] OnChange callback errored: " .. tostring(err))
		end
	end
end

function HubRunner:_setState(id, patch, def)
	local state = self._states[id]
	if not state then
		state = defaultState(id)
		self._states[id] = state
	end
	if not VALID_STATES[patch.Status or ""] then
		patch.Status = state.Status or "idle"
	end
	for key, value in pairs(patch) do
		state[key] = value
	end
	if def then
		if def.Name then
			state.Name = def.Name
		end
		if def.Version then
			state.Version = def.Version
		end
	end
	self:_notify(state, def)
	return cloneState(state)
end

local function consentKey(id, codeHash)
	return tostring(id) .. "|" .. tostring(codeHash)
end

function HubRunner:_consentParts(def, opts)
	opts = opts or {}
	local id
	local codeHash
	local rawDef = def
	if type(def) == "table" and type(def.Def) == "table" then
		rawDef = def.Def
	end
	if type(rawDef) == "table" then
		if type(rawDef.Id) == "string" and rawDef.Id ~= "" then
			id = string.lower(HubSchema.Trim(rawDef.Id))
		elseif type(rawDef.Name) == "string" and rawDef.Name ~= "" then
			id = HubSchema.StableId(HubSchema.KIND_SCRIPT, rawDef.Name)
		end
	end
	local code = opts.Code
	if type(code) ~= "string" or code == "" then
		code = type(rawDef) == "table" and rawDef.Code or nil
	end
	if type(code) == "string" and code ~= "" then
		codeHash = HubSchema.Sha256(code)
	elseif type(rawDef) == "table" then
		if type(rawDef.CodeHash) == "string" and rawDef.CodeHash ~= "" then
			codeHash = rawDef.CodeHash
		elseif type(opts.CodeHash) == "string" and opts.CodeHash ~= "" then
			codeHash = opts.CodeHash
		end
	end
	if not id or not codeHash then
		return nil, nil
	end
	return id, codeHash
end

-- Consent -------------------------------------------------------------------

function HubRunner:GrantConsent(def, opts)
	local id, codeHash = self:_consentParts(def, opts)
	if not id or not codeHash then
		return nil, "consent-requires-code"
	end
	local key = consentKey(id, codeHash)
	self._consents[key] = {
		Id = id,
		CodeHash = codeHash,
		GrantedAt = math.floor(self.Now()),
	}
	return true, key
end

function HubRunner:RevokeConsent(def, opts)
	opts = opts or {}
	local rawDef = def
	if type(def) == "table" and type(def.Def) == "table" then
		rawDef = def.Def
	end
	local id = nil
	if type(rawDef) == "string" then
		id = string.lower(HubSchema.Trim(rawDef))
	elseif type(rawDef) == "table" then
		local partsId = self:_consentParts(rawDef, opts)
		if partsId then
			id = partsId
		elseif type(rawDef.Id) == "string" and rawDef.Id ~= "" then
			id = string.lower(HubSchema.Trim(rawDef.Id))
		elseif type(rawDef.Name) == "string" and rawDef.Name ~= "" then
			id = HubSchema.StableId(HubSchema.KIND_SCRIPT, rawDef.Name)
		end
	end
	if not id or id == "" then
		return 0
	end
	local removed = 0
	for key, record in pairs(self._consents) do
		if record.Id == id then
			self._consents[key] = nil
			removed += 1
		end
	end
	return removed
end

function HubRunner:HasConsent(def, opts)
	local id, codeHash = self:_consentParts(def, opts)
	if not id or not codeHash then
		return false
	end
	return self._consents[consentKey(id, codeHash)] ~= nil
end

function HubRunner:GetConsents()
	local out = {}
	for key, record in pairs(self._consents) do
		out[key] = {
			Id = record.Id,
			CodeHash = record.CodeHash,
			GrantedAt = record.GrantedAt,
		}
	end
	return out
end

-- Run / stop ----------------------------------------------------------------

local function runCleanup(result)
	if type(result) == "function" then
		local ok, err = pcall(result)
		return ok, err
	elseif type(result) == "table" then
		local method = result.Destroy or result.Cleanup or result.cleanup or result.Disconnect or result.Stop
		if type(method) == "function" then
			local ok, err = pcall(method, result)
			return ok, err
		end
	end
	return true, nil
end

function HubRunner:Run(def, opts)
	opts = opts or {}
	local startedAt = math.floor(self.Now())
	if self._destroyed then
		return nil, "destroyed"
	end
	local norm, code, codeErr, reason = resolveDefAndCode(def, opts)
	if not norm then
		local id = type(def) == "table" and (def.Id or (type(def.Def) == "table" and def.Def.Id)) or nil
		if type(id) == "string" and id ~= "" then
			self:_setState(id, {
				Status = "error",
				Phase = codeErr or "invalid-def",
				Message = reason or "Invalid script definition",
				Trace = nil,
				StartedAt = startedAt,
				FinishedAt = math.floor(self.Now()),
			})
		end
		return nil, codeErr or "invalid-def", reason
	end

	local id = norm.Id
	local codeHash = HubSchema.Sha256(code)
	local state = self._states[id]

	if self._running[id] then
		return nil, "already-running", "Script is already running"
	end
	if state and state.Status == "running" then
		-- Defensive: state says running but no live token exists.
		self._running[id] = nil
	end

	local compatible, compatReason = HubSchema.IsCompatible(norm, {
		GameId = opts.GameId or self.GameId,
		AppVersion = opts.AppVersion or self.AppVersion,
	})
	if not compatible then
		self:_setState(id, {
			Status = "error",
			Phase = "compatibility",
			Message = compatReason or "Incompatible script",
			Trace = nil,
			StartedAt = startedAt,
			FinishedAt = math.floor(self.Now()),
			CodeHash = codeHash,
		}, norm)
		return nil, "incompatible", compatReason or "Incompatible script"
	end
	local checksumOk, checksumReason = HubSchema.VerifyChecksum(norm)
	if not checksumOk then
		self:_setState(id, {
			Status = "error",
			Phase = "checksum",
			Message = checksumReason or "Checksum mismatch",
			Trace = nil,
			StartedAt = startedAt,
			FinishedAt = math.floor(self.Now()),
			CodeHash = codeHash,
		}, norm)
		return nil, "checksum-mismatch", checksumReason or "Checksum mismatch"
	end

	if opts.Consent ~= true and not self:HasConsent(norm, { CodeHash = codeHash, Code = code }) then
		self:_setState(id, {
			Status = "error",
			Phase = "consent",
			Message = "Explicit consent is required before running this script",
			Trace = nil,
			StartedAt = startedAt,
			FinishedAt = math.floor(self.Now()),
			CodeHash = codeHash,
		}, norm)
		return nil, "consent-required", "Explicit consent is required before running this script"
	end

	local compiled, compileErr
	local loadOk, loadResult, loadErr = pcall(self.LoadString, code, "@aetheris/hub/" .. norm.Name)
	if not loadOk then
		compileErr = tostring(loadResult)
		compiled = nil
	else
		compiled = loadResult
		if compiled == nil then
			compileErr = tostring(loadErr or "compile failed")
		elseif type(compiled) ~= "function" then
			compileErr = "LoadString did not return a function"
			compiled = nil
		end
	end
	if not compiled then
		local message = compileErr or "compile failed"
		self:_setState(id, {
			Status = "error",
			Phase = "compile",
			Message = message,
			Trace = nil,
			StartedAt = startedAt,
			FinishedAt = math.floor(self.Now()),
			CodeHash = codeHash,
		}, norm)
		return nil, "compile-failed", message
	end

	self._runCounter += 1
	local runToken = self._runCounter
	local runRecord = {
		Id = id,
		Token = nil,
		RunToken = runToken,
		CodeHash = codeHash,
		Def = norm,
		Stopped = false,
		Finished = false,
	}
	self._running[id] = runRecord
	local runningState = self:_setState(id, {
		Status = "running",
		Phase = "run",
		Message = nil,
		Trace = nil,
		StartedAt = startedAt,
		FinishedAt = 0,
		CodeHash = codeHash,
	}, norm)

	local current = runningState

	local function finish(status, patch)
		if self._running[id] == runRecord and not runRecord.Finished then
			runRecord.Finished = true
			self._running[id] = nil
		end
		if runRecord.Stopped then
			return
		end
		if self._destroyed and status == "completed" then
			return
		end
		local nextState = self:_setState(id, {
			Status = status,
			Phase = patch.Phase,
			Message = patch.Message or nil,
			Trace = patch.Trace or nil,
			FinishedAt = math.floor(self.Now()),
			CodeHash = codeHash,
		}, norm)
		current = nextState
		if type(opts.OnComplete) == "function" then
			local ok, err = pcall(opts.OnComplete, cloneState(nextState), norm)
			if not ok then
				warn("[HubRunner] OnComplete callback errored: " .. tostring(err))
			end
		end
	end

	local function worker()
		if runRecord.Stopped or self._running[id] ~= runRecord then
			return
		end
		local trace = nil
		local function handler(err)
			trace = safeTraceback(err)
			return err
		end
		local ok, result = xpcall(compiled, handler)
		if ok then
			local cleanupOk, cleanupErr = runCleanup(result)
			if runRecord.Stopped then
				return
			end
			if not cleanupOk then
				finish("error", {
					Phase = "cleanup",
					Message = tostring(cleanupErr),
					Trace = trace or safeTraceback(cleanupErr),
				})
			else
				finish("completed", {})
			end
		else
			local message = tostring(result)
			if runRecord.Stopped then
				-- A cancelled coroutine unwinding is not a runtime failure.
				return
			end
			finish("error", {
				Phase = "runtime",
				Message = message,
				Trace = trace or safeTraceback(message),
			})
		end
	end

	local spawnOk, tokenOrErr = pcall(self.Spawn, worker)
	if not spawnOk then
		runRecord.Finished = true
		if self._running[id] == runRecord then
			self._running[id] = nil
		end
		local message = "Spawn failed: " .. tostring(tokenOrErr)
		self:_setState(id, {
			Status = "error",
			Phase = "spawn",
			Message = message,
			Trace = nil,
			FinishedAt = math.floor(self.Now()),
			CodeHash = codeHash,
		}, norm)
		return nil, "spawn-failed", message
	end
	runRecord.Token = tokenOrErr

	-- A synchronous test spawner may already have completed the run.
	if not runRecord.Finished and not runRecord.Stopped and self._running[id] == runRecord then
		return true, current, runToken
	end
	return true, self:GetState(id) or current, runToken
end

function HubRunner:Stop(id)
	if type(id) == "table" then
		local raw = id.Def or id
		id = type(raw) == "table" and raw.Id or id
	end
	if type(id) ~= "string" or id == "" then
		return false, "invalid-id"
	end
	id = string.lower(HubSchema.Trim(id))
	local record = self._running[id]
	if not record then
		return false, "not-running"
	end
	record.Stopped = true
	record.Finished = true
	self._running[id] = nil
	if type(self.Cancel) == "function" then
		local ok, err = pcall(self.Cancel, record.Token)
		if not ok then
			warn("[HubRunner] cancel adapter errored: " .. tostring(err))
		end
	end
	self:_setState(id, {
		Status = "stopped",
		Phase = "run",
		Message = nil,
		Trace = nil,
		FinishedAt = math.floor(self.Now()),
		CodeHash = record.CodeHash,
	}, record.Def)
	return true
end

function HubRunner:IsRunning(id)
	if type(id) == "table" then
		local raw = id.Def or id
		id = type(raw) == "table" and raw.Id or id
	end
	if type(id) ~= "string" then
		return false
	end
	return self._running[string.lower(HubSchema.Trim(id))] ~= nil
end

function HubRunner:StopAll()
	local ids = {}
	for id in pairs(self._running) do
		ids[#ids + 1] = id
	end
	table.sort(ids)
	local count = 0
	for _, id in ipairs(ids) do
		local ok = self:Stop(id)
		if ok then
			count += 1
		end
	end
	return count
end

function HubRunner:GetState(id)
	if id == nil then
		local out = {}
		for stateId, state in pairs(self._states) do
			out[stateId] = cloneState(state)
		end
		return out
	end
	if type(id) == "table" then
		local raw = id.Def or id
		id = type(raw) == "table" and raw.Id or nil
	end
	if type(id) ~= "string" or id == "" then
		return nil
	end
	return cloneState(self._states[string.lower(HubSchema.Trim(id))])
end

function HubRunner:GetRunningIds()
	local ids = {}
	for id in pairs(self._running) do
		ids[#ids + 1] = id
	end
	table.sort(ids)
	return ids
end

function HubRunner:Destroy()
	if self._destroyed then
		return
	end
	self:StopAll()
	self._destroyed = true
	self._states = {}
	self._consents = {}
	self.OnChange = nil
end

return HubRunner
