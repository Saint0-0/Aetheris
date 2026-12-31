--[[
	Aetheris/Core/PandaAuth.luau

	Panda Auth key service. Downloads the Panda library through the executor's
	HTTP APIs, retries transient validation failures and keeps the permanent
	key link available when the library cannot load. Roblox-free so Lune can
	test it with injected dependencies.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

--# selene: allow(undefined_variable)

local PandaAuth = {}
PandaAuth.__index = PandaAuth

local PANDA_LIB_URL = "https://secure.pandauth.com/pv4/lib"
local LOAD_HINT =
	"Couldn't load Panda Auth. Add pandauth.com to your firewall, DNS or ad blocker exclusions, then reload the script."
local NETWORK_HINT =
	"Couldn't reach Panda Auth. Add pandauth.com to your firewall, DNS or ad blocker exclusions, then try again."
local CHECK_FAILED = "Panda Auth couldn't check that key. Try again."

local function trim(value)
	return string.match(tostring(value or ""), "^%s*(.-)%s*$") or ""
end

local function defaultWait(seconds)
	if type(task) == "table" and type(task.wait) == "function" then
		task.wait(seconds)
	end
end

local function defaultWarn(message)
	if type(warn) == "function" then
		warn(message)
	end
end

local function noop() end

local function retryable(reason)
	return reason == "NETWORK" or reason == "RATE_LIMITED" or reason == "PROTOCOL" or reason == "CLOCK_SKEW"
end

local function formatFailure(reason)
	if reason == "INVALID_KEY" then
		return "That key is invalid or expired."
	end
	if reason == "NO_KEY" then
		return "That key was not found."
	end
	if reason == "RATE_LIMITED" then
		return "Panda Auth is rate limiting this connection. Wait a moment and try again."
	end
	if reason == "NO_SERVICE" then
		return "Panda Auth has no active service for this key."
	end
	if reason == "IDENTITY" then
		return "Panda Auth couldn't verify this device. Try again."
	end
	if reason == "NO_HTTP" then
		return "Panda Auth can't validate on this executor because it has no working HTTP request API."
	end
	if reason == "NETWORK" or reason == "PROTOCOL" or reason == "CLOCK_SKEW" then
		return NETWORK_HINT
	end
	if reason == nil or reason == "" then
		return CHECK_FAILED
	end
	return "Panda Auth couldn't check that key (" .. tostring(reason) .. ")."
end

local function readSource(env, key)
	local value = env[key]
	if value ~= nil then
		return value
	end
	if key == "game" then
		if type(game) ~= "nil" then
			return game
		end
	elseif key == "request" then
		return request
	elseif key == "http_request" then
		return http_request
	elseif key == "syn" then
		return syn
	elseif key == "http" then
		return http
	end
	return nil
end

local function responseBody(result)
	if type(result) == "string" then
		if result ~= "" then
			return result
		end
		return nil, "empty response"
	end
	if type(result) == "table" then
		if result.Success == false then
			return nil, tostring(result.StatusMessage or result.Message or result.Error or "request failed")
		end
		local status = tonumber(result.StatusCode)
		if status and status >= 400 then
			return nil, "HTTP " .. tostring(status)
		end
		local body = result.Body
		if body == nil then
			body = result.body
		end
		if type(body) == "string" and body ~= "" then
			return body
		end
		return nil, "empty response"
	end
	return nil, "no response body"
end

local function viaRequest(fn, url)
	local ok, result = pcall(fn, { Url = url, Method = "GET" })
	if not ok then
		local okAgain, resultAgain = pcall(fn, url, "GET")
		if not okAgain then
			return nil, tostring(result) .. "; " .. tostring(resultAgain)
		end
		result = resultAgain
	end
	return responseBody(result)
end

-- Probes the HTTP APIs executors expose, in order of preference. Returns a
-- function(url) -> body, sourceName | nil, joinedErrors.
function PandaAuth.DefaultFetch(env)
	env = env or {}
	return function(url)
		local failures = {}
		local function run(name, fn)
			local ok, body, detail = pcall(fn)
			if ok and type(body) == "string" and body ~= "" then
				return body, name
			end
			local message
			if not ok then
				message = tostring(body)
			else
				message = tostring(detail or "empty response")
			end
			failures[#failures + 1] = name .. ": " .. message
			return nil
		end

		local gameObj = readSource(env, "game")
		if gameObj ~= nil and gameObj ~= false then
			local okGet, httpGet = pcall(function()
				return gameObj.HttpGet
			end)
			if okGet and type(httpGet) == "function" then
				local body, source = run("HttpGet", function()
					return gameObj:HttpGet(url)
				end)
				if body then
					return body, source
				end
			end
		end

		local function requestSource(name, fn)
			if type(fn) ~= "function" then
				return nil
			end
			return run(name, function()
				return viaRequest(fn, url)
			end)
		end

		local body, source = requestSource("request", readSource(env, "request"))
		if body then
			return body, source
		end
		body, source = requestSource("http_request", readSource(env, "http_request"))
		if body then
			return body, source
		end
		local synObj = readSource(env, "syn")
		if type(synObj) == "table" then
			body, source = requestSource("syn.request", synObj.request)
			if body then
				return body, source
			end
		end
		local httpObj = readSource(env, "http")
		if type(httpObj) == "table" then
			body, source = requestSource("http.request", httpObj.request)
			if body then
				return body, source
			end
		end

		if #failures == 0 then
			return nil, "no HTTP API available"
		end
		return nil, table.concat(failures, "; ")
	end
end

function PandaAuth.new(config)
	config = config or {}
	local self = setmetatable({}, PandaAuth)
	local serviceId = config.ServiceId
	if serviceId == nil then
		serviceId = config.Service
	end
	if serviceId == nil then
		serviceId = config.serviceId
	end
	self.serviceId = serviceId ~= nil and tostring(serviceId) or ""
	self.libUrl = config.libUrl or config.LibUrl or PANDA_LIB_URL
	self.fallbackLink = config.fallbackLink
		or config.FallbackLink
		or ("https://ads.pandauth.com/getkey/" .. self.serviceId)

	if config.fetch ~= nil then
		self.fetch = config.fetch
	else
		self.fetch = PandaAuth.DefaultFetch()
	end
	local loadFn = config.loadstring
	if loadFn == nil then
		loadFn = config.loadstringFn
	end
	self.loadstring = loadFn
	if config.wait ~= nil then
		self.wait = if type(config.wait) == "function" then config.wait else noop
	else
		self.wait = defaultWait
	end
	if config.warn ~= nil then
		self.warn = if type(config.warn) == "function" then config.warn else noop
	else
		self.warn = defaultWarn
	end

	self.downloadAttempts = math.max(1, tonumber(config.downloadAttempts) or 2)
	self.downloadWait = math.max(0, tonumber(config.downloadWait) or 0.5)
	self.validateAttempts = math.max(1, tonumber(config.validateAttempts) or 3)
	self.retryWait = math.max(0, tonumber(config.retryWait) or 1)
	self.lib = nil
	return self
end

function PandaAuth:_report(message)
	if type(self.warn) == "function" then
		self.warn(message)
	end
end

function PandaAuth:_load()
	if self.lib then
		return self.lib
	end
	if self.serviceId == "" then
		return nil, "Panda ServiceId is missing."
	end
	local loadFn = self.loadstring
	if loadFn == nil and type(loadstring) == "function" then
		loadFn = loadstring
	end
	if type(loadFn) ~= "function" then
		return nil, "loadstring is not available on this executor."
	end
	if type(self.fetch) ~= "function" then
		return nil, "This executor has no HTTP API for Panda Auth."
	end

	local source = nil
	local lastDetail = "empty response"
	for attempt = 1, self.downloadAttempts do
		local ok, body, detail = pcall(self.fetch, self.libUrl)
		if ok and type(body) == "string" and body ~= "" then
			source = body
			break
		end
		lastDetail = (not ok and tostring(body)) or tostring(detail or "empty response")
		if attempt < self.downloadAttempts and self.downloadWait > 0 then
			self.wait(self.downloadWait)
		end
	end
	if not source then
		self:_report("[Aetheris] Panda Auth library download failed: " .. tostring(lastDetail))
		return nil, LOAD_HINT
	end

	local compileOk, fn, compileError = pcall(loadFn, source)
	if not compileOk or type(fn) ~= "function" then
		self:_report("[Aetheris] Panda Auth library compile failed: " .. tostring(compileError or fn))
		return nil, LOAD_HINT
	end
	local runOk, result = pcall(fn)
	if not (runOk and type(result) == "table" and type(result.configure) == "function") then
		self:_report("[Aetheris] Panda Auth library init failed: " .. tostring(runOk and "invalid library" or result))
		return nil, LOAD_HINT
	end
	local configOk, configError = pcall(result.configure, {
		serviceId = self.serviceId,
		kickOnDetect = false,
	})
	if not configOk then
		self:_report("[Aetheris] Panda Auth library configure failed: " .. tostring(configError))
		return nil, "Panda Auth failed to configure. Try again in a moment."
	end

	self.lib = result
	return self.lib
end

function PandaAuth:_checkOnce(activeLib, key)
	if type(activeLib.validateEx) == "function" then
		local ok, valid, reason = pcall(activeLib.validateEx, key)
		if not ok then
			return false, nil, tostring(valid)
		end
		if valid == true then
			return true
		end
		return false, trim(reason)
	end
	if type(activeLib.validate) == "function" then
		local ok, result = pcall(activeLib.validate, key)
		if not ok then
			return false, nil, tostring(result)
		end
		if type(result) == "table" and result.success == true then
			return true
		end
		local reason = type(result) == "table" and (result.reason or result.error) or nil
		return false, trim(reason)
	end
	return false, nil, "library has no validate function"
end

function PandaAuth:Init(report)
	local lib = self:_load()
	if report then
		report(1)
	end
	return lib ~= nil
end

function PandaAuth:CheckKey(key)
	key = trim(key)
	if key == "" then
		return false, "key is empty."
	end
	local activeLib, loadErr = self:_load()
	if not activeLib then
		return false, loadErr
	end

	local reason = nil
	for attempt = 1, self.validateAttempts do
		local valid, failure, detail = self:_checkOnce(activeLib, key)
		if valid then
			return true
		end
		if detail then
			self:_report("[Aetheris] Panda Auth check failed: " .. detail)
			return false, CHECK_FAILED
		end
		reason = failure
		if not retryable(reason) or attempt == self.validateAttempts then
			break
		end
		self.wait(self.retryWait * attempt)
	end

	if reason ~= "INVALID_KEY" and reason ~= "NO_KEY" then
		self:_report("[Aetheris] Panda Auth key check failed: " .. tostring(reason or "unknown"))
	end
	return false, formatFailure(reason)
end

function PandaAuth:GetKeyLink()
	if self.serviceId == "" then
		return nil, "Panda ServiceId is missing."
	end
	local lib = self.lib
	if lib and type(lib.getKeyUrl) == "function" then
		local ok, url = pcall(lib.getKeyUrl)
		if ok and type(url) == "string" and url ~= "" then
			return url
		end
	end
	return self.fallbackLink
end

PandaAuth.formatFailure = formatFailure
PandaAuth.retryable = retryable

return PandaAuth
