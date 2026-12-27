--[[
	Aetheris/Utils/PageAwareness.luau

	Tracks which page is currently visible so components can react when their
	page is shown or hidden. Each window owns its own registry, so destroying
	one window never clears another window's entries.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local PageAwareness = {}

local states = {}
local baseOwners = {}
local entriesByToken = {}
local unowned = {}
local nextToken = 0

local function currentActivePage(win)
	if not win then
		return nil
	end
	if win._minimized then
		return nil
	end
	if win.SettingsPages and win.SettingsPages.Visible then
		local stab = win.SettingsTabGroup and win.SettingsTabGroup.ActiveTab
		return stab and stab.Page or nil
	end
	local tab = win.TabGroup and win.TabGroup.ActiveTab
	return tab and tab.ContentScroller or nil
end

local function isActiveIn(root, page)
	if not root or not root.Parent or not page then
		return false
	end
	return root == page or root:IsDescendantOf(page)
end

local function resolveOwner(root)
	local node = root
	while node do
		local state = baseOwners[node]
		if state then
			return state
		end
		node = node.Parent
	end
	return nil
end

local function isActiveRoot(root)
	local state = resolveOwner(root)
	if not state or not state.window then
		return false
	end
	return isActiveIn(root, currentActivePage(state.window))
end

-- OnActive restores; OnSleep and OnWake never gate, so loops always stop.
local function fire(entry, active, instant)
	if active then
		if entry.OnWake then
			pcall(entry.OnWake)
		end
		if entry.OnActive then
			pcall(entry.OnActive, instant)
		end
	else
		if entry.OnSleep then
			pcall(entry.OnSleep, instant)
		end
		if entry.OnInactive then
			pcall(entry.OnInactive, instant)
		end
	end
end

local function removeUnowned(entry)
	local index = entry._unownedIndex
	if not index then
		return
	end
	local lastIndex = #unowned
	local last = unowned[lastIndex]
	unowned[index] = last
	if last and last ~= entry then
		last._unownedIndex = index
	end
	unowned[lastIndex] = nil
	entry._unownedIndex = nil
end

local function adoptUnowned()
	if #unowned == 0 then
		return
	end
	local i = 1
	while i <= #unowned do
		local entry = unowned[i]
		local state = resolveOwner(entry.root)
		if state then
			removeUnowned(entry)
			entry.owner = state
			state.entries[entry.token] = entry
		else
			i += 1
		end
	end
end

function PageAwareness.Attach(win)
	if not win then
		return
	end
	local state = states[win]
	if not state then
		state = {
			window = win,
			entries = {},
			refreshQueued = false,
			queuedInstant = false,
		}
		states[win] = state
	end
	state.window = win
	local base = win.Base
	if state.base ~= base then
		if state.base and baseOwners[state.base] == state then
			baseOwners[state.base] = nil
		end
		state.base = base
	end
	if base then
		baseOwners[base] = state
	end
	adoptUnowned()
end

function PageAwareness.Detach(win)
	local state = states[win]
	if not state then
		return
	end
	states[win] = nil
	if state.base and baseOwners[state.base] == state then
		baseOwners[state.base] = nil
	end
	local snapshot = {}
	for _, entry in pairs(state.entries) do
		snapshot[#snapshot + 1] = entry.token
	end
	for _, token in ipairs(snapshot) do
		PageAwareness.Unregister(token)
	end
	table.clear(state.entries)
	if #unowned > 0 and state.base then
		local i = #unowned
		while i >= 1 do
			local entry = unowned[i]
			local root = entry.root
			if root and (root == state.base or root:IsDescendantOf(state.base)) then
				PageAwareness.Unregister(entry.token)
			end
			i -= 1
		end
	end
end

function PageAwareness.Refresh(win, instant)
	local state = states[win]
	if not state then
		return
	end
	adoptUnowned()
	instant = instant == true
	local page = currentActivePage(state.window)
	local snapshot = {}
	for _, entry in pairs(state.entries) do
		snapshot[#snapshot + 1] = entry
	end
	for _, entry in ipairs(snapshot) do
		if entriesByToken[entry.token] and entry.owner == state then
			local now = isActiveIn(entry.root, page)
			if now ~= entry.active then
				entry.active = now
				fire(entry, now, instant)
			end
		end
	end
end

-- Flips only entries inside one incoming or outgoing page scope.
function PageAwareness.SetActiveIn(scope, active, instant)
	if not scope then
		return
	end
	adoptUnowned()
	local state = resolveOwner(scope)
	if not state then
		return
	end
	active = active == true
	instant = instant == true
	local snapshot = {}
	for _, entry in pairs(state.entries) do
		if entry.root == scope or entry.root:IsDescendantOf(scope) then
			snapshot[#snapshot + 1] = entry
		end
	end
	for _, entry in ipairs(snapshot) do
		if entriesByToken[entry.token] and entry.owner == state and entry.active ~= active then
			entry.active = active
			fire(entry, active, instant)
		end
	end
end

function PageAwareness.QueueRefresh(win, instant)
	local state = states[win]
	if not state then
		return
	end
	state.queuedInstant = state.queuedInstant or instant == true
	if state.refreshQueued then
		return
	end
	state.refreshQueued = true
	task.defer(function()
		if states[win] ~= state then
			return
		end
		state.refreshQueued = false
		local runInstant = state.queuedInstant
		state.queuedInstant = false
		PageAwareness.Refresh(win, runInstant)
	end)
end

function PageAwareness.Register(root, handlers)
	if not root then
		return nil
	end
	handlers = handlers or {}
	nextToken += 1
	local token = nextToken
	local entry = {
		token = token,
		root = root,
		OnActive = handlers.OnActive,
		OnInactive = handlers.OnInactive,
		OnSleep = handlers.OnSleep,
		OnWake = handlers.OnWake,
		active = isActiveRoot(root),
	}
	entriesByToken[token] = entry
	local state = resolveOwner(root)
	if state then
		entry.owner = state
		state.entries[token] = entry
	else
		unowned[#unowned + 1] = entry
		entry._unownedIndex = #unowned
	end
	if root.Destroying then
		local conn
		conn = root.Destroying:Connect(function()
			PageAwareness.Unregister(token)
			if conn then
				conn:Disconnect()
			end
		end)
		entry._conn = conn
	end
	if entry.active then
		fire(entry, true, true)
	elseif entry.OnInactive or entry.OnSleep then
		fire(entry, false, true)
	end
	return token
end

function PageAwareness.Unregister(token)
	local entry = entriesByToken[token]
	if not entry then
		return
	end
	entriesByToken[token] = nil
	if entry.owner then
		entry.owner.entries[token] = nil
		entry.owner = nil
	elseif entry._unownedIndex then
		removeUnowned(entry)
	end
	if entry._conn then
		entry._conn:Disconnect()
		entry._conn = nil
	end
end

function PageAwareness.IsActive(root)
	return isActiveRoot(root)
end

return PageAwareness
