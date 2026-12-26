--[[
	Aetheris/Core/SearchStore.luau

	Keeps the search text for the main tabs and the settings pages apart so
	switching scopes swaps the box back to that scope's own query.
	Pure Lua, no instances, so it can be tested in Lune.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local SearchStore = {}
SearchStore.__index = SearchStore

local function normalizeScope(scope)
	if scope == "settings" then
		return "settings"
	end
	return "main"
end

function SearchStore.new(scope)
	return setmetatable({
		_scope = normalizeScope(scope),
		main = "",
		settings = "",
	}, SearchStore)
end

function SearchStore:Scope()
	return self._scope
end

function SearchStore:Get(scope)
	return self[normalizeScope(scope or self._scope)]
end

function SearchStore:Set(text, scope)
	self[normalizeScope(scope or self._scope)] = text or ""
end

-- Returns true when the active scope changed, plus the stored text for the new scope.
function SearchStore:Switch(scope)
	scope = normalizeScope(scope)
	if self._scope == scope then
		return false, self[scope]
	end
	self._scope = scope
	return true, self[scope]
end

function SearchStore:Clear(scope)
	self[normalizeScope(scope or self._scope)] = ""
end

return SearchStore
