--[[
	Aetheris/Core/PremiumMode.luau

	Pure helpers behind Premium Mode: normalizing the key system's Premium
	block, verifying a key with a cache, and tracking lock sources so manual
	locks and premium locks never clear each other. No Roblox instances, so
	Lune can test it directly.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local PremiumMode = {}

local function trim(value)
	return tostring(value or ""):match("^%s*(.-)%s*$") or ""
end

local function cleanString(value)
	if type(value) ~= "string" then
		return ""
	end
	return value
end

-- Accepts the same string or table forms KeyScreen reads for its purchase card.
function PremiumMode.NormalizeConfig(config)
	if type(config) == "string" then
		if config == "" then
			return nil
		end
		return {
			Link = config,
			Title = "",
			Description = "",
			Check = nil,
			Init = nil,
			HasCheck = false,
			HasInit = false,
		}
	end
	if type(config) ~= "table" then
		return nil
	end
	local hasCheck = type(config.Check) == "function"
	local hasInit = type(config.Init) == "function"
	return {
		Link = cleanString(config.Link),
		Title = cleanString(config.Title),
		Description = cleanString(config.Description),
		Check = if hasCheck then config.Check else nil,
		Init = if hasInit then config.Init else nil,
		HasCheck = hasCheck,
		HasInit = hasInit,
	}
end

local Verifier = {}
Verifier.__index = Verifier

function PremiumMode.NewVerifier(config, options)
	local ttl = nil
	if type(options) == "table" and type(options.TTL) == "number" and options.TTL > 0 then
		ttl = options.TTL
	elseif type(config) == "table" and type(config.TTL) == "number" and config.TTL > 0 then
		ttl = config.TTL
	end
	return setmetatable({
		_config = PremiumMode.NormalizeConfig(config),
		_cache = {},
		_ttl = ttl,
	}, Verifier)
end

function Verifier:Config()
	return self._config
end

function Verifier:HasConfig()
	return self._config ~= nil
end

function Verifier:HasCheck()
	return self._config ~= nil and self._config.Check ~= nil
end

function Verifier:HasInit()
	return self._config ~= nil and self._config.Init ~= nil
end

-- Optional hook that prepares a remote premium backend before keys are checked.
function Verifier:Init(progress)
	local fn = self._config and self._config.Init
	if type(fn) ~= "function" then
		if progress then
			progress(1)
		end
		return true
	end
	local ok, err = pcall(fn)
	if progress then
		progress(1)
	end
	if not ok then
		return false, tostring(err)
	end
	return true
end

-- Returns valid, reason. Thrown checks are not cached so a transient backend
-- failure can succeed on the next attempt.
function Verifier:Check(key)
	local fn = self._config and self._config.Check
	if type(fn) ~= "function" then
		return false, nil
	end
	key = trim(key)
	if key == "" then
		return false, "key is empty."
	end
	local cached = self._cache[key]
	if cached ~= nil then
		if cached.expires == nil or os.clock() < cached.expires then
			return cached.valid, cached.reason
		end
		self._cache[key] = nil
	end
	local ok, valid, reason = pcall(fn, key)
	if not ok then
		return false, tostring(valid)
	end
	local accepted = valid == true
	local entry = {
		valid = accepted,
		reason = if accepted
			then nil
			else (type(reason) == "string" and reason ~= "" and reason or "premium access required."),
		expires = if self._ttl ~= nil then os.clock() + self._ttl else nil,
	}
	self._cache[key] = entry
	return entry.valid, entry.reason
end

-- Reads a cached verdict without running the check.
function Verifier:Peek(key)
	local entry = self._cache[trim(key)]
	if entry == nil then
		return nil, nil
	end
	if entry.expires ~= nil and os.clock() >= entry.expires then
		self._cache[trim(key)] = nil
		return nil, nil
	end
	return entry.valid, entry.reason
end

-- Drops one cached verdict so the next Check runs the backend again.
function Verifier:Revoke(key)
	self._cache[trim(key)] = nil
	return self
end

function Verifier:SetTTL(seconds)
	if type(seconds) == "number" and seconds > 0 then
		self._ttl = seconds
	else
		self._ttl = nil
	end
	return self
end

function Verifier:Clear()
	self._cache = {}
	return self
end

local LockSet = {}
LockSet.__index = LockSet

function PremiumMode.NewLocks()
	return setmetatable({ _entries = {}, _order = {} }, LockSet)
end

function LockSet:Lock(source, reason)
	source = tostring(source or "manual")
	if self._entries[source] == nil then
		table.insert(self._order, source)
	end
	self._entries[source] = {
		reason = type(reason) == "string" and reason ~= "" and reason or nil,
	}
	return self
end

function LockSet:Unlock(source)
	source = tostring(source or "manual")
	if self._entries[source] == nil then
		return self
	end
	self._entries[source] = nil
	for index, name in ipairs(self._order) do
		if name == source then
			table.remove(self._order, index)
			break
		end
	end
	return self
end

function LockSet:IsLocked()
	return #self._order > 0
end

function LockSet:HasSource(source)
	return self._entries[tostring(source or "manual")] ~= nil
end

-- Manual locks outrank premium locks; otherwise the first active source with a
-- reason supplies the label.
function LockSet:Reason()
	local manual = self._entries.manual
	if manual and manual.reason then
		return manual.reason
	end
	for _, source in ipairs(self._order) do
		local entry = self._entries[source]
		if entry and entry.reason then
			return entry.reason
		end
	end
	return nil
end

function LockSet:Sources()
	return table.clone(self._order)
end

local grants = setmetatable({}, { __mode = "k" })

-- Opaque capability handed from the key screen to the window. A plain table
-- claiming Premium = true is not accepted as proof.
function PremiumMode.IssueGrant(premium, reason)
	if premium ~= true then
		return nil
	end
	local grant = {}
	grants[grant] = {
		premium = true,
		reason = if type(reason) == "string" and reason ~= "" then reason else nil,
	}
	return grant
end

function PremiumMode.ReadGrant(grant)
	if type(grant) ~= "table" then
		return nil, nil
	end
	local entry = grants[grant]
	if not entry then
		return nil, nil
	end
	return entry.premium, entry.reason
end

return PremiumMode
